"""Patient-grouped stratified train/val/test split for the unified manifest.

Usage:
    py scripts/split_manifest.py                       # writes split column into manifest.csv (backup kept)
    py scripts/split_manifest.py --dry-run             # show split stats without writing
    py scripts/split_manifest.py --seed 42 --ratios 0.70 0.15 0.15

Rules enforced:
  - Every row sharing a `patient_group` lands in the SAME split.
  - Every exact `sha256` lands in the SAME split (already deduped, but checked).
  - Stratified on (wound_type, tier) so rare/urgent classes are represented in val/test.
  - Deterministic for a given seed (hash of seed + group id -> ordering).
  - Rows with blank tier (detect-only datasets in future) are stratified by task/source separately.

NOTE: re-run this whenever manifest.csv changes (e.g. DFUC arrives). It rewrites only
the `split` column and keeps a timestamped backup of the previous manifest.
"""
from __future__ import annotations

import argparse
import csv
import hashlib
import shutil
import sys
from collections import Counter, defaultdict
from datetime import datetime
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "data" / "manifests" / "manifest.csv"
LABEL_MAP = ROOT / "data" / "label_map.yaml"


def stable_key(seed: int, group: str) -> str:
    return hashlib.sha256(f"{seed}:{group}".encode()).hexdigest()


def stratum_of(row: dict) -> str:
    tier = (row.get("tier") or "").strip()
    if tier:
        return f"{row.get('wound_type', '?')}|tier{tier}"
    return f"{row.get('task', '?')}|unlabelled"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default=str(MANIFEST))
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--ratios", nargs=3, type=float, default=[0.70, 0.15, 0.15], metavar=("TRAIN", "VAL", "TEST"))
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    ratios = args.ratios
    if abs(sum(ratios) - 1.0) > 1e-6:
        print(f"ERROR: ratios must sum to 1.0, got {ratios}")
        return 1

    path = Path(args.manifest)
    with path.open(newline="", encoding="utf-8-sig") as f:
        reader = csv.DictReader(f)
        fieldnames = reader.fieldnames
        rows = list(reader)
    if not rows:
        print("ERROR: manifest has no rows")
        return 1

    # sources with official patient-level train/val splits that must be preserved
    lm = yaml.safe_load(LABEL_MAP.open(encoding="utf-8")) or {}
    preserve_sources = {s for s, cfg in (lm.get("sources") or {}).items()
                        if (cfg or {}).get("split_policy") == "preserve_source_split"}

    # group rows by patient_group; a group must belong to a single stratum
    # (preserved-split rows are not re-allocated)
    groups: dict[str, list[dict]] = defaultdict(list)
    for r in rows:
        if r["source"] not in preserve_sources:
            groups[r["patient_group"]].append(r)

    group_stratum: dict[str, str] = {}
    group_size: dict[str, int] = {}
    for g, grs in groups.items():
        strata = {stratum_of(r) for r in grs}
        if len(strata) > 1:
            # rare: group spans labels (e.g. dataset-level shared group) -> merge into combined stratum
            group_stratum[g] = "+".join(sorted(strata))
        else:
            group_stratum[g] = next(iter(strata))
        group_size[g] = len(grs)

    by_stratum: dict[str, list[str]] = defaultdict(list)
    for g, s in group_stratum.items():
        by_stratum[s].append(g)

    group_split: dict[str, str] = {}
    for stratum, gs in sorted(by_stratum.items()):
        gs_sorted = sorted(gs, key=lambda g: stable_key(args.seed, g))
        total = sum(group_size[g] for g in gs_sorted)
        targets = [total * r for r in ratios]
        counts = [0, 0, 0]
        # ensure val/test get at least the smallest group if stratum has >= 3 groups
        for g in gs_sorted:
            # choose split that is furthest below its target (normalized by target), preferring train on ties
            deficits = []
            for i in range(3):
                tgt = max(targets[i], 1e-9)
                deficits.append((counts[i] / tgt, i))
            deficits.sort()
            pick = deficits[0][1]
            group_split[g] = ["train", "val", "test"][pick]
            counts[pick] += group_size[g]

    for r in rows:
        if r["source"] in preserve_sources:
            ss = (r.get("source_split") or "").strip()
            # preserve official split; supplemental_unassigned (or anything else) stays unassigned
            r["split"] = ss if ss in ("train", "val", "test") else ""
        else:
            r["split"] = group_split[r["patient_group"]]

    # sanity: no group spans splits; no sha across splits (ignore rows left unassigned)
    grp_splits: dict[str, set[str]] = defaultdict(set)
    hash_splits: dict[str, set[str]] = defaultdict(set)
    for r in rows:
        if not r["split"]:
            continue
        grp_splits[r["patient_group"]].add(r["split"])
        hash_splits[r["sha256"]].add(r["split"])
    leaks = [g for g, s in grp_splits.items() if len(s) > 1]
    hash_leaks = [h for h, s in hash_splits.items() if len(s) > 1]
    if leaks or hash_leaks:
        print(f"ERROR: leakage detected groups={len(leaks)} hashes={len(hash_leaks)}")
        return 1

    n_preserved = sum(1 for r in rows if r["source"] in preserve_sources)
    print(f"rows: {len(rows)}   allocated groups: {len(groups)}   preserved-source rows: {n_preserved} "
          f"({', '.join(sorted(preserve_sources)) or 'none'})   seed: {args.seed}   ratios: {ratios}")
    print("\nsplit distribution:")
    c = Counter((r["split"], r["wound_type"], r["tier"] or "-") for r in rows)
    for split in ("train", "val", "test"):
        sub = {k: v for k, v in c.items() if k[0] == split}
        print(f"  {split:5s} total={sum(sub.values()):5d}  " +
              "  ".join(f"{wt}/T{t}:{n}" for (_, wt, t), n in sorted(sub.items(), key=lambda kv: (kv[0][1], kv[0][2]))))
    print("\nper source:")
    cs = Counter((r["split"], r["source"]) for r in rows)
    for src in sorted({r["source"] for r in rows}):
        print(f"  {src:20s} " + "  ".join(f"{s}={cs[(s, src)]}" for s in ("train", "val", "test"))
              + f"  unassigned={cs[('', src)]}")

    if args.dry_run:
        print("\n(dry run — manifest not modified)")
        return 0

    ts = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = path.with_name(f"manifest.pre-split-{ts}.csv")
    shutil.copy2(path, backup)
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fieldnames)
        w.writeheader()
        w.writerows(rows)
    print(f"\nupdated {path} (backup: {backup.name})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
