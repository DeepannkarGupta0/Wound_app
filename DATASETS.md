# DATASETS.md — collection & access tracker

Goal for today: start collection of every dataset, and record license + contents facts
while downloading. Do **not** commit raw data to git (`data/raw/` is ignored).

Status legend: `NOT_STARTED` → `REQUESTED` → `DOWNLOADED` → `AUDITED` → `READY`

## 1. Datasets in scope (per PHASE0.md)

| id | Dataset | Access route | License / status | What's inside | Role |
|---|---|---|---|---|---|
| `dfuc2020` | DFUC 2020 (Diabetic Foot Ulcer Challenge) | Email formal request to **m.yap@mmu.ac.uk** (per challenge site / paper) | Non-commercial research only; NHS REC 15/NW/0539. `NOT_STARTED` | 2,000 train + 200 val + 2,000 test full-foot photos with ulcer bounding boxes (xmin,ymin,xmax,ymax). Test set also contains healthy feet + other conditions. Skin tone: train ~1,987 white / 13 non-white, test ~1,938 / 62 non-white. Same ulcer can appear multiple times (different visits/angles). | Stage 1 detector (+ hard negatives for "no wound") |
| `dfuc2021` | DFUC 2021 (Classification of Infection & Ischaemia) | Request via DFU Grand Challenge (dfu2021.grand-challenge.org) | Research-only data agreement. `NOT_STARTED` | 15,683 DFU patches: 5,955 train (2,555 infection only, 227 ischaemia only, 621 both, 2,552 control), 5,734 test, 3,994 unlabeled. Patches include natural augmentation preserving case ids. | Stage 2 classifier (tier labels) |
| `dfuc2022` | DFUC 2022 (Segmentation) | Submit licence agreement to dataset owner (via DFU Grand Challenge / m.yap@mmu.ac.uk) | Research-only. `NOT_STARTED` | 4,000 high-res full-foot images (2,000 annotated with pixel masks / 2,000 test without). 2,304 ulcers in train set. | Stage 1 (only if segmentation is chosen; boxes can be derived from masks). Low priority for v1 |
| `kaggle_dfu` | Kaggle "diabetic foot ulcer (DFU)" — `laithjj/diabetic-foot-ulcer-dfu` | **Direct public download works** (no token needed): `https://www.kaggle.com/api/v1/datasets/download/laithjj/diabetic-foot-ulcer-dfu` | **License = "Unknown"** on Kaggle — verify with author/paper before relying on it. `DOWNLOADING` | 1,055 patches: `normal` (healthy skin) vs `abnormal` (ulcerated). No patient ids. 137.6 MB zip. | Healthy class (Tier 0) / augmentation |
| `kaggle_pu_stages` | Kaggle "pressure-ulcers-stages" — `sinemgokoz/pressure-ulcers-stages` | Direct public download (same API pattern) | **Apache 2.0**. `DOWNLOADING` | ~211 small images in folders `Stage_I` (28), `Stage_II` (53), `Stage_III` (46), `Stage_IV` (32), `Unstageable` (29), `SDTI` (23). 163 MB. | Pressure-ulcer coverage (Tier 2/3 candidates — clinical mapping needed) |
| `kaggle_pu_detection` | Kaggle "pressure-ulcers-detection" — `divyanshmahajan2311/pressure-ulcers-detection` | Kaggle account download | **CC BY-NC-SA 4.0** (non-commercial, share-alike). `NOT_STARTED` | 2,300 images across 7 folders: Invalid, SDTI, Stage I–IV, Unstageable. Minority classes were augmented with rotations/minimal transforms. ~1.58 GB. | Pressure-ulcer coverage. **Caution: augmented copies must stay in the same split; filter `Invalid`. Prefer original unaugmented counts if separating.** |

Candidate extras (only if we need more pressure-ulcer / darker-skin / DFU data — audit before use):
- **PIID** (Pressure Injury Image Dataset) — ~1,091 smartphone-captured pressure injury images, stages I–IV.
- **Medetec** pressure ulcer image set.
- **Kaggle `khalidsiddiqui2003/dfu-dataset-annotated-into-4-classes`** — MIT license, ~70 MB, DFU annotated into 4 Wagner–Meggitt classes (train/valid/test, 224×224, Roboflow-derived so check augmentation/duplication before trusting counts).
- **Kaggle `adrijadas267/footulcer`** — Foot Ulcer dataset (train/val/test), license TBD.
- Any Chhattisgarh real-photo collection (after ethics approval — not today).

### License research notes (2026-12-15)
- `kaggle_dfu` (`laithjj`): Kaggle License field = **Unknown**. Data originates from Alzubaidi et al. (Nasiriyah Hospital, Iraq; 1,055 patches cut from 754 full-foot images). Authors ask users to cite 3 papers: DFU_QUTNet (2020), "Robust application of new deep learning tools" (2021), "Towards a better understanding of transfer learning for medical imaging" (2020). No explicit open license found → treat as research-only / non-commercial, do not redistribute; ask authors if a clear license is needed for publication.

## 2. Important facts found while auditing

- DFUC 2020/2021/2022 are **not open downloads** — they require a request/agreement
  (DFUC 2020 is by email to m.yap@mmu.ac.uk). Send the requests **today**, since
  approval takes days. Kaggle sets can be downloaded immediately.
- **Skin-tone skew is severe in DFUC 2020** (~99.3% white in train/test). Our
  evaluation must stratify by skin tone and we must not assume DFUC numbers
  transfer to Chhattisgarh patients.
- **DFUC 2021 patches carry case ids and include natural augmentation** — split by
  case id, never by patch image.
- **DFUC 2020 photos can contain the same ulcer more than once** — keep repeated
  images of the same case together in a split; dedupe by hash + perceptual hash.
- **Pressure-ulcer class = wound depth stage**, NOT infection/urgency. Mapping
  Stage I–IV / SDTI / Unstageable → our Tier 0–3 is a **doctor call**, not a lookup.
- **Kaggle DFU `abnormal`** only says "ulcer present" (no infection/ischaemia info)
  → provisional Tier 1, flag for doctor review.
- **Kaggle `kaggle_pu_detection`** is CC BY-NC-SA 4.0 — fine for research, no
  redistribution. Its "Invalid" folder must be excluded from training.

## 3. Today's checklist

- [ ] Send DFUC 2020 request email (m.yap@mmu.ac.uk); log date in `data/manifests/audit.csv`.
- [ ] Request DFUC 2021 dataset access (Grand Challenge); log date.
- [ ] Submit DFUC 2022 licence agreement request (or defer if segmentation is ruled out in Week 1).
- [x] Download the 3 Kaggle sets into `data/raw/<dataset_id>/` (public API, no token needed).
- [x] Fill `data/manifests/audit.csv` for the 3 Kaggle sets (license, counts, layout, notes).
- [x] Build unified manifest: `py scripts/build_manifest.py` → 2,683 unique rows; validate with `py scripts/validate_manifest.py data/manifests/manifest.csv --check-files` → 0 errors, 0 warnings.
- [ ] Take the provisional mappings in `data/label_map.yaml` to the doctors for sign-off.
- [ ] Resolve 2 exact-duplicate images with conflicting labels (Stage III vs Stage IV) in `kaggle_pu_detection`.
- [x] Verify `kaggle_dfu` license origin: Kaggle license = Unknown; Alzubaidi et al. (Nasiriyah Hospital, Iraq, 754 full-foot photos → 1,055 patches), cite 3 papers, treat research-only. No explicit open license found.
- [x] Prepare DFUC 2020 + DFUC 2021 ingestion adapters and runbook (`DFUC_INGESTION.md`); fixture-tested with `scripts/test_dfuc_adapters.py` → ALL PASSED.
- [x] Release placeholder Stage-1 detector + end-to-end reference script (`scripts/infer_pipeline.py`) + doctor review pack (`contracts/doctor_review/`).

### Downloaded & normalized snapshot (2026-12-15)

| source | files in raw | rows in manifest | tiers |
|---|---|---|---|
| `kaggle_dfu` | 1,055 patches | **713** unique (342 exact dup files skipped) | Tier 0: 240, Tier 1: 473 |
| `kaggle_pu_stages` | 211 usable (+47 Invalid excluded) | **211** | Tier 2: 81, Tier 3: 130 |
| `kaggle_pu_detection` | 1,999 usable (+301 Invalid excluded) | **1,759** unique (240 exact dups skipped; 523 derived copies grouped) | Tier 2: 580, Tier 3: 1,179 |
| **total** | | **2,683** | T0 240 · T1 473 · T2 661 · T3 1,309 |

Notes:
- **All 211 `kaggle_pu_stages` images are exact duplicates of images in `kaggle_pu_detection`** (labels agree) → kept from `kaggle_pu_stages`, skipped from `kaggle_pu_detection` (logged in `data/manifests/dedup_report.csv`).
- 523 derived/augmented copies in `kaggle_pu_detection` are grouped by `patient_group` (source id for `aug_*`, base name for Roboflow `*.rf.*` and `(1)` copies) so they can't leak across splits.
- **2 exact-duplicate images in `kaggle_pu_detection` carry conflicting labels (Stage III vs Stage IV)** — flagged for the doctors.
- `kaggle_dfu` has other folders (`Original Images`, `TestSet`, `Transfer-Learning images`) that are unlabeled/unverified and were deliberately NOT ingested.
- No split assigned yet (`split` blank for all rows) — do that only after the doctor confirms label mappings and after DFUC data arrives, grouped by `patient_group`, strict dedupe.

## 4. Target raw folder layout

Download/extract each dataset **unmodified** into `data/raw/<dataset_id>/`:

```
data/raw/
  dfuc2020/          # full-foot photos, train/val/test + bbox annotations
  dfuc2021/          # DFU patches, train/test/unlabeled + label csv
  dfuc2022/          # full-foot photos + masks (optional)
  kaggle_dfu/        # normal/ + abnormal/
  kaggle_pu_stages/  # Stage_I ... SDTI/
  kaggle_pu_detection/  # 7 class folders
```

Never edit anything inside `raw/`. All cleaning, cropping, renaming, and label
mapping happens into the unified manifest (`data/manifests/manifest.csv`) —
see `data/README.md`.

## 5. Kaggle CLI (after token exists)

```powershell
pip install kaggle
py -m kaggle datasets download -d laithjj/diabetic-foot-ulcer-dfu -p data/raw/kaggle_dfu --unzip
py -m kaggle datasets download -d sinemgokoz/pressure-ulcers-stages -p data/raw/kaggle_pu_stages --unzip
py -m kaggle datasets download -d divyanshmahajan2311/pressure-ulcers-detection -p data/raw/kaggle_pu_detection --unzip
```
