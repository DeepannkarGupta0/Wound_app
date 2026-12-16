# Progress Report — Wound App (Data & Model Training)

Date: 15 December 2026
Prepared by: Deepankar Gupta (NIT Raipur)

## Summary for professor

We are building an offline Android app that helps people in rural Chhattisgarh decide how urgently
a wound needs medical care (Tier 0 healthy → Tier 3 go to hospital now). It never diagnoses — it
only triages. I am handling the **data and model training** side; a teammate is doing **model
optimization** (making models small/fast for phones), and another team is building the **app pages**.

### What has been completed so far

**1. Collected all immediately available public datasets (3 Kaggle datasets, ~1.8 GB)**
- **Kaggle DFU (diabetic foot ulcer patches):** 1,055 files → after removing exact duplicates,
  **713 unique images** (240 healthy skin / 473 ulcer patch).
- **Kaggle pressure-ulcer stages:** **211 usable images** (excluding "Invalid").
- **Kaggle pressure-ulcers detection:** 2,300 files → **1,759 unique usable images** after
  excluding invalid and duplicate files.

Cleaning done on the data:
- Removed **582 exact duplicate files** and kept a full log of every removal.
- Found that **all 211 images from the stages dataset are duplicates of images in the detection
  dataset** — so we kept them only once.
- Found **2 duplicate images labelled as both Stage III and Stage IV** — flagged for the doctor
  to resolve.

**2. Built one unified, future-ready data system**
- Defined a classification scheme with two parts: **wound type** (diabetic foot ulcer, pressure
  ulcer, and later burns, cuts, surgical wounds…) and **urgency tier (0–3)**. Adding new wound
  types later won't require redesigning anything.
- Created a single master index (manifest) of **2,683 unique images**, with source, label, tier,
  and other details preserved.
- Prepared a provisional **label mapping** (source labels → our 4 tiers) — this needs the doctor's
  confirmation.
- Split the data properly into **train 1,878 / validation 403 / test 402**, keeping all images of
  the same patient/case or augmented copy in the same split to avoid data leakage. Validation
  passed with zero errors.

**3. Standardized image preprocessing + handoff to teammates**
- Built a single frozen preprocessing module (color correction + contrast enhancement + resize to
  224×224) with a version ID, so training and the phone app process images identically.
- Exported **12 test images with expected outputs**, so the app team can verify their version
  matches ours.
- Prepared **100 calibration images** for squeezing the model to 8-bit (INT8) on the phone.
- Wrote a one-page **handoff contract** describing inputs, outputs, label order, and file formats
  for the optimization teammate and app team.

**4. Trained a first baseline model on our local GPU (RTX 4060)**
- Trained a small MobileNetV3 classifier on the 1,878 training images.
- Result on the held-out test set: **accuracy 93.5%, urgent-tier (Tier 3) recall 93.9%**
  (95% CI 89.6–96.5%).
- **Important:** this is a **pipeline test / baseline only, not a medical result** — the labels are
  provisional and not yet doctor-confirmed, and Tier 0/1 images come from DFU patches while
  Tier 2/3 come from pressure-ulcer photos, so the model can pick up source differences. It proves
  our full training pipeline works and gives the optimization teammate real files to test
  quantization on phones.
- Exported the model to **ONNX (6.1 MB)** and verified it gives the same outputs as the original.

**5. Made training fast and added evaluation tools**
- Cached preprocessed images; training speed improved from **~65 seconds per epoch to ~4.2
  seconds per epoch** (~15× faster).
- Built a shared **evaluation script** that reports per-class recall, urgent-tier recall with
  confidence interval, confusion matrix, and allows comparing the original vs phone-quantized
  model with an automatic "reject if Tier 3 recall drops too much" check.
- Generated a **doctor review pack** (contact sheet with 22 sample images and 7 questions) for
  Dr. Gajanan to confirm the label mappings.

**6. Checked dataset licenses**
- Pressure-ulcer stages: **Apache 2.0**; Pressure-ulcer detection: **CC BY-NC-SA 4.0**
  (non-commercial research).
- Kaggle DFU: **license shown as "Unknown"** — comes from Alzubaidi et al. (Iraq hospital data),
  authors ask to cite 3 papers; we are treating it as research-only and would need to clarify
  before publication.

### What is still pending
- **DFUC datasets are not obtained yet — requests need to be sent:**
  - **DFUC 2021** (most important): real diabetic foot ulcer patches labelled
    infection/ischaemia with patient case IDs → needed for a genuine DFU severity classifier.
  - **DFUC 2020**: full-foot photos with ulcer bounding boxes → needed to train the wound
    detector (Stage 1).
  - **DFUC 2022**: segmentation masks — optional/low priority.
  - The request email is drafted; we need to send it from the institutional side / with faculty
    guidance.
- **Doctor confirmation** of the provisional tier mappings and the 2 conflicting labels.
- **Clarify the Kaggle DFU license** with the original authors if needed for publication.

### Bottom line
The full data pipeline, unified dataset system, preprocessing contract, GPU training setup,
baseline model, ONNX export, evaluation/guardrail tooling, and doctor review pack are **ready and
working**. The current model is a smoke-test baseline; once the DFUC 2021 data is approved and
doctor sign-off is done, we can retrain the same pipeline on real clinical data for a meaningful
triage model.

---

## Appendix — key files (for reference)

| Item | Location |
|---|---|
| Dataset tracker, licenses, checklist | `DATASETS.md` |
| Dataset/license audit table | `data/manifests/audit.csv` |
| Unified manifest (2,683 rows) | `data/manifests/manifest.csv` |
| Duplicate removal log | `data/manifests/dedup_report.csv` |
| Classification scheme (wound types + tiers) | `data/taxonomy.yaml` |
| Provisional label mapping (needs doctor sign-off) | `data/label_map.yaml` |
| Data schema + rules | `data/README.md` |
| Frozen preprocessing module | `wound/preprocess.py` (`preprocess-v1-5e58b4d768b7`) |
| Preprocessing test vectors | `contracts/preprocess_vectors/v1/` |
| INT8 calibration set (100 images) | `contracts/calibration/preprocess-v1-5e58b4d768b7/` |
| Shared interface contract (train ↔ optimize ↔ app) | `contracts/HANDOFF.md` |
| Baseline model (PyTorch checkpoint) | `runs/classifier_kaggle_baseline_cached_20261215-125145/best.pt` |
| Baseline model (ONNX + contract + golden outputs) | `contracts/models/classifier_mobilenet_v3_small_smoketest.*` |
| Training script | `scripts/train_classifier.py` |
| Evaluation + guardrail comparison script | `scripts/evaluate.py` |
| Doctor review pack | `contracts/doctor_review/` |
| Manifest build / split / validation scripts | `scripts/build_manifest.py`, `scripts/split_manifest.py`, `scripts/validate_manifest.py` |
