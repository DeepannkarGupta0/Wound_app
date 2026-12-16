"""Export golden test vectors proving train = serve preprocessing.

Usage:
    py scripts/make_preprocess_vectors.py [--per-stratum 2]

Writes contracts/preprocess_vectors/v1/:
  - <image_id>_input.png      original RGB image (EXIF-normalized, RGBA flattened)
  - <image_id>_expected.npy   expected preprocess_rgb() output, uint8 (224,224,3) RGB
  - vectors.json              version + version_hash + params + per-vector metadata
The app team / optimization teammate must reproduce <image_id>_expected.npy within
tolerance (or exactly) from <image_id>_input.png using their port.
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
from collections import defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from wound import preprocess  # noqa: E402

OUT = ROOT / "contracts" / "preprocess_vectors" / "v1"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--per-stratum", type=int, default=2)
    args = ap.parse_args()

    manifest = ROOT / "data" / "manifests" / "manifest.csv"
    with manifest.open(newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))

    # pick deterministic samples per (source, tier): first N by sorted image_id with tier present
    by_stratum: dict[tuple, list[dict]] = defaultdict(list)
    for r in sorted(rows, key=lambda r: r["image_id"]):
        if (r.get("tier") or "").strip():
            by_stratum[(r["source"], r["tier"])].append(r)

    OUT.mkdir(parents=True, exist_ok=True)
    meta = {"version": preprocess.VERSION, "version_hash": preprocess.VERSION_HASH,
            "params": preprocess.PARAMS, "vectors": []}

    for (src, tier), rs in sorted(by_stratum.items()):
        picked = rs[: args.per_stratum]
        for r in picked:
            fs_path = ROOT / "data" / "raw" / r["source"] / r["rel_path"]
            rgb = preprocess.load_rgb(fs_path)
            out = preprocess.preprocess_rgb(rgb)
            name = r["image_id"]
            in_path = OUT / f"{name}_input.png"
            np_path = OUT / f"{name}_expected.npy"
            Image.fromarray(rgb).save(in_path)
            np.save(np_path, out)
            meta["vectors"].append({
                "image_id": name, "source": src, "tier": tier, "source_label": r["source_label"],
                "input_file": in_path.name, "expected_file": np_path.name,
                "input_shape": list(rgb.shape), "output_shape": list(out.shape),
            })
            print(f"vector {name}: {rgb.shape} -> {out.shape}")

    (OUT / "vectors.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(f"\nwrote {len(meta['vectors'])} vectors to {OUT}")
    print(f"VERSION: {preprocess.VERSION}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
