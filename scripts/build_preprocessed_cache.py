"""Precompute frozen preprocessing outputs for every manifest row (fast training/eval cache).

Usage:
    .venv\\Scripts\\python.exe scripts/build_preprocessed_cache.py
    .venv\\Scripts\\python.exe scripts\\build_preprocessed_cache.py --workers 8

Writes PNGs (224x224 RGB uint8, output of wound.preprocess.preprocess_rgb) to
data/cache/<preprocess.VERSION>/<image_id>.png + cache_meta.json.
Rows whose cache file is missing are recomputed; stale files are left alone.
"""
from __future__ import annotations

import argparse
import csv
import json
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from wound import preprocess  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default=str(ROOT / "data" / "manifests" / "manifest.csv"))
    ap.add_argument("--workers", type=int, default=8)
    ap.add_argument("--force", action="store_true", help="recompute even if cache file exists")
    args = ap.parse_args()

    cache_dir = ROOT / "data" / "cache" / preprocess.VERSION
    cache_dir.mkdir(parents=True, exist_ok=True)
    with open(args.manifest, newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))

    todo = [r for r in rows if args.force or not (cache_dir / f"{r['image_id']}.png").exists()]
    print(f"rows: {len(rows)}  to compute: {len(todo)}  workers: {args.workers}  -> {cache_dir}")

    def work(r: dict) -> tuple[str, str | None]:
        try:
            src = ROOT / "data" / "raw" / r["source"] / r["rel_path"]
            x = preprocess.preprocess_rgb(preprocess.load_rgb(src))
            Image.fromarray(x).save(cache_dir / f"{r['image_id']}.png", compress_level=1)
            return r["image_id"], None
        except Exception as e:  # noqa: BLE001
            return r["image_id"], str(e)

    t0 = time.time()
    errors = []
    if todo:
        done = 0
        with ThreadPoolExecutor(max_workers=args.workers) as ex:
            for iid, err in ex.map(work, todo):
                done += 1
                if err:
                    errors.append((iid, err))
                if done % 250 == 0 or done == len(todo):
                    print(f"  {done}/{len(todo)}  ({time.time() - t0:.1f}s)")
    meta = {
        "preprocess_version": preprocess.VERSION,
        "preprocess_hash": preprocess.VERSION_HASH,
        "n_manifest_rows": len(rows),
        "n_computed_this_run": len(todo),
        "n_errors": len(errors),
        "image_size": [224, 224],
        "format": "PNG RGB uint8, already preprocessed",
    }
    (cache_dir / "cache_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    if errors:
        print("ERRORS:", errors[:10])
        return 1
    print(f"cache ready: {len(rows)} images in {time.time() - t0:.1f}s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
