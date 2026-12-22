"""Create a zip bundle of the core raw datasets for uploading to Kaggle/Colab.

Usage:  .venv\\Scripts\\python.exe scripts/make_free_gpu_bundle.py
Output: free_gpu/wound_twa_raw_data.zip (gitignored)
"""
from __future__ import annotations

import json
import sys
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RAW = ROOT / "data" / "raw"
OUT = ROOT / "free_gpu" / "wound_twa_raw_data.zip"

# (relative path under data/raw, include_subpath or None)
CORE = [
    ("woundai_refined", None),
    ("dfutissuesegnet", "DFUTissueSegNet-main/DFUTissue"),
    ("woundtils_mg_github", None),
    ("woundcarevqa", "woundcarevqa.json"),
    ("woundcarevqa", "extracted"),
    ("kaggle_footulcer", "FootUlcer"),
    ("kaggle_wound_classification", None),
]


def main() -> int:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    t0 = time.time(); n = 0; total = 0
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=3) as zf:
        for d, sub in CORE:
            base = RAW / d
            if not base.exists():
                print("skip missing", d); continue
            target = base / sub if sub else base
            if target.is_file():
                arc = Path("data/raw") / d / target.relative_to(base)
                zf.write(target, arc.as_posix()); n += 1; total += target.stat().st_size
            elif target.is_dir():
                for p in sorted(target.rglob("*")):
                    if p.is_file():
                        arc = Path("data/raw") / d / p.relative_to(base)
                        zf.write(p, arc.as_posix()); n += 1; total += p.stat().st_size
            else:
                print("skip missing subpath", target)
            if n and n % 500 < 10:
                print(f"  zipped {n} files ({total / 1e6:.1f} MB raw) {time.time() - t0:.0f}s", flush=True)
    meta = {"files": n, "raw_mb": round(total / 1e6, 1), "zip_mb": round(OUT.stat().st_size / 1e6, 1),
            "note": "Unzip at repo root: unzip wound_twa_raw_data.zip -d /kaggle/working/Wound_app; includes data/raw/... paths."}
    (OUT.parent / "bundle_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    print(json.dumps(meta, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
