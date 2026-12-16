"""Build the INT8 calibration set (~100 images) from the manifest.

Usage:
    .venv\\Scripts\\python.exe scripts/make_calibration_set.py --n 100

- Uses ONLY train-split rows with a tier label (no val/test leakage).
- Stratified by (source, tier), deterministic (seed).
- Saves preprocessed 224x224 RGB PNGs (output of wound.preprocess.preprocess_rgb)
  plus calibration.csv + meta.json in contracts/calibration/<version>/.
  For INT8 calibration: feed these PNGs through the same /255 + ImageNet normalize
  used by the classifier contract (see export_onnx.py sidecar).
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import json
import sys
from collections import Counter, defaultdict
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from wound import preprocess  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=100)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--min-per-stratum", type=int, default=4)
    args = ap.parse_args()

    manifest = ROOT / "data" / "manifests" / "manifest.csv"
    with manifest.open(newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    pool = [r for r in rows if r["split"] == "train" and (r.get("tier") or "").strip()]
    if not pool:
        print("ERROR: no labelled train rows")
        return 1

    by_stratum: dict[str, list[dict]] = defaultdict(list)
    for r in pool:
        by_stratum[f"{r['source']}|tier{r['tier']}"].append(r)

    # deterministic order inside each stratum
    for k in by_stratum:
        by_stratum[k].sort(key=lambda r: hashlib.sha256(f"{args.seed}:{r['image_id']}".encode()).hexdigest())

    quotas = {k: args.min_per_stratum for k in by_stratum}
    remaining = args.n - sum(quotas.values())
    if remaining < 0:
        print(f"ERROR: n={args.n} smaller than min allocation {sum(quotas.values())}")
        return 1
    # distribute remaining by largest remainder proportional to (size - min)
    weights = {k: len(v) for k, v in by_stratum.items()}
    total = sum(weights.values())
    raw = {k: remaining * weights[k] / total for k in by_stratum}
    floor = {k: int(raw[k]) for k in by_stratum}
    left = remaining - sum(floor.values())
    for k in sorted(by_stratum, key=lambda k: raw[k] - floor[k], reverse=True)[:left]:
        floor[k] += 1
    quotas = {k: quotas[k] + floor[k] for k in by_stratum}
    for k, q in quotas.items():
        quotas[k] = min(q, len(by_stratum[k]))

    out_dir = ROOT / "contracts" / "calibration" / preprocess.VERSION
    img_dir = out_dir / "images"
    img_dir.mkdir(parents=True, exist_ok=True)

    calib_rows = []
    for k in sorted(by_stratum):
        for r in by_stratum[k][: quotas[k]]:
            fs_path = ROOT / "data" / "raw" / r["source"] / r["rel_path"]
            rgb = preprocess.load_rgb(fs_path)
            x = preprocess.preprocess_rgb(rgb)
            out_img = img_dir / f"{r['image_id']}.png"
            Image.fromarray(x).save(out_img)
            calib_rows.append({
                "image_id": r["image_id"], "source": r["source"], "tier": r["tier"],
                "wound_type": r["wound_type"], "source_label": r["source_label"],
                "sha256": r["sha256"], "calib_image": out_img.relative_to(out_dir).as_posix(),
                "skin_tone": r.get("skin_tone", ""),
            })

    with (out_dir / "calibration.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=list(calib_rows[0].keys()))
        w.writeheader()
        w.writerows(calib_rows)
    meta = {
        "preprocess_version": preprocess.VERSION,
        "preprocess_hash": preprocess.VERSION_HASH,
        "seed": args.seed, "n_requested": args.n, "n_actual": len(calib_rows),
        "by_stratum": {k: int(v) for k, v in sorted(Counter(f"{r['source']}|tier{r['tier']}" for r in calib_rows).items())},
        "note": "Stratified by source+tier from train split only. Skin-tone stratification pending annotation/estimates.",
    }
    (out_dir / "meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"wrote {len(calib_rows)} calibration images -> {out_dir}")
    for k, v in sorted(Counter(f"{r['source']}|tier{r['tier']}" for r in calib_rows).items()):
        print(f"  {k:28s} {v}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
