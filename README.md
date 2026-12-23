# Wound App — Offline Wound Triage for Rural Chhattisgarh

**Research / winter-internship project — not a medical device.**
The app gives a simple triage label and a next step. It does not give a diagnosis.
All processing runs **fully offline on the phone**; photos never leave the device.

An offline-first Android app (Flutter + Kotlin) that helps people at home in rural
Chhattisgarh check whether a wound looks like it is healing normally or needs a clinic
visit or hospital care. The interface is available in **English, Hindi, Hinglish and
Chhattisgarhi**, with voice support for low-literacy users.

---

## Patient output (2 labels)

The patient sees only **Recovering** or **Not Recovering**, plus one advice line:

| Patient label | Internal tier | What the patient sees next |
|---|---|---|
| **Recovering** | Tier 0 — healthy / healed | Routine care; check again if anything changes |
| **Recovering** | Tier 1 — healing normally | Keep the wound clean and keep checking it |
| **Recovering** | Tier 2 — warning / slow-healing | Visit a clinic, ASHA worker or nurse soon |
| **Not Recovering** | Tier 3 — urgent | **Go to hospital now** |

- Tier 0/1/2 count as **Recovering** for now (slow-healing boundary will be checked by
  doctors).
- **TWA medical details** (tissue percentages, exudate, infection label, wound type,
  wound-area %, model confidence and rule reasons) are saved in the local history for
  doctors and health workers. They are not shown as patient labels.
- **Symptom safety rules (can only raise the tier, never lower it):**
  - heat or new swelling = Yes → Tier 3
  - pus / bad smell / fever = Yes → Tier 3
  - diabetes or numbness = Yes → at least Tier 2
- A photo check is blocked in normal builds until the question file has written doctor
  approval. For testing, a development build can use
  `--dart-define=ALLOW_DRAFT_CLINICAL=true`; it shows a draft-testing warning.

---

## How the on-device pipeline works

```
Up to 4 wound photos (JPEG)
        │
        ▼
1. Wound-type gate (192×192, 10 classes)
   Normal / diabetic / pressure / venous / burns / cut / surgical / ...
        │
        ▼
2. Binary wound mask (256×256)
   wound area %, bounding box, wound detected if area ≥ 1%
        │
        ▼
3. TWA attributes (224×224, EfficientNet-B0)
   wound type, thickness/stage, tissue colour,
   drainage amount, drainage type, infection
        │
        ▼
4. Tissue segmentation (384×384, DeepLabV3 + MobileNetV3-Large)
   epithelial / slough / granulation / necrotic % inside the wound mask
        │
        ▼
5. Rule engine (Dart) + 3 symptom answers
   TWA findings → internal tier (0–3) → Recovering / Not Recovering + advice
        │
        ▼
Saved locally (SQLCipher database) + shown on result screen
```

- All photos (1–4) are combined: gate/tissue/attribute probabilities are averaged across
  the photos that show a wound.
- A single-photo check uses flip TTA (averaging predictions over flipped copies). Multi-photo
  checks skip TTA to keep analysis faster and the phone cooler.
- The models are bundled inside the APK: `wound_type_gate_v1.onnx`,
  `wound_binseg_v1.onnx`, `twa_attrs_v1.onnx`, `twa_tissue_seg_v1.onnx` (~105 MB total).
- Runtime: ONNX Runtime Android 1.29.0 (CPU), called from Kotlin
  (`WoundOnnxEngine.kt`) over the `woundcare/onnx_model` MethodChannel.
- Inference runs offline on the phone. The app makes no network calls; photos and records stay on the device.

---

## Current models and measured results

Trained on a free Kaggle GPU (22 Dec 2026) and exported to ONNX with parity checks against
PyTorch. These are research results on small public datasets — **not clinical results**.

| Model / task | Test or validation result | Notes |
|---|---|---|
| Tissue segmentation (DeepLabV3 + MobileNetV3-Large, 384×384) | Val mean Dice **0.528** (LUTSeg val **0.525**); DFU test dominant-tissue **100%** (16/16); WoundTiLS test mean Dice **0.423**; DFU + WoundTiLS dominant **78.4%** (29/37); composition MAE **0.153** | Rare classes improved a lot on GPU: necrotic Dice 0.63 (LUTSeg val), epithelial 0.39–0.49 |
| TWA attributes (EfficientNet-B0, 224×224, 6 tasks) | Test mean accuracy **0.604**, mean macro-F1 **0.293** (n=152) | Infection F1 0.514; per-task accuracy: wound type 0.829, infection 0.750, drainage type 0.572, thickness 0.520, drainage amount 0.480, tissue colour 0.474 |
| Wound-type gate (10 classes, 192×192) | Test accuracy **0.913**, macro-F1 **0.918** (n=447) | Image-level split; Kaggle licence unknown (research only) |
| Binary wound segmentation (256×256) | Val Dice **0.806**, IoU **0.675** (n=200) | Free-GPU retrain: Dice 0.796, IoU 0.661 (effectively tied) |
| ONNX parity (PyTorch vs ONNX Runtime) | Max abs diff: tissue 8.1e-6, gate 1.3e-6, binseg 4.3e-6, attrs 1.2e-3 | Float rounding only |

Earlier baselines (tier model on 2,837-row manifest, pseudo-labelling, copy-paste
augmentation) are kept in `TWA_PLAN.md` and `archive/tier_model_v1/` for history.
Negative results are documented too: pseudo-labelling 600 unlabeled DFU images and
copy-paste augmentation did not beat the v2 tissue model.

### APK size work (23 Dec 2026)

Two models were converted to float16 weights (input/output stay float32) to cut the APK:

- **Wound-type gate:** 5.8 MB → **2.9 MB**; same test split accuracy **0.915** / macro-F1 **0.913** (was 0.913 / 0.910).
- **TWA attributes:** 15.4 MB → **7.8 MB**; test accuracy **0.604** / macro-F1 **0.293** (same), speed unchanged.
- **Wound mask and tissue segmentation stay float32.** Float16 kept their scores but made CPU inference 6–7x slower (desktop check: wound mask 22 → 153 ms, tissue 52 → 348 ms per image).
- **INT8 quantization was tested and dropped:** wound-type gate accuracy fell to 4.9% (static) / 9.2% (dynamic), attributes macro-F1 fell to 0.252 (static), tissue mDice fell to 0.442 (static), and inference was slower on CPU. Details are in `scripts/make_fp16_app_models.py` and the test notes in `app_integration/INTEGRATION_NOTES.md`.

---

## App integration and APK

The Flutter app source and model integration live in
`app_integration/WoundCare_TeamB_Handoff/`.

- **Patient labels:** `Recovering` / `Not Recovering` in all 4 languages, with a separate
  advice line.
- **Analysis:** all captured photos (up to 4) go to `RealWoundModelService` →
  Kotlin ONNX pipeline; raw probabilities come back to Dart and `TwaRules` applies the
  draft rule table. Internal findings are saved in `model_result` JSON.
- **History:** existing SQLCipher database is unchanged; old records still open.
- **Photo sources:** camera (up to 4 photos) or **Upload from gallery** (1–4 photos,
  or replace one photo). Gallery photos are rotated, shrunk to max 1600 px and saved as
  JPEG before the same quality check. The gallery button also works when the camera
  permission is denied or the camera cannot start.
- **Tests:** `flutter analyze` — no issues; `flutter test` — **98 tests passed**
  (including `test/twa_rules_test.dart` and 2 gallery photo tests).
- **APKs built (23 Dec 2026, version 2.0.2, build 4):** one APK per phone type, under the
  200 MB budget:
  - 64-bit phones (`arm64-v8a`): **144.3 MB** (`dist/WoundCare_TWA_test_2.0.2_arm64.apk`, SHA-256 `287D071EC5FA0198A721D36D602CB6D556EC04D3C9A8B9D5010A895DC7B6AA0A`)
  - 32-bit phones (`armeabi-v7a`): **131.9 MB** (`dist/WoundCare_TWA_test_2.0.2_arm32.apk`, SHA-256 `A00A9D7F5A0CC1A2DC18C0898212C67A65144E170EADD05A5C9CFB9DAF2F0210`)
  - Earlier universal APK (v2.0.1): 193.7 MB. x86_64 libs removed; `dist/` is gitignored
    because GitHub blocks files over 100 MB.
- **Build type:** debug-signed test build with `ALLOW_DRAFT_CLINICAL=true`
  (draft question set + draft clinical rules). Normal release builds stay blocked until
  doctors approve the question file.
- **Not yet tested on a physical phone** as of 23 Dec 2026; first install test is pending.

### Build the app yourself

Requirements: Flutter 3.50.3 / Dart 3.14.3, Android SDK platform 36, NDK 28.2.13676358,
JDK 21.

```powershell
cd app_integration\WoundCare_TeamB_Handoff
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi --target-platform android-arm,android-arm64 `
  --dart-define=ALLOW_DRAFT_CLINICAL=true
```

Outputs: `build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` and
`app-armeabi-v7a-release.apk`.
Omit `--dart-define=ALLOW_DRAFT_CLINICAL=true` for the approval-gated release build.

---

## Python reference pipeline

The same model sequence is available as a Python reference for checking outputs off-device:

```powershell
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe scripts\predict_twa_pipeline.py --image <photo.jpg> --progress first_visit
```

The script prints medical findings and a draft 2-label patient result. Tensor shapes,
normalisation, class orders and threshold notes are in `docs/MODEL_CONTRACT.md`
(inside the app folder) and `contracts/TWA_HANDOFF.md`.

---

## Datasets

Raw images and model weights are not committed to git (`data/raw/`, `runs/`, `*.onnx`,
`*.pt` are ignored except the four app models bundled in `app_integration/.../assets/models/`).
Dataset links, counts and licence notes are in `DATASETS.md` and `TWA_DATASETS_AUDIT.md`.

| Dataset | What it gave us | Licence / note |
|---|---|---|
| WoundAI Refined — LUTSeg | 141 ulcer images with tissue masks (111 train / 30 val) | CC BY 4.0; leprosy chronic ulcers |
| WoundAI Refined — WoundTissue | 13 image/mask pairs | CC BY-NC-SA 4.0; supplementary only |
| DFUTissueSegNet | 110 masks + 600 unlabeled foot-ulcer images | research use |
| WoundcareVQA | 477 instances / 748 images with 6 TWA attributes | research use |
| WoundTiLS-MG (sample) | 101 image/mask pairs across domains | CC BY-NC 4.0 |
| Lower Limb & Feet | 2,508 unique wound photos + masks, 2,757 healthy photos (after cleaning) | research use |
| SurgWound | 686 surgical wound images (auxiliary check) | research use |
| Kaggle wound classification | 2,940 images across 10 wound types | Kaggle licence unknown; research only |
| Kaggle DFU 4-class / footulcer | 10,064 files; 1,210 images + 1,010 masks | research use |
| Earlier tier sets (Kaggle DFU, pressure stages/detection) | 2,837-row unified manifest | research/non-commercial; provisional labels |

Real patient photos will be collected only with consent, ethics approval and
de-identification.

---

## Repository layout

```
.
├── README.md                    # this file
├── PROJECT.md                   # product scope, users, safety principles
├── TWA_PLAN.md                  # every TWA experiment, result and negative result
├── TWA_DATASETS_AUDIT.md        # dataset audit and cleaning notes
├── CHECKPOINTS.md               # revert marks and archive tags
├── FREE_GPU_SETUP.md            # Kaggle / Colab training setup
├── DATASETS.md, PHASE0.md, DFUC_INGESTION.md, PROGRESS_REPORT.md, WORK_SPLIT.md
├── app_integration/
│   ├── INTEGRATION_NOTES.md     # what changed in the app and how to build
│   └── WoundCare_TeamB_Handoff/ # Flutter + Kotlin app with bundled ONNX models
│       ├── assets/models/       # 4 ONNX models + sidecar JSON contracts
│       ├── android/.../WoundOnnxEngine.kt
│       ├── lib/services/model/  # RealWoundModelService, TwaRules, interface
│       ├── docs/MODEL_CONTRACT.md
│       └── test/                # 98 Flutter tests
├── contracts/
│   ├── TWA_HANDOFF.md           # model/tensor contract and reproduce commands
│   ├── TWA_TO_4_LABELS_DRAFT.md # draft rule table (now 2 patient labels)
│   └── models/                  # sidecar JSONs; ONNX weights gitignored here
├── free_gpu/                    # Kaggle notebook + data bundle script
├── scripts/
│   ├── predict_twa_pipeline.py  # reference ONNX pipeline
│   ├── train_tissue_seg.py, train_twa_attributes.py, train_wound_type.py
│   ├── train_wound_seg_binary.py, export_twa_onnx.py, export_gate_models_onnx.py
│   ├── make_fp16_app_models.py  # float16 conversion for gate + attrs (smaller APK)
│   └── ...                      # older classifier / manifest / evaluation scripts
├── data/                        # taxonomy, label map, manifests (raw data gitignored)
├── archive/tier_model_v1/       # old T0–T3 tier model (kept, not used)
└── dist/                        # local APK copy (gitignored)
```

---

## Team

| Role | Member(s) |
|---|---|
| Data, model training and app model integration | Deepankar Gupta — NIT Raipur |
| Model optimisation (INT8, on-device RAM / latency) | Ritest Manhwar — NIT Raipur |
| App and UI (screens, camera flow, voice, history) | Aradhy Dwivedi, Sakshi Patel |
| Clinical supervision | Dr. Gajanan — JSS Hospital, Bilaspur |
| Academic supervision | Sourabh Gupta, Associate Professor, Dept. of Biomedical Engineering, NIT Raipur |

---

## Limitations and next steps

- **Draft rules and wording:** clinical thresholds, question text and the Tier 2 boundary
  still need sign-off from project doctors.
- **Small public test sets:** results come from small public datasets with provisional or
  weak labels; true accuracy on rural patients is not measured yet.
- **Skin tone and lighting gaps:** public ulcer datasets skew lighter skin tones; planned
  evaluation will stratify by skin tone and lighting.
- **On-device speed and memory:** not yet measured on a low-end Android 9 phone. The
  engine loads one model at a time to keep peak memory low, and multi-photo checks skip TTA.
- **Non-ulcer wound types:** burns, cuts, lacerations, abrasions, bruises and surgical
  wounds are routed to at least clinic advice until validated on more data.
- **Physical phone test:** install the built APK, run one check, and record latency, RAM
  and any error logs.
- **Real doctor test photos:** needed for final stress testing and threshold tuning.
- **Next model work:** compare the new Kaggle checkpoints with ensembles on the same
  held-out sets, then export the best combination.

---

## Docs to read next

- `contracts/TWA_HANDOFF.md` — model contracts, file list and reproduce commands
- `contracts/TWA_TO_4_LABELS_DRAFT.md` — guideline-based rule table and pending doctor questions
- `TWA_PLAN.md` — full experiment log (tissue, attributes, gate, ensembles, negative results)
- `TWA_DATASETS_AUDIT.md` — dataset audit and cleaning results
- `app_integration/INTEGRATION_NOTES.md` — exact app code changes and build notes
- `app_integration/WoundCare_TeamB_Handoff/docs/MODEL_CONTRACT.md` — filled model contract
- `PROGRESS_REPORT.md` — plain-English summary for faculty

---

*Winter internship project (2026) — NIT Raipur with JSS Hospital, Bilaspur.
Research and decision-support only; not for diagnosis or clinical use.*
