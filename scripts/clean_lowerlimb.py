"""Clean the Lower Limb & Feet Wound dataset (Mendeley hsj38fwnvr v3).

- wound_main: dedupe exact duplicate images by sha256 (keep first by name)
- wound_mask: JPG grayscale lossy masks -> threshold >127, resize to 331x331 nearest, save PNG binary
- Nomal: healthy feet images copied as-is
- writes clean dataset under data/raw/lowerlimb_wound_clean/ + manifest.csv + summary
"""
from __future__ import annotations

import csv
import hashlib
import json
import random
import shutil
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "data" / "raw" / "lowerlimb_wound"
OUT = ROOT / "data" / "raw" / "lowerlimb_wound_clean"


def sha256(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def main() -> int:
    for d in ("wound/images", "wound/masks", "healthy/images"):
        (OUT / d).mkdir(parents=True, exist_ok=True)
    # 1) wound images dedupe by sha
    seen: dict[str, str] = {}
    kept_wounds = []
    dup_rows = []
    for p in sorted((SRC / "wound_main").glob("*.jpg")):
        h = sha256(p)
        if h in seen:
            dup_rows.append({"kept": seen[h], "dropped": p.name, "sha256": h})
            continue
        seen[h] = p.name
        kept_wounds.append((p, h))
    # 2) masks -> binary PNG aligned to 331x331
    size = (331, 331)
    mask_ok = 0
    for p, h in kept_wounds:
        stem = p.stem.replace("wound_main", "wound_mask")
        mp = SRC / "wound_mask" / f"{stem}.jpg"
        if not mp.exists():
            continue
        im = Image.open(mp).convert("L").resize(size, Image.NEAREST)
        arr = (np.array(im) > 127).astype(np.uint8) * 255
        Image.fromarray(arr, mode="L").save(OUT / "wound" / "masks" / f"{p.stem}.png")
        mask_ok += 1
    # 3) copy images (kept wounds + healthy)
    rows = []
    for p, h in kept_wounds:
        shutil.copy2(p, OUT / "wound" / "images" / p.name)
        rows.append({"category": "wound", "source_file": p.name, "image": f"wound/images/{p.name}",
                     "mask": f"wound/masks/{p.stem}.png" if (OUT / "wound" / "masks" / f"{p.stem}.png").exists() else "",
                     "sha256": h})
    for p in sorted((SRC / "Nomal").glob("*.jpg")):
        h = sha256(p)
        shutil.copy2(p, OUT / "healthy" / "images" / p.name)
        rows.append({"category": "healthy", "source_file": p.name, "image": f"healthy/images/{p.name}",
                     "mask": "", "sha256": h})
    # deterministic image-level split for auxiliary use (no patient IDs available!)
    rnd = random.Random(42)
    by_cat = defaultdict(list)
    for r in rows:
        by_cat[r["category"]].append(r)
    for cat, rs in by_cat.items():
        rnd.shuffle(rs)
        n = len(rs)
        for i, r in enumerate(rs):
            r["split"] = "train" if i < int(0.7 * n) else ("val" if i < int(0.85 * n) else "test")
    cols = ["category", "split", "source_file", "image", "mask", "sha256"]
    with (OUT / "manifest.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=cols); w.writeheader(); w.writerows(rows)
    with (OUT / "duplicates_removed.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["kept", "dropped", "sha256"]); w.writeheader(); w.writerows(dup_rows)
    summary = {"wound_raw": len(list((SRC / "wound_main").glob("*.jpg"))), "wound_unique_kept": len(kept_wounds),
               "duplicates_removed": len(dup_rows), "masks_converted": mask_ok,
               "healthy_images": len(list((SRC / "Nomal").glob("*.jpg"))),
               "manifest_rows": len(rows), "split_counts": {f"{k[0]}:{k[1]}": v for k, v in Counter((r["category"], r["split"]) for r in rows).items()},
               "note": "Image-level random split only (dataset provides NO patient IDs); masks were lossy JPG -> thresholded >127."}
    (OUT / "summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps(summary, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
