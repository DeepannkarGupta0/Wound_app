"""Build a duplicate-free grouped split for the Kaggle wound-classification gate dataset.

The dataset contains 1,470 base images + 1,470 mirrored copies (plus a few
near-duplicate base images under different numbers). We group:
  - each image with its mirrored copy (same filename with 'mirrored_' prefix), and
  - base images that are near-identical in the same class (mirror-aware dHash <= 2
    and 32x32 RGB MSE < 400).
Then groups are split 70/15/15 stratified by class (seed 42), so mirrored or
duplicate copies never appear on both sides of a split.

Usage:
    .venv\\Scripts\\python.exe scripts/make_wound_type_grouped_split.py
Output:
    data/manifests/kaggle_woundtype_grouped_split.csv
"""
from __future__ import annotations

import csv
import random
import sys
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))
from train_wound_type import load_samples  # noqa: E402

OUT = ROOT / "data" / "manifests" / "kaggle_woundtype_grouped_split.csv"
LUT = np.array([bin(i).count("1") for i in range(256)], dtype=np.uint8)


def dhash_pair(im):
    def h(x):
        a = np.array(x.convert("L").resize((9, 8), Image.BILINEAR), dtype=np.int16)
        bits = (a[:, 1:] > a[:, :-1]).flatten()
        v = 0
        for b in bits:
            v = (v << 1) | int(bool(b))
        return np.uint64(v)
    return h(im), h(ImageOps.mirror(im))


def main() -> int:
    samples, classes = load_samples()
    n = len(samples)
    # 1) pair each file with its mirrored copy (same class + base filename)
    groups = defaultdict(list)
    for i, s in enumerate(samples):
        nm = s["orig"].name
        base = nm[len("mirrored_"):] if nm.startswith("mirrored_") else nm
        groups[(s["label"], base)].append(i)
    print("base groups:", len(groups), "sizes:", Counter(len(v) for v in groups.values()))

    # 2) find near-duplicate base groups (same class) using mirror-aware dHash + pixel MSE
    rep_keys = sorted(groups.keys())
    reps = []
    for lab, base in rep_keys:
        idx = groups[(lab, base)]
        non = [i for i in idx if not samples[i]["orig"].name.startswith("mirrored_")]
        i = non[0] if non else idx[0]
        im = Image.open(samples[i]["orig"])
        h1, h2 = dhash_pair(im)
        p32 = im.convert("RGB").resize((32, 32), Image.BILINEAR)
        a32 = np.array(p32, dtype=np.float32)
        b32 = np.array(ImageOps.mirror(p32), dtype=np.float32)
        im.close()
        reps.append((h1, h2, a32, b32))

    h1 = np.array([r[0] for r in reps], dtype=np.uint64)
    h2 = np.array([r[1] for r in reps], dtype=np.uint64)

    def dist_block(a, b):
        xb = np.bitwise_xor(a[:, None], b[None, :]).view(np.uint8).reshape(len(a), len(b), 8)
        return LUT[xb].sum(axis=2).astype(np.int16)

    d = np.minimum(
        np.minimum(dist_block(h1, h1), dist_block(h1, h2)),
        np.minimum(dist_block(h1, h2).T, dist_block(h1, h1)),
    )
    parent = list(range(len(rep_keys)))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    def union(a, b):
        ra, rb = find(a), find(b)
        if ra != rb:
            parent[rb] = ra

    merges = 0
    ii, jj = np.where(d <= 2)
    for a, b in zip(ii, jj):
        if a >= b:
            continue
        if rep_keys[a][0] != rep_keys[b][0]:
            continue
        i1 = reps[a][2]; i2 = reps[b][2]; i2m = reps[b][3]
        mse = min(float(((i1 - i2) ** 2).mean()), float(((i1 - i2m) ** 2).mean()))
        if mse < 400:
            union(int(a), int(b))
            merges += 1
    print("near-duplicate base merges:", merges)

    group_images = defaultdict(list)
    for gi, key in enumerate(rep_keys):
        for i in groups[key]:
            group_images[find(gi)].append(i)
    # class per merged group (all same class by construction)
    group_list = []
    for gid, idx in group_images.items():
        lab = samples[idx[0]]["label"]
        assert len({samples[i]["label"] for i in idx}) == 1
        group_list.append((gid, lab, idx))
    print("final groups:", len(group_list), "images:", sum(len(g[2]) for g in group_list),
          "sizes:", Counter(len(g[2]) for g in group_list))

    # 3) stratified 70/15/15 split by groups per class
    rnd = random.Random(42)
    by_class = defaultdict(list)
    for g in group_list:
        by_class[g[1]].append(g)
    split_of = {}
    for ci in sorted(by_class):
        gs = sorted(by_class[ci], key=lambda x: x[0])
        rnd.shuffle(gs)
        m = len(gs)
        n_train = int(0.70 * m)
        n_val = int(0.15 * m)
        for k, (gid, lab, idx) in enumerate(gs):
            sp = "train" if k < n_train else ("val" if k < n_train + n_val else "test")
            for i in idx:
                split_of[i] = (sp, f"g{gid}")

    OUT.parent.mkdir(parents=True, exist_ok=True)
    rows = []
    for i, s in enumerate(samples):
        sp, gid = split_of[i]
        nm = s["orig"].name
        base = nm[len("mirrored_"):] if nm.startswith("mirrored_") else nm
        rows.append({"class": classes[s["label"]], "file_name": nm, "base_name": base,
                     "group": gid, "split": sp})
    with OUT.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["class", "file_name", "base_name", "group", "split"])
        w.writeheader(); w.writerows(rows)
    print("split counts:", Counter(r["split"] for r in rows))
    print("split by class:", {classes[ci]: dict(Counter(r["split"] for r in rows if r["class"] == classes[ci])) for ci in range(len(classes))})
    print("wrote", OUT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
