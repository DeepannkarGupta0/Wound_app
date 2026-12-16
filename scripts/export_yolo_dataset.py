"""Export detect-task manifest rows to an Ultralytics YOLO dataset layout.

Usage:
    .venv\\Scripts\\python.exe scripts/export_yolo_dataset.py [--out data/yolo/v1] [--manifest ...]

Output:
  <out>/images/{train,val,test}/<image_id>.<ext>
  <out>/labels/{train,val,test}/<image_id>.txt   (YOLO: cls cx cy w h, normalized)
  <out>/data.yaml
Rows with no bbox become empty label files (background/negative images).
Only rows where task contains 'detect' and split is train/val/test are exported.
Multiple boxes per image: manifest stores the primary box; extend the DFUC2020 annotation
parser + this exporter if you need every box.
"""
from __future__ import annotations

import argparse
import csv
import shutil
import sys
from collections import Counter
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default=str(ROOT / "data" / "manifests" / "manifest.csv"))
    ap.add_argument("--out", default=str(ROOT / "data" / "yolo" / "v1"))
    ap.add_argument("--class-name", default="ulcer")
    args = ap.parse_args()

    out = Path(args.out)
    with open(args.manifest, newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    rows = [r for r in rows if "detect" in (r.get("task") or "") and (r.get("split") or "") in ("train", "val", "test")]
    if not rows:
        print("No detect-task rows with an assigned split in the manifest yet (waiting for DFUC 2020 boxes).")
        return 0

    for split in ("train", "val", "test"):
        (out / "images" / split).mkdir(parents=True, exist_ok=True)
        (out / "labels" / split).mkdir(parents=True, exist_ok=True)

    counts = Counter()
    for r in rows:
        split = r["split"]
        src = ROOT / "data" / "raw" / r["source"] / r["rel_path"]
        if not src.exists():
            print("WARN missing file:", src)
            continue
        dst_img = out / "images" / split / f"{r['image_id']}{src.suffix.lower()}"
        shutil.copy2(src, dst_img)
        lines = []
        if (r.get("bbox_xmin") or "").strip():
            w, h = float(r["width"]), float(r["height"])
            x0, y0, x1, y1 = float(r["bbox_xmin"]), float(r["bbox_ymin"]), float(r["bbox_xmax"]), float(r["bbox_ymax"])
            cx, cy = (x0 + x1) / 2 / w, (y0 + y1) / 2 / h
            bw, bh = (x1 - x0) / w, (y1 - y0) / h
            if 0 <= cx <= 1 and 0 <= cy <= 1 and 0 < bw <= 1 and 0 < bh <= 1:
                lines.append(f"0 {cx:.6f} {cy:.6f} {bw:.6f} {bh:.6f}")
                counts[(split, "box")] += 1
            else:
                print(f"WARN bad normalized box for {r['image_id']}: {cx,cy,bw,bh}")
        else:
            counts[(split, "negative")] += 1
        (out / "labels" / split / f"{r['image_id']}.txt").write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")

    data = {
        "path": str(out.resolve()).replace("\\", "/"),
        "train": "images/train",
        "val": "images/val",
        "test": "images/test",
        "nc": 1,
        "names": [args.class_name],
    }
    (out / "data.yaml").write_text(yaml.safe_dump(data, sort_keys=False), encoding="utf-8")
    print(f"exported {len(rows)} detect rows -> {out}")
    for split in ("train", "val", "test"):
        print(f"  {split:5s} boxes={counts[(split, 'box')]}  negatives={counts[(split, 'negative')]}")
    print(f"data.yaml -> {out / 'data.yaml'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
