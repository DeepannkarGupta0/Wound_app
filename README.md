# Wound App — Offline Wound Triage for Rural Chhattisgarh

> **Research / winter-internship project — not a medical device.**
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
    A["Camera photo"] --> B["Stage 1 · Detector<br/>YOLO11n / YOLOv8n<br/>box + confidence"]
    B -->|"conf ≥ 0.35"| C["15% padded square crop<br/>224×224"]
    B -->|"conf < 0.35"| F["Retake / guided center crop<br/>(no-wound branch TBD)"]
    C --> D["Frozen preprocessing v1<br/>Shades-of-Gray + CLAHE<br/>224×224 RGB"]
    D --> E["Stage 2 · Classifier<br/>MobileNetV3 / EfficientNet-B0<br/>INT8 on-device"]
    E --> G["3 offline symptom questions<br/>heat/swelling · pus/odor/fever · diabetes/numbness"]
    G --> H["Rule engine<br/>urgent symptom ⇒ Tier 3"]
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
**Device targets:** models < 20 MB total · peak RAM < 120 MB · < 150 ms/photo · 100% offline.

---

## Project status (16 Dec 2026)

| Area | State |
|---|---|
| Immediately available datasets | ✅ 3 Kaggle datasets downloaded, audited, deduplicated, normalized |
| Unified dataset system | ✅ 2,683 unique images in one manifest · patient-grouped splits (1,878 train / 403 val / 402 test) · 0 validation errors |
| Future-proof taxonomy | ✅ 2 axes: `wound_type` hierarchy (extends to burns, cuts, …) × `tier` 0–3 + `clinical_flags` |
| Preprocessing contract | ✅ Frozen `preprocess-v1-5e58b4d768b7` + 12 golden test vectors |
| Baseline classifier | ✅ MobileNetV3-Small trained on RTX 4060 · exported to ONNX (6.1 MB) · parity verified |
| Training speed | ✅ Preprocessed cache + persistent workers: ~65 s → ~4.2 s/epoch |
| Evaluation & guardrail | ✅ Per-class recall, Tier-3 recall + 95% Wilson CI, slices, fp32↔INT8 comparison |
| Handoff for optimization teammate | ✅ Interface contract, 100-image INT8 calibration set, golden ONNX outputs |
| Doctor sign-off pack | ✅ 22 sample cards + 7 questions — awaiting Dr. Gajanan's review |
| DFUC 2020 / 2021 / 2022 | ⏳ Request emails being sent · ingestion adapters + runbook ready |
| Stage-1 detector | 🟡 Placeholder YOLO11n ONNX for integration/benchmarks; real training waits for DFUC 2020 boxes |

> ### ⚠️ About the current baseline numbers
> The first baseline was trained only on the 3 Kaggle sets. Labels are **provisional** and the
> data is **source-confounded** (Tier 0/1 = DFU patches; Tier 2/3 = pressure-ulcer photos), so the
> model can learn source shortcuts. Its test metrics — accuracy **0.935**, macro recall **0.942**,
> Tier-3 recall **0.939** (95% CI 0.896–0.965) — are a **pipeline smoke test, not a clinical
> result**. It validates the full train → export → evaluate → quantize path and gives the
> optimization teammate real files to benchmark. Real performance awaits DFUC 2021 +
> doctor-confirmed labels.

---

## Team

| Role | Member(s) |
|---|---|
| Data & model training *(this repo's owner)* | Deepankar Gupta — NIT Raipur |
| Model optimization (INT8, on-device RAM/latency) | Ritest Manhwar — NIT Raipur |
| App & UI (pages, camera flow, voice, history) | App team |
| Clinical supervision | Dr. Gajanan — JSS Hospital, Bilaspur |
| Academic supervision | Sourabh Gupta, Associate Professor, Dept. of Biomedical Engineering, NIT Raipur |

---

## Repository layout

```
.
├── PROJECT.md                  # Product scope, users, constraints, safety principles
├── PHASE0.md                   # Dataset/license audit plan, label map, eval protocol, contracts
├── WORK_SPLIT.md               # Team split & kickoff talking points
├── DATASETS.md                 # Dataset tracker: links, licenses, counts, gotchas, checklist
├── DFUC_INGESTION.md           # Runbook for when DFUC 2020/2021 access arrives
├── PROGRESS_REPORT.md          # Plain-English progress report for faculty
├── data/
│   ├── taxonomy.yaml           # Wound-type hierarchy + tiers + clinical flag vocabulary
│   ├── label_map.yaml          # Source label → tier mapping (draft, needs doctor sign-off)
│   ├── README.md               # Unified manifest schema + rules
│   └── manifests/              # audit.csv · manifest.csv · dedup_report.csv
├── wound/
│   └── preprocess.py           # Frozen shared preprocessing (train = serve) + version hash
├── contracts/
│   ├── HANDOFF.md              # Interface contract between training / optimization / app
│   ├── models/                 # ONNX sidecars, golden outputs (weights are gitignored)
│   ├── calibration/            # 100-image INT8 calibration set (train split only; images gitignored)
│   ├── preprocess_vectors/v1/  # Golden preprocessing vectors (images gitignored)
│   └── doctor_review/          # Printable review sheet + questions for clinician
└── scripts/
    ├── build_manifest.py       # Normalize all raw datasets → unified manifest (adapters per source)
    ├── split_manifest.py       # Deterministic patient-grouped stratified split (70/15/15)
    ├── validate_manifest.py    # Schema, bbox, leak & duplicate checks; taxonomy-aware
    ├── build_preprocessed_cache.py  # Precompute 224×224 preprocessing for fast training
    ├── train_classifier.py     # Stage-2 baseline (MobileNetV3 / EfficientNet-B0)
    ├── export_onnx.py          # Export checkpoint → ONNX + contract sidecar; verifies parity
    ├── make_onnx_golden.py     # Golden ONNX outputs for integration checks
    ├── evaluate.py             # Shared eval harness + fp32↔INT8 guardrail compare
    ├── make_calibration_set.py # ~100 stratified calibration images (train split only)
    ├── make_preprocess_vectors.py   # Export golden preprocessing vectors
    ├── make_doctor_review_pack.py   # Generate clinician contact sheet + questions
    ├── infer_pipeline.py       # Reference end-to-end pipeline: crop → preprocess → classify → rules
    ├── export_yolo_dataset.py  # Detect rows → Ultralytics YOLO dataset layout
    └── test_dfuc_adapters.py   # Synthetic-fixture tests for DFUC 2020/2021 adapters
```

> Raw datasets, preprocessed cache, model weights, reports and training runs are **gitignored** —
> the repo contains code, contracts and metadata only. No patient or dataset images are committed.

---

## Datasets

### Already downloaded, audited and normalized

| Source | License | Raw files | Unique rows in manifest | Tiers |
|---|---|---|---|---|
| `kaggle_dfu` — `laithjj/diabetic-foot-ulcer-dfu` | Unknown on Kaggle; Alzubaidi et al. — cite 3 papers, research-only | 1,055 patches | **713** (342 exact dups removed) | T0 240 · T1 473 |
| `kaggle_pu_stages` — `sinemgokoz/pressure-ulcers-stages` | Apache 2.0 | 211 usable (+47 Invalid excluded) | **211** | T2 81 · T3 130 |
| `kaggle_pu_detection` — `divyanshmahajan2311/pressure-ulcers-detection` | CC BY-NC-SA 4.0 | 1,999 usable (+301 Invalid excluded) | **1,759** (240 exact dups removed) | T2 580 · T3 1,179 |
| **Total** | | | **2,683** | T0 240 · T1 473 · T2 661 · T3 1,309 |

- **582 exact duplicates** removed and logged in `data/manifests/dedup_report.csv`.
- All 211 `kaggle_pu_stages` images are exact duplicates of images in `kaggle_pu_detection`
  with matching labels → kept once.
- 523 augmented/derived copies in `kaggle_pu_detection` are grouped by `patient_group` so they
  cannot leak across splits.
- **2 exact-duplicate images have conflicting labels (Stage III vs Stage IV)** → flagged to doctors.

### Pending — requests being sent (see `DATASETS.md` & `DFUC_INGESTION.md`)

| Dataset | Access route | Why we need it |
|---|---|---|
| **DFUC 2021** | Request via DFU Grand Challenge / `m.yap@mmu.ac.uk` | Real DFU patches labelled Control / Infection / Ischaemia / Both **with case IDs** → genuine Tier 1/3 DFU classifier |
| **DFUC 2020** | Email formal request to `m.yap@mmu.ac.uk` | Full-foot photos with ulcer bounding boxes → Stage-1 detector + healthy/other-condition negatives |
| DFUC 2022 | Licence agreement to owner (optional) | Pixel masks if segmentation is chosen for Stage 1 |

DFUC ingestion adapters (format-discovering for CSV/TSV/COCO/VOC annotations and one-hot or long
label tables) and a step-by-step runbook are ready. Tested with `scripts/test_dfuc_adapters.py`.

### Unified classification system (built to grow past ulcers)

Defined in [`data/taxonomy.yaml`](data/taxonomy.yaml) as two independent axes:

- **`wound_type`** (hierarchical): `healthy`, `ulcer/{dfu, pressure_ulcer, venous_ulcer, arterial_ulcer, other_ulcer}`, `acute_wound/{burn, cut_laceration, abrasion, surgical_wound, puncture}`, `other`, `unknown`. Manifest stores the leaf id.
- **`tier`** (0–3): urgency — same tiers apply to any future wound type.
- **`clinical_flags`**: controlled extras (`infection`, `ischaemia`, `necrosis`, `slough`, `eschar`, `deep_tissue_injury`, `unstageable`, …).

Adding burns/cuts later = add a taxonomy child + a `label_map.yaml` block + a small adapter. No schema
change. Provisional source→tier mappings live in [`data/label_map.yaml`](data/label_map.yaml)
(**draft — needs clinician sign-off**).

### Manifest rules (`data/README.md`)

- One row per image × task record: `image_id, source, source_split, rel_path, sha256, width, height, task, wound_type, source_label, tier, clinical_flags, patient_group, bbox_*, mask_path, split, skin_tone, lighting, license, notes`
- **Split by patient/case, never by image.** Exact duplicates and augmented copies stay together.
- **Blank `tier`** = no tier label → not used for supervised Stage-2 training/eval.
- Our split (`train` 1,878 / `val` 403 / `test` 402, seed 42) is stored in `manifest.csv`; original
  `source_split` preserved for provenance.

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
```

### Frozen preprocessing (train = serve)

[`wound/preprocess.py`](wound/preprocess.py) — version **`preprocess-v1-5e58b4d768b7`**

1. Shades-of-Gray color constancy (`p=6`) on RGB
2. CLAHE on LAB-L (`clipLimit=2.0`, tile 8×8)
3. Bilinear resize to 224×224 → uint8 RGB

Version hash covers params + module source. Golden vectors (`contracts/preprocess_vectors/v1/`) let
the Android port be verified exactly. Changing any step changes the hash ⇒ retrain/re-export.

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
- ONNX fp32 export: **6.10 MB**, PyTorch ↔ ONNXRuntime max abs diff **3.8e-06**.

### Shared evaluation harness & INT8 guardrail

```powershell
# Evaluate fp32 or INT8 ONNX on the test split → reports/eval_*.json/.md/_predictions.csv
.\.venv\Scripts\python.exe scripts\evaluate.py --model contracts\models\<model>.onnx --split test

# Guardrail: exit code 1 if Tier-3 recall drops more than allowed (default 0.02)
.\.venv\Scripts\python.exe scripts\evaluate.py --compare reports\eval_fp32.json reports\eval_int8.json --max-tier3-drop 0.02
```

Reports per-class recall/precision/support, macro recall, accuracy, **Tier-3 recall + 95% Wilson
CI**, confusion matrix, and slices by `source`, `wound_type`, `skin_tone`, `lighting` (skin tone and
lighting columns are placeholders until annotated). **Tier-3 recall is the non-negotiable metric** —
it may not drop materially after quantization without clinical sign-off.

### Reference end-to-end pipeline

```powershell
.\.venv\Scripts\python.exe scripts\infer_pipeline.py --image <photo> --detector contracts\models\detector_yolo11n_coco_placeholder.onnx
```

Detector (or center-crop fallback) → 15% padded square crop → frozen preprocessing → classifier ONNX
→ 3-question rule stub → JSON result with tier, action and disclaimer. The placeholder YOLO11n is
COCO-pretrained (**not** a wound detector) and exists only so the app and optimization teams can
wire/benchmark the 2-stage flow before DFUC 2020 arrives.

---

## Contracts for teammates

See [`contracts/HANDOFF.md`](contracts/HANDOFF.md) for the full shared interface contract:

- **Preprocessing:** module + `preprocess-v1-5e58b4d768b7` + golden test vectors.
- **Stage-2 ONNX:** tensor names/shapes/dtype, normalization, label order, sidecar JSON.
- **Calibration set:** 100 images stratified by source × tier from the **train split only**
  (already preprocessed 224×224 RGB PNGs + `calibration.csv` + `meta.json`).
- **Golden ONNX outputs:** `contracts/models/*_golden.json` for integration checks.
- **Doctor review pack:** `contracts/doctor_review/review.html` + `review_items.csv` + 7 questions.
- **Stage-1 plan:** YOLO11n/YOLOv8n, 416×416, padded 15% square crop, fallback `conf < 0.35`,
  conflict threshold/NMS ownership to be frozen with the optimization teammate.

---

## Safety, ethics & data handling

- Output is **decision-support triage only**, never a diagnosis; non-diagnostic language; clear
  "this is not a medical diagnosis" notice at onboarding and on every result.
- **Conservative triage:** when unsure, err toward "see a doctor". Missing a dangerous wound is far
  worse than a false alarm.
- **Skin-tone diversity is the biggest data gap** — DFUC 2020 is ~99% white skin and the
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

- [ ] Send DFUC 2020/2021 access requests (with faculty/institutional endorsement) and ingest with `DFUC_INGESTION.md`.
- [ ] Clinician sign-off on `data/label_map.yaml` (pressure stage→tier, ischaemia→Tier 3, `abnormal`→T1, conflicting Stage III/IV duplicates, Tier-2 data source, symptom-rule wording for diabetes/numbness).
- [ ] Retrain Stage-2 on DFUC 2021 + doctor-confirmed labels; export ONNX + new calibration set + golden outputs; re-run INT8 guardrail.
- [ ] Train Stage-1 YOLO11n detector on DFUC 2020 boxes; export ONNX; agree 1-class output + NMS contract; replace placeholder.
- [ ] Clarify `kaggle_dfu` license with authors if needed for publication.
- [ ] App/optimization integration: on-device camera flow, offline voice, SQLite history, INT8 latency/RAM benchmarks on target low-end phone.
- [ ] Ethics approval + consent + real-photo collection (with skin-tone and lighting annotation) when institutional approvals are in place.
- [ ] Extend taxonomy/adapters to future wound types (burns, cuts, surgical) once ulcer v1 is validated.

---

## Key docs

- [`PROJECT.md`](PROJECT.md) — product scope, users, constraints, safety principles
- [`PHASE0.md`](PHASE0.md) — foundations: dataset audit, label map, eval protocol, preprocessing contract, team plan
- [`DATASETS.md`](DATASETS.md) — dataset links, license status, counts, checklists
- [`DFUC_INGESTION.md`](DFUC_INGESTION.md) — runbook for DFUC 2020/2021 arrival
- [`PROGRESS_REPORT.md`](PROGRESS_REPORT.md) — plain-English summary for faculty
- [`contracts/HANDOFF.md`](contracts/HANDOFF.md) — shared tensor/pipeline contract

---

*Research / winter-internship project (2026) — NIT Raipur with JSS Hospital, Bilaspur. Not for
clinical use or diagnosis.*
