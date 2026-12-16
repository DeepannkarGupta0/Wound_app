"""Synthetic-fixture test for the DFUC 2020/2021 adapters (does NOT touch real manifest).

Creates temporary tiny fixture folders under data/raw/dfuc2020 & data/raw/dfuc2021,
runs build_manifest.py -> temp manifest, validates rows, then removes fixtures.
Run:  .venv\\Scripts\\python.exe scripts\\test_dfuc_adapters.py
"""
from __future__ import annotations

import csv
import json
import shutil
import subprocess
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
TMP = ROOT / "data" / "manifests" / "_test_manifest.csv"


def main() -> int:
    fx20 = RAW / "dfuc2020"
    fx21 = RAW / "dfuc2021"
    if fx20.exists() or fx21.exists():
        print("fixture dirs already exist; refusing to overwrite")
        return 1
    real_dedup = ROOT / "data" / "manifests" / "dedup_report.csv"
    dedup_backup = real_dedup.read_bytes() if real_dedup.exists() else None
    try:
        # ---- DFUC2020 fixture: train/test folders with unique stems; CSV xyxy boxes + COCO json box
        (fx20 / "train").mkdir(parents=True)
        (fx20 / "test").mkdir(parents=True)
        for i in range(1, 4):
            Image.new("RGB", (640, 480), (110 + i * 11, 80, 60)).save(fx20 / "train" / f"img{i}.jpg")
        for i, col in ((4, (200, 30, 30)), (5, (30, 200, 30))):
            Image.new("RGB", (640, 480), col).save(fx20 / "test" / f"img{i}.jpg")
        with (fx20 / "train_labels.csv").open("w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["image", "xmin", "ymin", "xmax", "ymax"])
            w.writerow(["img1.jpg", 10, 20, 110, 120])
            w.writerow(["img2.jpg", 50, 60, 150, 160])
            w.writerow(["img2.jpg", 5, 5, 25, 25])  # second box -> primary only stored
            w.writerow(["img3.jpg", 0, 0, 80, 80])
        coco = {"images": [{"id": 1, "file_name": "test/img4.jpg"}],
                "annotations": [{"image_id": 1, "bbox": [30, 40, 100, 100], "category_id": 1}]}
        (fx20 / "test_labels.json").write_text(json.dumps(coco), encoding="utf-8")
        # VOC xml for img5 would add a box; img5 stays box-less (negative) in this fixture

        # ---- DFUC2021 fixture: train/ + test/ folders, metadata.csv one-hot with patient_id + unlabeled row
        (fx21 / "train").mkdir(parents=True)
        (fx21 / "test").mkdir(parents=True)
        for i in range(1, 6):
            sub = "train" if i <= 3 else "test"
            Image.new("RGB", (224, 224), (i * 30, 60 + i * 5, 90)).save(fx21 / sub / f"{i:06d}.jpg")
        with (fx21 / "metadata.csv").open("w", newline="", encoding="utf-8") as f:
            w = csv.writer(f)
            w.writerow(["image", "patient_id", "none", "infection", "ischaemia", "both"])
            w.writerow(["train/000001.jpg", "P1", 1, 0, 0, 0])
            w.writerow(["train/000002.jpg", "P1", 0, 1, 0, 0])
            w.writerow(["train/000003.jpg", "P2", 0, 0, 1, 0])
            w.writerow(["test/000004.jpg", "P3", 0, 0, 0, 1])
            w.writerow(["test/000005.jpg", "P4", 0, 0, 0, 0])  # unlabeled -> skip

        # run build_manifest to temp
        r = subprocess.run([sys.executable, str(ROOT / "scripts" / "build_manifest.py"),
                            "--manifest-out", str(TMP)], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print(r.stdout)
        if r.returncode != 0:
            print(r.stderr)
            return 1
        with TMP.open(newline="", encoding="utf-8") as f:
            rows = list(csv.DictReader(f))
        by_src = {}
        for row in rows:
            by_src.setdefault(row["source"], []).append(row)
        d20 = by_src.get("dfuc2020", [])
        d21 = by_src.get("dfuc2021", [])
        print("\n--- fixture rows: dfuc2020:", len(d20), "dfuc2021:", len(d21))
        for row in d20 + d21:
            print(" ", row["image_id"], row["source_split"], row["wound_type"], row["source_label"],
                  "tier=" + row["tier"], "group=" + row["patient_group"],
                  f"bbox={row['bbox_xmin']},{row['bbox_ymin']},{row['bbox_xmax']},{row['bbox_ymax']}")
        # assertions
        assert len(d20) == 5, len(d20)
        assert sum(1 for r in d20 if r["bbox_xmin"]) == 4, "expected 4 boxes (3 train + 1 json test)"
        assert len(d21) == 4, len(d21)
        tiers = sorted(r["tier"] for r in d21)
        assert tiers == ["1", "3", "3", "3"], tiers
        assert sum(1 for r in d21 if r["patient_group"] == "dfuc2021:case:P1") == 2
        assert sorted(r["source_split"] for r in d21) == ["test", "train", "train", "train"], [r["source_split"] for r in d21]
        assert sorted(r["wound_type"] for r in d20) == ["dfu", "dfu", "dfu", "dfu", "unknown"], [r["wound_type"] for r in d20]
        # validate temp manifest file with validator (taxonomy check)
        v = subprocess.run([sys.executable, str(ROOT / "scripts" / "validate_manifest.py"), str(TMP)],
                           cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print("\n--- validator on combined real+fixture manifest:")
        print(v.stdout[-1200:])
        assert v.returncode == 0, "validator failed"
        print("ALL FIXTURE ASSERTIONS PASSED")
        return 0
    finally:
        for p in (fx20, fx21):
            shutil.rmtree(p, ignore_errors=True)
        if TMP.exists():
            TMP.unlink()
        # restore the real dedup_report.csv (the test manifest was written in the same folder)
        if dedup_backup is not None:
            real_dedup.write_bytes(dedup_backup)


if __name__ == "__main__":
    raise SystemExit(main())
