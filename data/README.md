# data/ — unified dataset contract

Every dataset we use gets normalized into **one manifest**: `data/manifests/manifest.csv`.
One row per (image × task) record. Raw files stay untouched in `data/raw/<source>/`.

## Two axes, built to grow beyond ulcers

Everything is classified on two independent axes defined in **`data/taxonomy.yaml`**:

- **`wound_type`** — *what it is* (hierarchy: `ulcer/dfu`, `ulcer/pressure_ulcer`, later `acute_wound/burn`, `acute_wound/cut_laceration`, ...). Manifest rows always store the **leaf** id.
- **`tier`** — *how urgent* (0 healthy, 1 healing, 2 warning, 3 urgent). The same 4 tiers apply to any future wound type; no schema change needed.

Adding a new wound type later = add a child under `wound_types` in `taxonomy.yaml` + add a source mapping block in `label_map.yaml`. Manifest columns, splits, evaluator stay identical. Optional `clinical_flags` keeps source pathology attributes (infection, ischaemia, necrosis, ...) without overloading the tier.

## Folder layout

```
data/
  README.md                  <- this file (schema + rules)
  taxonomy.yaml              <- wound_type hierarchy + tiers + flag vocabulary (extensible)
  label_map.yaml             <- source label -> tier / wound_type mapping (draft, doctor sign-off pending)
  manifests/
    audit.csv                <- dataset / license audit (one row per dataset)
    manifest.csv             <- unified index (header only until we add rows)
  raw/                       <- downloaded datasets, unmodified (gitignored)
    <source>/
```

## Manifest columns

| column | required | values / notes |
|---|---|---|
| `image_id` | yes | globally unique slug, e.g. `dfuc2021_train_000123`, `kaggle_dfu_normal_0007` |
| `source` | yes | `dfuc2020`, `dfuc2021`, `dfuc2022`, `kaggle_dfu`, `kaggle_pu_stages`, `kaggle_pu_detection`, `woundai_refined` |
| `source_split` | yes | original split name from the dataset: `train`, `val`, `test`, `unlabeled`, `all`, or `supplemental_unassigned` (not re-allocated; stays out of our splits) |
| `rel_path` | yes | path relative to `data/raw/<source>/` (forward slashes) |
| `sha256` | yes | file hash — used for cross-dataset dedupe |
| `width`, `height` | yes | pixels |
| `task` | yes | `detect` (full image + bbox/mask), `classify` (already a wound/healthy patch), `detect+classify`, `segment` (mask only), `detect+segment` (derived box + tissue mask) — see `taxonomy.yaml` |
| `wound_type` | yes | leaf id from `data/taxonomy.yaml` (e.g. `dfu`, `pressure_ulcer`, `healthy`, `leprosy_ulcer`, `burn` later) — hierarchical & extensible |
| `source_label` | yes | verbatim class/folder name from the source dataset |
| `tier` | if labelled | `0` healthy, `1` healing, `2` warning, `3` urgent; **blank** = no tier label |
| `clinical_flags` | no | semicolon-separated controlled tokens from `taxonomy.yaml` (`infection`, `ischaemia`, `slough`, `granulation_tissue`, `necrotic_tissue`, `maceration`, `tendon`, `bone`, ...); for `woundai_refined` derived strictly from tissue classes present in the mask |
| `patient_group` | yes | `source:case_id` (or patient id) if the dataset provides one; otherwise `source:image:<image_id>`. Never leave blank |
| `bbox_xmin,bbox_ymin,bbox_xmax,bbox_ymax` | if task has detect | pixels in the original image; all four or none |
| `mask_path` | no | relative path (from `data/raw/<source>/`) to a single-channel uint8 indexed mask; ignore 255; nearest-neighbour resize only; never train on RGB visualisations (tissue ID schema in `taxonomy.yaml` → `tissue_classes`) |
| `split` | after split freezing | OUR split: `train`, `val`, `test`, or blank until assigned. Assigned **by `patient_group`**, never per-image |
| `skin_tone` | no | later annotation/estimate (e.g. Monk scale 1–10); blank for now |
| `lighting` | no | later annotation (e.g. `good`, `dim`, `flash`, `mixed`); blank for now |
| `license` | yes | inherited from `source` (see `audit.csv`) |
| `notes` | no | anything unusual (augmented copy, low-res, duplicate, etc.) |

## Rules (non-negotiable)

1. **Split by patient/case, never by image.** All rows sharing a `patient_group` stay in the same `split`.
2. **Dedupe before splitting.** Same `sha256` or near-duplicate (perceptual hash) must not land on both sides of a split.
3. **Augmented copies stay with their original** (same split, same patient_group).
4. **No tier = do not use for supervised Stage 2 training/eval.** Rows with blank `tier` are fine for Stage 1 detection/segmentation.
5. **Never mix roles blindly:** DFUC 2021 *patches* train the classifier; DFUC 2020/2022 *full-foot photos* train the detector. Kaggle DFU patches provide healthy (Tier 0) + provisional abnormal (Tier 1). `woundai_refined` LUTSeg = leprosy chronic ulcers, tissue masks + **mask-derived** boxes only; WoundTissue 13 pairs stay `supplemental_unassigned` (non-commercial license).
6. **Tissue masks ≠ clinical labels:** never infer healing status, infection, exudate, wound edge or periwound condition from tissue masks; absent class for a source = "not annotated", not negative.
7. **`source_split` is historical; `split` is ours.** DFUC's own test sets are still usable — e.g. DFUC 2021 test patches can go into our eval or train pool depending on protocol, but `source_split` is preserved for provenance. Sources with `split_policy: preserve_source_split` (e.g. `woundai_refined`) keep official train/val; `supplemental_unassigned` rows stay blank/unassigned.
8. **Rare classes matter:** Tier 3 recall (>0.90) is the headline metric, so ischaemia/infection examples must never be dropped silently.

## Adding a source (workflow)

1. Put raw data in `data/raw/<source>/`.
2. Fill the dataset's row in `data/manifests/audit.csv` (license, counts, layout).
3. Add/confirm its label mapping in `data/label_map.yaml` (doctor sign-off).
4. Add a small adapter function in `scripts/build_manifest.py` (normalize image_id, tier, wound_type, patient_group, bbox/mask) and register it in `ADAPTERS`.
5. Rebuild + validate:
   `py scripts/build_manifest.py`
   `py scripts/validate_manifest.py data/manifests/manifest.csv --check-files`
6. `build_manifest.py` automatically skips exact-hash duplicates and logs them to `data/manifests/dedup_report.csv`.

Existing adapters: `kaggle_dfu`, `kaggle_pu_stages`, `kaggle_pu_detection`, **`woundai_refined`** (LUTSeg + WoundTissue tissue masks, derived boxes, flags from masks, preserved LUTSeg split, WoundTissue supplemental), **`dfuc2020`** (detect + bbox, CSV/COCO/VOC auto-detect), **`dfuc2021`** (classify + case ids, one-hot or single label column). Tested on synthetic fixtures via `scripts/test_dfuc_adapters.py`. See `DFUC_INGESTION.md` for the step-by-step runbook when the data arrives. `dfuc2022` (optional segment/mask) adapter not written yet.

## Tissue segmentation schema (`woundai_refined`)

Single-channel uint8 PNG indexed masks. Harmonized IDs (see `taxonomy.yaml` → `tissue_classes`):
`0 background · 1 epithelial_tissue · 2 slough · 3 granulation_tissue · 4 necrotic_tissue · 5 other_tissue · 6 maceration · 7 tendon · 8 bone · 255 ignore/void`.
LUTSeg covers IDs 0–5 (141 images, 39 pseudonymised patients, official patient-level split 111 train / 30 val, CC BY 4.0); WoundTissue adds 6/8 (+7 tendon per source README) in only 13 supplied pairs kept `supplemental_unassigned` (CC BY-NC-SA 4.0, non-commercial). Masks: nearest-neighbour only, ignore 255, source-aware training/eval, never train on RGB visualisations. No tier/infection/exudate labels in this source.
