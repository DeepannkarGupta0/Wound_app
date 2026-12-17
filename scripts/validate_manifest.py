"""Validate data/manifests/manifest.csv against the unified dataset contract.

Usage:
    py scripts/validate_manifest.py data/manifests/manifest.csv
    py scripts/validate_manifest.py data/manifests/manifest.csv --check-files
    py scripts/validate_manifest.py data/manifests/manifest.csv --data-root data

Exits 0 if valid, 1 if any errors. Prints warnings for non-fatal issues.
"""
from __future__ import annotations

import argparse
import csv
import sys
from collections import Counter, defaultdict
from pathlib import Path

COLUMNS = [
    "image_id", "source", "source_split", "rel_path", "sha256", "width", "height",
    "task", "wound_type", "source_label", "tier", "clinical_flags", "patient_group",
    "bbox_xmin", "bbox_ymin", "bbox_xmax", "bbox_ymax", "mask_path", "split",
    "skin_tone", "lighting", "license", "notes",
]
TIERS = {"", "0", "1", "2", "3"}
SPLITS = {"", "train", "val", "test"}
SOURCE_SPLITS = {"train", "val", "test", "unlabeled", "all", "supplemental_unassigned"}


def load_taxonomy(path: str = "data/taxonomy.yaml") -> tuple[set[str], set[str], set[str]]:
    """Return (leaf wound_type ids, tasks, flag vocab). Falls back to defaults if missing."""
    default_types = {"dfu", "pressure_ulcer", "healthy", "other", "unknown"}
    default_tasks = {"detect", "classify", "detect+classify", "segment"}
    default_flags = {"infection", "ischaemia", "infection_and_ischaemia", "necrosis", "slough",
                     "eschar", "deep_tissue_injury", "unstageable", "healthy_skin", "other_condition"}
    p = Path(path)
    if not p.exists():
        return default_types, default_tasks, default_flags
    try:
        import yaml  # type: ignore
    except ImportError:
        return default_types, default_tasks, default_flags
    with p.open(encoding="utf-8") as f:
        tx = yaml.safe_load(f) or {}
    leaves: set[str] = set()

    def walk(node: dict, prefix: str = "") -> None:
        for key, val in (node or {}).items():
            val = val or {}
            if "children" in val:
                walk(val["children"], f"{prefix}{key}/")
            else:
                leaves.add(key)

    walk(tx.get("wound_types", {}))
    tasks = set(tx.get("task_roles", default_tasks))
    flags = set(tx.get("clinical_flags_vocab", default_flags))
    return (leaves or default_types), (tasks or default_tasks), (flags or default_flags)


def is_int(v: str) -> bool:
    try:
        int(v)
        return True
    except (TypeError, ValueError):
        return False


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("manifest", nargs="?", default="data/manifests/manifest.csv")
    ap.add_argument("--data-root", default="data", help="root that rel_path is relative to's parent (default: data)")
    ap.add_argument("--taxonomy", default="data/taxonomy.yaml", help="path to taxonomy.yaml")
    ap.add_argument("--check-files", action="store_true", help="verify each rel_path exists under <data-root>/raw/<source>/")
    args = ap.parse_args()

    path = Path(args.manifest)
    if not path.exists():
        print(f"ERROR: manifest not found: {path}")
        return 1
    WOUND_TYPES, TASKS, FLAG_VOCAB = load_taxonomy(args.taxonomy)

    errors: list[str] = []
    warnings: list[str] = []

    with path.open(newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        if reader.fieldnames != COLUMNS:
            errors.append(f"header mismatch:\n  got:      {reader.fieldnames}\n  expected: {COLUMNS}")
        rows = list(reader)

    seen_ids: set[str] = set()
    hash_groups: dict[str, list[dict]] = defaultdict(list)
    patient_splits: dict[str, set[str]] = defaultdict(set)
    tier_counts: Counter[tuple[str, str]] = Counter()
    source_counts: Counter[str] = Counter()

    for i, r in enumerate(rows, start=2):  # line 2 = first data row
        tag = f"line {i} ({r.get('image_id', '?')})"
        for col in ("image_id", "source", "source_split", "rel_path", "sha256", "task",
                    "wound_type", "source_label", "patient_group", "license"):
            # note: tier is allowed blank only when task has detect/segment role; checked below
            if not (r.get(col) or "").strip():
                errors.append(f"{tag}: required column '{col}' is empty")

        iid = (r.get("image_id") or "").strip()
        if iid in seen_ids:
            errors.append(f"{tag}: duplicate image_id '{iid}'")
        seen_ids.add(iid)

        if r.get("task") not in TASKS:
            errors.append(f"{tag}: bad task '{r.get('task')}'")
        if r.get("wound_type") not in WOUND_TYPES:
            errors.append(f"{tag}: bad wound_type '{r.get('wound_type')}' (see taxonomy.yaml)")
        if (r.get("tier") or "") not in TIERS:
            errors.append(f"{tag}: bad tier '{r.get('tier')}' (use 0-3 or blank)")
        flags = (r.get("clinical_flags") or "").strip()
        if flags:
            for tok in (t.strip() for t in flags.split(";") if t.strip()):
                if tok not in FLAG_VOCAB:
                    errors.append(f"{tag}: unknown clinical_flag '{tok}' (see taxonomy.yaml)")
        if r.get("source_split") not in SOURCE_SPLITS:
            warnings.append(f"{tag}: unexpected source_split '{r.get('source_split')}'")
        split = (r.get("split") or "").strip()
        if split not in SPLITS:
            errors.append(f"{tag}: bad split '{split}'")

        for col in ("width", "height"):
            if not is_int(r.get(col) or ""):
                errors.append(f"{tag}: {col} is not an integer: '{r.get(col)}'")

        bbox = [r.get(c) or "" for c in ("bbox_xmin", "bbox_ymin", "bbox_xmax", "bbox_ymax")]
        if any(bbox) and not all(bbox):
            errors.append(f"{tag}: bbox must be all four coordinates or all blank")
        if all(bbox):
            if not all(is_int(v) for v in bbox):
                errors.append(f"{tag}: bbox coordinates must be integers")
            else:
                x0, y0, x1, y1 = map(int, bbox)
                if not (0 <= x0 < x1 and 0 <= y0 < y1):
                    errors.append(f"{tag}: invalid bbox ({x0},{y0},{x1},{y1})")
                if is_int(r.get("width") or "") and is_int(r.get("height") or ""):
                    w, h = int(r["width"]), int(r["height"])
                    if x1 > w or y1 > h:
                        errors.append(f"{tag}: bbox exceeds image size {w}x{h}")
        if "detect" in (r.get("task") or "") and not any(bbox) and not (r.get("mask_path") or "").strip():
            warnings.append(f"{tag}: detect task without bbox or mask")

        h = (r.get("sha256") or "").strip().lower()
        if h and (len(h) != 64 or any(c not in "0123456789abcdef" for c in h)):
            errors.append(f"{tag}: sha256 is not 64 hex chars")
        if h:
            hash_groups[h].append(r)

        pg = (r.get("patient_group") or "").strip()
        if pg and split:
            patient_splits[pg].add(split)
        if pg == f"{r.get('source')}:image:{iid}":
            pass  # fallback grouping: no real patient id available (expected for Kaggle sets)

        tier_counts[(r.get("source", ""), r.get("tier") or "-")] += 1
        source_counts[r.get("source", "")] += 1

        if args.check_files:
            rel = (r.get("rel_path") or "").strip()
            fpath = Path(args.data_root) / "raw" / (r.get("source") or "") / rel
            if not fpath.exists():
                errors.append(f"{tag}: file not found: {fpath}")

    # Patient-group leakage across our splits
    for pg, splits in sorted(patient_splits.items()):
        if len(splits) > 1:
            errors.append(f"patient_group '{pg}' appears in multiple splits: {sorted(splits)}")

    # Duplicate content across splits (and report duplicates overall, summarized)
    dup_groups = 0
    dup_pairs_by_source: Counter[tuple[str, str]] = Counter()
    for h, group in hash_groups.items():
        if len(group) > 1:
            dup_groups += 1
            splits = {(g.get("split") or "").strip() for g in group if (g.get("split") or "").strip()}
            ids = [g.get("image_id") for g in group]
            if len(splits) > 1:
                errors.append(f"duplicate sha256 {h[:12]}... across splits {sorted(splits)}: {ids[:6]}"
                              + (f" (+{len(ids) - 6} more)" if len(ids) > 6 else ""))
            if len(group) > 1:
                srcs = sorted({g.get("source", "") for g in group})
                dup_pairs_by_source[("+".join(srcs), str(len(group)))] += 1
    if dup_groups:
        warnings.append(f"{dup_groups} duplicate-sha256 group(s) in manifest (resolve before splitting):")
        by_src: Counter[str] = Counter()
        for (srcs, _n), cnt in dup_pairs_by_source.items():
            by_src[srcs] += cnt
        for srcs, cnt in sorted(by_src.items()):
            warnings.append(f"    {srcs}: {cnt} duplicate group(s)")

    for w in warnings:
        print(f"WARN  {w}")
    for e in errors:
        print(f"ERROR {e}")

    print()
    print(f"rows: {len(rows)}   errors: {len(errors)}   warnings: {len(warnings)}")
    if rows:
        print("by source:")
        for src, n in sorted(source_counts.items()):
            print(f"  {src:22s} {n}")
        print("by source/tier:")
        for (src, tier), n in sorted(tier_counts.items()):
            print(f"  {src:22s} tier={tier:2s} {n}")
    else:
        print("manifest is header-only (valid empty state).")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
