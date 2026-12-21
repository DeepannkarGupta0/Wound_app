"""Download a public Hugging Face dataset repo file-by-file via resolve URLs.

Usage:
    python scripts/download_hf_dataset.py --repo Sonulee/SurgWound --dest data/raw/surgwound
"""
from __future__ import annotations

import argparse
import json
import sys
import time
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True)
    ap.add_argument("--dest", required=True)
    ap.add_argument("--workers", type=int, default=6)
    ap.add_argument("--include", default="", help="optional comma-separated path substrings to include")
    args = ap.parse_args()
    dest = Path(args.dest)
    dest.mkdir(parents=True, exist_ok=True)
    api = f"https://huggingface.co/api/datasets/{args.repo}/tree/main?recursive=true&limit=1000"
    items = []
    next_url = api
    while next_url:
        req = urllib.request.Request(next_url, headers={"User-Agent": "Mozilla/5.0"})
        with urllib.request.urlopen(req, timeout=60) as resp:
            items.extend(json.load(resp))
            link = resp.headers.get("Link", "")
        next_url = None
        for part in link.split(","):
            if 'rel="next"' in part:
                next_url = part.split(";")[0].strip().strip("<>")
                break
    files = [x for x in items if x.get("type") == "file" and x.get("path") != ".gitattributes"]
    if args.include:
        pats = [p.strip() for p in args.include.split(",") if p.strip()]
        files = [x for x in files if any(p in x["path"] for p in pats)]
    total = sum(x.get("size", 0) or 0 for x in files)
    print(f"downloading {len(files)} files ({total / 1e6:.1f} MB) from {args.repo} -> {dest}")

    def fetch(x):
        rel = x["path"]
        size_hint = x.get("size") or 0
        out = dest / rel
        if out.exists() and (size_hint == 0 or out.stat().st_size == size_hint):
            return rel, 0, "skip"
        out.parent.mkdir(parents=True, exist_ok=True)
        url = f"https://huggingface.co/datasets/{args.repo}/resolve/main/{urllib.parse.quote(rel)}"
        for attempt in range(4):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
                with urllib.request.urlopen(req, timeout=120) as r, out.open("wb") as f:
                    while True:
                        chunk = r.read(1 << 20)
                        if not chunk:
                            break
                        f.write(chunk)
                return rel, out.stat().st_size, "ok"
            except Exception as e:  # noqa: BLE001
                if attempt == 3:
                    return rel, 0, f"ERR {e}"
                time.sleep(2 * (attempt + 1))

    done = 0; bytes_done = 0; errors = []
    with ThreadPoolExecutor(max_workers=args.workers) as ex:
        futs = [ex.submit(fetch, x) for x in files]
        for fut in as_completed(futs):
            rel, n, st = fut.result()
            done += 1; bytes_done += n
            if st.startswith("ERR"):
                errors.append((rel, st))
            if done % 50 == 0 or done == len(files):
                print(f"  {done}/{len(files)}  {bytes_done / 1e6:.1f} MB  errors={len(errors)}", flush=True)
    if errors:
        print("ERRORS:", errors[:10])
        return 1
    print("done")
    return 0


if __name__ == "__main__":
    import urllib.parse  # noqa: E402
    raise SystemExit(main())
