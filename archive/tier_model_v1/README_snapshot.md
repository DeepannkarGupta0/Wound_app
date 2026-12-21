# Wound App ΓÇö Offline Wound Triage for Rural Chhattisgarh

> **Research / winter-internship project ΓÇö not a medical device.**
> This app gives a **triage risk tier + next action**, never a diagnosis. When unsure, it errs
> toward "see a doctor". All inference runs **fully offline** on low-end Android phones.

An offline-first Android app that helps people at home in rural Chhattisgarh understand whether a
wound/ulcer is healing normally, needs a clinic visit soon, or needs urgent medical attention.
Focus: **diabetic foot ulcers (DFU)** and **pressure ulcers**, with room to grow to other wound
types later. UI/voice: **Hindi + Chhattisgarhi**, voice-first for low-literacy users.

---

## How it works

```mermaid
flowchart LR
    A["Camera photo"] --> B["Stage 1 ┬╖ Detector<br/>YOLO11n / YOLOv8n<br/>box + confidence"]
    B -->|"conf ΓëÑ 0.35"| C["15% padded square crop<br/>224├ù224"]
    B -->|"conf < 0.35"| F["Retake / guided center crop<br/>(no-wound branch TBD)"]
    C --> D["Frozen preprocessing v1<br/>Shades-of-Gray + CLAHE<br/>224├ù224 RGB"]
    D --> E["Stage 2 ┬╖ Classifier<br/>MobileNetV3 / EfficientNet-B0<br/>INT8 on-device"]
    E --> G["3 offline symptom questions<br/>heat/swelling ┬╖ pus/odor/fever ┬╖ diabetes/numbness"]
    G --> H["Rule engine<br/>urgent symptom ΓçÆ Tier 3"]
    H --> I["Tier + plain-language action<br/>Offline voice (Hindi / Chhattisgarhi)<br/>SQLite history & healing trend"]
```

### Triage tiers (output is a risk tier, never a diagnosis)

| Tier | Meaning | Action shown to user |
|---|---|---|
| 0 | Healthy / healed skin | Routine care; re-check if it changes |
| 1 | Healing / uncomplicated | Keep clean, monitor, follow up if not improving |
| 2 | Warning / slow-healing | Visit a clinic / ASHA / nurse soon |
| 3 | Urgent | Go to hospital now |

**Hard safety rule:** any urgent symptom answer forces Tier 3 regardless of the image.
**Device targets:** models < 20 MB total ┬╖ peak RAM < 120 MB ┬╖ < 150 ms/photo ┬╖ 100% offline.

---

## Project status (17 Dec 2026)

| Area | State |
|---|---|
| Immediately available datasets | Γ£à 4 sources: 3 Kaggle tier/classification sets + **WoundAI_Refined** (LUTSeg tissue masks + derived wound boxes; WoundTissue supplemental) |
| Unified dataset system | Γ£à 2,837 rows in one manifest ┬╖ splits: 1,989 train / 433 val / 402 test + 13 supplemental unassigned ┬╖ 0 validation errors |
| Future-proof taxonomy | Γ£à 2 axes: `wound_type` hierarchy (now includes `leprosy_ulcer`; extends to burns, cuts, ΓÇª) ├ù `tier` 0ΓÇô3 + `clinical_flags` (incl. tissue classes) |
| Medical tissue classification | ≡ƒåò Harmonized 9-class tissue mask schema (`epithelial`, `slough`, `granulation`, `necrotic`, `other`, `maceration`, `tendon`, `bone`) ΓÇö 141 LUTSeg masks (111 train / 30 val) + 13 WoundTissue supplemental; **no tier/infection/exudate labels** yet |
| Preprocessing contract | Γ£à Frozen `preprocess-v1-5e58b4d768b7` + 12 golden test vectors |
| Baseline classifier | Γ£à MobileNetV3-Small trained on RTX 4060 ┬╖ exported to ONNX (6.1 MB) ┬╖ parity verified |
| Training speed | Γ£à Preprocessed cache + persistent workers: ~65 s ΓåÆ ~4.2 s/epoch |
| Evaluation & guardrail | Γ£à Per-class recall, Tier-3 recall + 95% Wilson CI, slices, fp32ΓåöINT8 comparison |
| Handoff for optimization teammate | Γ£à Interface contract, 100-image INT8 calibration set, golden ONNX outputs |
| Doctor sign-off pack | Γ£à 22 sample cards + 7 questions ΓÇö awaiting Dr. Gajanan's review |
| DFUC 2020 / 2021 / 2022 | ΓÅ│ Request emails being sent ┬╖ ingestion adapters + runbook ready |
| Stage-1 detector | ≡ƒƒí Placeholder YOLO11n ONNX for integration/benchmarks ┬╖ **real wound boxes now available from WoundAI LUTSeg** (mask-derived, 111 train / 30 val, leprosy chronic ulcers) exported to `data/yolo/woundai_v1/` ┬╖ DFU boxes still wait for DFUC 2020 |

> ### ΓÜá∩╕Å About the current baseline numbers
> The first baseline was trained only on the 3 Kaggle classification sets. Labels are **provisional** and the
> data is **source-confounded** (Tier 0/1 = DFU patches; Tier 2/3 = pressure-ulcer photos), so the
> model can learn source shortcuts. Its test metrics ΓÇö accuracy **0.935**, macro recall **0.942**,
> Tier-3 recall **0.939** (95% CI 0.896ΓÇô0.965) ΓÇö are a **pipeline smoke test, not a clinical
> result**. It validates the full train ΓåÆ export ΓåÆ evaluate ΓåÆ quantize path and gives the
> optimization teammate real files to benchmark. Real performance awaits DFUC 2021 +
> doctor-confirmed labels.

---

## Team

| Role | Member(s) |
|---|---|
| Data & model training *(this repo's owner)* | Deepankar Gupta ΓÇö NIT Raipur |
| Model optimization (INT8, on-device RAM/latency) | Ritest Manhwar ΓÇö NIT Raipur |
| App & UI (pages, camera flow, voice, history) | App team |
| Clinical supervision | Dr. Gajanan ΓÇö JSS Hospital, Bilaspur |
| Academic supervision | Sourabh Gupta, Associate Professor, Dept. of Biomedical Engineering, NIT Raipur |

---

## Repository layout

```
.
Γö£ΓöÇΓöÇ PROJECT.md                  # Product scope, users, constraints, safety principles
Γö£ΓöÇΓöÇ PHASE0.md                   # Dataset/license audit plan, label map, eval protocol, contracts
Γö£ΓöÇΓöÇ WORK_SPLIT.md               # Team split & kickoff talking points
Γö£ΓöÇΓöÇ DATASETS.md                 # Dataset tracker: links, licenses, counts, gotchas, checklist
Γö£ΓöÇΓöÇ DFUC_INGESTION.md           # Runbook for when DFUC 2020/2021 access arrives
Γö£ΓöÇΓöÇ PROGRESS_REPORT.md          # Plain-English progress report for faculty
Γö£ΓöÇΓöÇ data/
Γöé   Γö£ΓöÇΓöÇ taxonomy.yaml           # Wound-type hierarchy + tiers + clinical flag vocabulary
Γöé   Γö£ΓöÇΓöÇ label_map.yaml          # Source label ΓåÆ tier mapping (draft, needs doctor sign-off)
Γöé   Γö£ΓöÇΓöÇ README.md               # Unified manifest schema + rules
Γöé   ΓööΓöÇΓöÇ manifests/              # audit.csv ┬╖ manifest.csv ┬╖ dedup_report.csv
Γö£ΓöÇΓöÇ wound/
Γöé   ΓööΓöÇΓöÇ preprocess.py           # Frozen shared preprocessing (train = serve) + version hash
Γö£ΓöÇΓöÇ contracts/
Γöé   Γö£ΓöÇΓöÇ HANDOFF.md              # Interface contract between training / optimization / app
Γöé   Γö£ΓöÇΓöÇ models/                 # ONNX sidecars, golden outputs (weights are gitignored)
Γöé   Γö£ΓöÇΓöÇ calibration/            # 100-image INT8 calibration set (train split only; images gitignored)
Γöé   Γö£ΓöÇΓöÇ preprocess_vectors/v1/  # Golden preprocessing vectors (images gitignored)
Γöé   ΓööΓöÇΓöÇ doctor_review/          # Printable review sheet + questions for clinician
ΓööΓöÇΓöÇ scripts/
    Γö£ΓöÇΓöÇ build_manifest.py       # Normalize all raw datasets ΓåÆ unified manifest (adapters per source)
    Γö£ΓöÇΓöÇ split_manifest.py       # Deterministic patient-grouped stratified split (70/15/15)
    Γö£ΓöÇΓöÇ validate_manifest.py    # Schema, bbox, leak & duplicate checks; taxonomy-aware
    Γö£ΓöÇΓöÇ build_preprocessed_cache.py  # Precompute 224├ù224 preprocessing for fast training
    Γö£ΓöÇΓöÇ train_classifier.py     # Stage-2 baseline (MobileNetV3 / EfficientNet-B0)
    Γö£ΓöÇΓöÇ export_onnx.py          # Export checkpoint ΓåÆ ONNX + contract sidecar; verifies parity
    Γö£ΓöÇΓöÇ make_onnx_golden.py     # Golden ONNX outputs for integration checks
    Γö£ΓöÇΓöÇ evaluate.py             # Shared eval harness + fp32ΓåöINT8 guardrail compare
    Γö£ΓöÇΓöÇ make_calibration_set.py # ~100 stratified calibration images (train split only)
    Γö£ΓöÇΓöÇ make_preprocess_vectors.py   # Export golden preprocessing vectors
    Γö£ΓöÇΓöÇ make_doctor_review_pack.py   # Generate clinician contact sheet + questions
    Γö£ΓöÇΓöÇ infer_pipeline.py       # Reference end-to-end pipeline: crop ΓåÆ preprocess ΓåÆ classify ΓåÆ rules
    Γö£ΓöÇΓöÇ export_yolo_dataset.py  # Detect rows ΓåÆ Ultralytics YOLO dataset layout
    ΓööΓöÇΓöÇ test_dfuc_adapters.py   # Synthetic-fixture tests for DFUC 2020/2021 adapters
```

> Raw datasets, preprocessed cache, model weights, reports and training runs are **gitignored** ΓÇö
> the repo contains code, contracts and metadata only. No patient or dataset images are committed.

---

## Datasets

### Already downloaded, audited and normalized

| Source | License | Raw files | Unique rows in manifest | Tiers |
|---|---|---|---|---|
| `kaggle_dfu` ΓÇö `laithjj/diabetic-foot-ulcer-dfu` | Unknown on Kaggle; Alzubaidi et al. ΓÇö cite 3 papers, research-only | 1,055 patches | **713** (342 exact dups removed) | T0 240 ┬╖ T1 473 |
| `kaggle_pu_stages` ΓÇö `sinemgokoz/pressure-ulcers-stages` | Apache 2.0 | 211 usable (+47 Invalid excluded) | **211** | T2 81 ┬╖ T3 130 |
| `kaggle_pu_detection` ΓÇö `divyanshmahajan2311/pressure-ulcers-detection` | CC BY-NC-SA 4.0 | 1,999 usable (+301 Invalid excluded) | **1,759** (240 exact dups removed) | T2 580 ┬╖ T3 1,179 |
| `woundai_refined` ΓÇö `WoundAI_Refined_Dataset.zip` (LUTSeg + WoundTissue) | LUTSeg CC BY 4.0 ┬╖ WoundTissue CC BY-NC-SA 4.0 | 141 JPG + 167 mask PNG + YOLO labels | **154** (141 LUTSeg + 13 WoundTissue) | no tier labels ΓÇö tissue masks + derived boxes |
| **Total** | | | **2,837** | T0 240 ┬╖ T1 473 ┬╖ T2 661 ┬╖ T3 1,309 + 154 unlabelled-tier |

- **582 exact duplicates** removed and logged in `data/manifests/dedup_report.csv`.
- All 211 `kaggle_pu_stages` images are exact duplicates of images in `kaggle_pu_detection`
  with matching labels ΓåÆ kept once.
- 523 augmented/derived copies in `kaggle_pu_detection` are grouped by `patient_group` so they
  cannot leak across splits.
- **2 exact-duplicate images have conflicting labels (Stage III vs Stage IV)** ΓåÆ flagged to doctors.

### New ΓÇö `WoundAI_Refined_Dataset.zip` (added 17 Dec 2026)

Supplied archive extracted to `data/raw/woundai_refined/WoundAI_Refined_Dataset/`:
- **LUTSeg** ΓÇö 141 longitudinal ulcer images from 39 pseudonymised patients (official patient-level split
  **111 train / 30 val**, no test), each with a single-channel indexed **tissue mask**
  (`0 background, 1 epithelial, 2 slough, 3 granulation, 4 necrotic, 5 other`) and a one-class
  **`wound` YOLO box derived from the binary wound mask** (tight enclosing rectangle). **Leprosy-related
  chronic ulcers** ΓÇö not DFU/pressure. **CC BY 4.0** (attribution; cite LUTSeg + CO2Wounds).
- **WoundTissue** ΓÇö only **13** image/mask pairs in this archive (source README describes 147); harmonized
  classes add `6 maceration, 7 tendon, 8 bone`. No reliable patient split ΓåÆ kept in
  **`supplemental_unassigned`** (13 rows, `split` blank), NOT in default train/val/test.
  **CC BY-NC-SA 4.0** non-commercial only.
- **Mask rules:** uint8 IDs preserved; ignore `255`; nearest-neighbour resize only; never train on RGB
  visualisations; a class absent from a source means "not annotated", not negative; source-aware training/eval.
- **No triage tier, infection, exudate, healing or wound-edge labels** exist here ΓÇö do not fabricate them.
  `clinical_flags` in the manifest are derived strictly from tissue IDs actually present in each mask
  (e.g. `epithelial_tissue;slough`). Archive also includes a **blank clinical longitudinal follow-up
  template** (`metadata/clinical_longitudinal_followup_template.csv`: wound dimensions, tissue %,
  exudate level/type, pain, erythema, oedema, warmth, malodour, fever, spreading redness, clinical change, consent ref).
- Manifest entries: 141 ├ù `task=detect+segment`, `wound_type=leprosy_ulcer`, `tier` blank, LUTSeg original
  split preserved; 13 ├ù `task=segment`, `wound_type=unknown`, unassigned. YOLO export ready at
  `data/yolo/woundai_v1/` (111 train / 30 val boxes, `names: [ulcer]`).

### Pending ΓÇö requests being sent (see `DATASETS.md` & `DFUC_INGESTION.md`)

| Dataset | Access route | Why we need it |
|---|---|---|
| **DFUC 2021** | Request via DFU Grand Challenge / `m.yap@mmu.ac.uk` | Real DFU patches labelled Control / Infection / Ischaemia / Both **with case IDs** ΓåÆ genuine Tier 1/3 DFU classifier |
| **DFUC 2020** | Email formal request to `m.yap@mmu.ac.uk` | Full-foot photos with ulcer bounding boxes ΓåÆ Stage-1 detector + healthy/other-condition negatives |
| DFUC 2022 | Licence agreement to owner (optional) | Pixel masks if segmentation is chosen for Stage 1 |

DFUC ingestion adapters (format-discovering for CSV/TSV/COCO/VOC annotations and one-hot or long
label tables) and a step-by-step runbook are ready. Tested with `scripts/test_dfuc_adapters.py`.

### Unified classification system (built to grow past ulcers)

Defined in [`data/taxonomy.yaml`](data/taxonomy.yaml) as two independent axes:

- **`wound_type`** (hierarchical): `healthy`, `ulcer/{dfu, pressure_ulcer, venous_ulcer, arterial_ulcer, other_ulcer, leprosy_ulcer}`, `acute_wound/{burn, cut_laceration, abrasion, surgical_wound, puncture}`, `other`, `unknown`. Manifest stores the leaf id.
- **`tier`** (0ΓÇô3): urgency ΓÇö same tiers apply to any future wound type (blank where source provides none, e.g. WoundAI).
- **`clinical_flags`**: controlled extras (`infection`, `ischaemia`, `necrosis`, `slough`, `eschar`, `deep_tissue_injury`, `unstageable`, `epithelial_tissue`, `granulation_tissue`, `necrotic_tissue`, `other_tissue`, `maceration`, `tendon`, `bone`, ΓÇª).
- **Tissue mask schema** (`taxonomy.yaml` ΓåÆ `tissue_classes`): 9 foreground classes + ignore 255, per-source coverage noted; `task` roles now include `segment` and `detect+segment`.

Adding burns/cuts later = add a taxonomy child + a `label_map.yaml` block + a small adapter. No schema
change. Provisional sourceΓåÆtier mappings live in [`data/label_map.yaml`](data/label_map.yaml)
(**draft ΓÇö needs clinician sign-off**).

### Manifest rules (`data/README.md`)

- One row per image ├ù task record: `image_id, source, source_split, rel_path, sha256, width, height, task, wound_type, source_label, tier, clinical_flags, patient_group, bbox_*, mask_path, split, skin_tone, lighting, license, notes`
- **Split by patient/case, never by image.** Exact duplicates and augmented copies stay together. Sources with official splits (`woundai_refined`) preserve them; `supplemental_unassigned` rows are never auto-assigned.
- **Blank `tier`** = no tier label ΓåÆ not used for supervised Stage-2 training/eval.
- Our split (`train` 1,989 / `val` 433 / `test` 402, plus 13 unassigned supplemental; seed 42) is stored in `manifest.csv`; original `source_split` preserved for provenance. Existing Kaggle splits unchanged by the 17 Dec addition.

---

## Training, export & evaluation

### Quick start

```powershell
# 1. Environment (Python 3.11+; tested on Python 3.14 + RTX 4060, CUDA 12.8)
py -m venv .venv
.\.venv\Scripts\python.exe -m pip install torch torchvision --index-url https://download.pytorch.org/whl/cu128
.\.venv\Scripts\python.exe -m pip install -r requirements.txt

# 2. Put raw datasets under data/raw/<source>/ (see DATASETS.md), then rebuild everything
.\.venv\Scripts\python.exe scripts\build_manifest.py
.\.venv\Scripts\python.exe scripts\split_manifest.py
.\.venv\Scripts\python.exe scripts\validate_manifest.py data\manifests\manifest.csv --check-files
.\.venv\Scripts\python.exe scripts\build_preprocessed_cache.py
# optional: export available wound boxes (WoundAI LUTSeg) as a YOLO dataset
.\.venv\Scripts\python.exe scripts\export_yolo_dataset.py --out data\yolo\woundai_v1
```

### Frozen preprocessing (train = serve)

[`wound/preprocess.py`](wound/preprocess.py) ΓÇö version **`preprocess-v1-5e58b4d768b7`**

1. Shades-of-Gray color constancy (`p=6`) on RGB
2. CLAHE on LAB-L (`clipLimit=2.0`, tile 8├ù8)
3. Bilinear resize to 224├ù224 ΓåÆ uint8 RGB

Version hash covers params + module source. Golden vectors (`contracts/preprocess_vectors/v1/`) let
the Android port be verified exactly. Changing any step changes the hash ΓçÆ retrain/re-export.

### Stage-2 classifier baseline

```powershell
.\.venv\Scripts\python.exe scripts\train_classifier.py --arch mobilenet_v3_small --epochs 12 --batch 32 --tag kaggle_baseline
.\.venv\Scripts\python.exe scripts\export_onnx.py runs\classifier_kaggle_baseline_*\best.pt --out contracts\models\classifier_smoketest.onnx
.\.venv\Scripts\python.exe scripts\make_onnx_golden.py contracts\models\classifier_smoketest.onnx
.\.venv\Scripts\python.exe scripts\evaluate.py --model contracts\models\classifier_smoketest.onnx --split test
```

- Input contract (`contracts/HANDOFF.md`): `input` float32 NCHW `[N,3,224,224]`, RGB, `/255` then
  ImageNet mean/std; output `logits` `[N,4]`; label order `T0 healthy, T1 healing, T2 warning, T3 urgent`.
- Cached training runs at **~4.2 s/epoch** on RTX 4060 (first epoch ~65 s for worker startup).
- ONNX fp32 export: **6.10 MB**, PyTorch Γåö ONNXRuntime max abs diff **3.8e-06**.

### Shared evaluation harness & INT8 guardrail

```powershell
# Evaluate fp32 or INT8 ONNX on the test split ΓåÆ reports/eval_*.json/.md/_predictions.csv
.\.venv\Scripts\python.exe scripts\evaluate.py --model contracts\models\<model>.onnx --split test

# Guardrail: exit code 1 if Tier-3 recall drops more than allowed (default 0.02)
.\.venv\Scripts\python.exe scripts\evaluate.py --compare reports\eval_fp32.json reports\eval_int8.json --max-tier3-drop 0.02
```

Reports per-class recall/precision/support, macro recall, accuracy, **Tier-3 recall + 95% Wilson
CI**, confusion matrix, and slices by `source`, `wound_type`, `skin_tone`, `lighting` (skin tone and
lighting columns are placeholders until annotated). **Tier-3 recall is the non-negotiable metric** ΓÇö
it may not drop materially after quantization without clinical sign-off.

### Reference end-to-end pipeline

```powershell
.\.venv\Scripts\python.exe scripts\infer_pipeline.py --image <photo> --detector contracts\models\detector_yolo11n_coco_placeholder.onnx
```

Detector (or center-crop fallback) ΓåÆ 15% padded square crop ΓåÆ frozen preprocessing ΓåÆ classifier ONNX
ΓåÆ 3-question rule stub ΓåÆ JSON result with tier, action and disclaimer. The placeholder YOLO11n is
COCO-pretrained (**not** a wound detector) and exists only so the app and optimization teams can
wire/benchmark the 2-stage flow before DFUC 2020 arrives.

---

## Contracts for teammates

See [`contracts/HANDOFF.md`](contracts/HANDOFF.md) for the full shared interface contract:

- **Preprocessing:** module + `preprocess-v1-5e58b4d768b7` + golden test vectors.
- **Stage-2 ONNX:** tensor names/shapes/dtype, normalization, label order, sidecar JSON.
- **Calibration set:** 100 images stratified by source ├ù tier from the **train split only**
  (already preprocessed 224├ù224 RGB PNGs + `calibration.csv` + `meta.json`).
- **Golden ONNX outputs:** `contracts/models/*_golden.json` for integration checks.
- **Doctor review pack:** `contracts/doctor_review/review.html` + `review_items.csv` + 7 questions.
- **Stage-1 plan:** YOLO11n/YOLOv8n, 416├ù416, padded 15% square crop, fallback `conf < 0.35`,
  conflict threshold/NMS ownership to be frozen with the optimization teammate.
- **Tissue segmentation:** harmonized mask schema in `data/taxonomy.yaml` (`tissue_classes`);
  LUTSeg masks are train/val research data (CC BY 4.0), WoundTissue 13 pairs are
  `supplemental_unassigned` non-commercial (CC BY-NC-SA 4.0) until licence/use is confirmed.

---

## Safety, ethics & data handling

- Output is **decision-support triage only**, never a diagnosis; non-diagnostic language; clear
  "this is not a medical diagnosis" notice at onboarding and on every result.
- **Conservative triage:** when unsure, err toward "see a doctor". Missing a dangerous wound is far
  worse than a false alarm.
- **Skin-tone diversity is the biggest data gap** ΓÇö DFUC 2020 is ~99% white skin and the
  Kaggle pressure-ulcer sets skew lighter; Chhattisgarh users are predominantly darker-skinned.
  Planned: collect real photos with consent + ethics review, stratify evaluation by skin tone.
  The chosen CLAHE/color-constancy preprocessing must be validated across skin tones.
- **Out-of-scope wounds** (burns, cuts, surgical): app should refuse and route to a clinic.
- **Real patient photos** require consent script (Hindi/Chhattisgarhi), de-identification
  (no faces/tattoos/ID bands), encrypted local storage, and institutional ethics review before
  collection.
- **Dataset licenses:** Kaggle sets are research/non-commercial; DFUC datasets are research-only
  under data-use agreements and must not be redistributed. Raw data lives only in gitignored
  `data/raw/`; nothing sensitive is committed to this repository. Verify each dataset's terms before
  publication or any commercial use.

---

## Roadmap / next steps

- [ ] **WoundAI (new 17 Dec):** train a Stage-1 YOLO11n baseline on LUTSeg's 141 mask-derived boxes (research; **leprosy chronic ulcers, not DFU/pressure**) and a tissue-segmentation baseline (9-class schema, source-aware, ignore 255); use predicted tissue percentages as medical attributes, never as diagnosis/infection/healing labels. Get doctor feedback on `clinical_longitudinal_followup_template.csv` fields for future real-photo collection.
- [ ] Send DFUC 2020/2021 access requests (with faculty/institutional endorsement) and ingest with `DFUC_INGESTION.md`.
- [ ] Clinician sign-off on `data/label_map.yaml` (pressure stageΓåÆtier, ischaemiaΓåÆTier 3, `abnormal`ΓåÆT1, conflicting Stage III/IV duplicates, Tier-2 data source, symptom-rule wording for diabetes/numbness).
- [ ] Retrain Stage-2 on DFUC 2021 + doctor-confirmed labels; export ONNX + new calibration set + golden outputs; re-run INT8 guardrail.
- [ ] Train Stage-1 YOLO11n detector on DFUC 2020 boxes; export ONNX; agree 1-class output + NMS contract; replace placeholder.
- [ ] Clarify `kaggle_dfu` license with authors if needed for publication.
- [ ] App/optimization integration: on-device camera flow, offline voice, SQLite history, INT8 latency/RAM benchmarks on target low-end phone.
- [ ] Ethics approval + consent + real-photo collection (with skin-tone and lighting annotation) when institutional approvals are in place.
- [ ] Extend taxonomy/adapters to future wound types (burns, cuts, surgical) once ulcer v1 is validated.

---

## Key docs

- [`PROJECT.md`](PROJECT.md) ΓÇö product scope, users, constraints, safety principles
- [`PHASE0.md`](PHASE0.md) ΓÇö foundations: dataset audit, label map, eval protocol, preprocessing contract, team plan
- [`DATASETS.md`](DATASETS.md) ΓÇö dataset links, license status, counts, checklists
- [`DFUC_INGESTION.md`](DFUC_INGESTION.md) ΓÇö runbook for DFUC 2020/2021 arrival
- [`PROGRESS_REPORT.md`](PROGRESS_REPORT.md) ΓÇö plain-English summary for faculty
- [`contracts/HANDOFF.md`](contracts/HANDOFF.md) ΓÇö shared tensor/pipeline contract

---

*Research / winter-internship project (2026) ΓÇö NIT Raipur with JSS Hospital, Bilaspur. Not for
clinical use or diagnosis.*
