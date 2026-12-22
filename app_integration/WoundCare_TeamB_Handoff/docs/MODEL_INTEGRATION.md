# AI model integration guide

For the **model team** (called *Team A* in the original handoff and *Team B*
in the v2 brief) and for the app developers who connect their work.

> Status today: **no real model is integrated.** The app runs
> `DemoWoundModelService`, which does not look at photos and always returns
> Tier 1. Every result made with it is labelled **DEMO** on screen and stored
> with `model_is_demo = 1`. Nothing in the app may claim a model is
> integrated until the files and contract below have been received and the
> integration tests pass.

## 1. Architecture

```
 Camera screen (up to 4 photos, each quality-checked)
        │  List<CapturedPhoto>, primaryIndex
        ▼
 AssessmentService                    lib/services/assessment_service.dart
   ├─ modelInputIndices()  ── chooses which photos go to the model
   │                         (today: the primary photo only)
   ├─ WoundModelService.analyze(List<jpeg>)   ◄── THE BOUNDARY
   │        │                                  lib/services/model/wound_model_service.dart
   │        ├─ DemoWoundModelService  (now)
   │        └─ YourModelService       (to be written from the contract)
   │                 ├─ Stage 1 detector  → box + confidence
   │                 ├─ crop +15 %, square, resize 224×224 (team's module)
   │                 └─ Stage 2 classifier → label → RiskTier
   ├─ confidence < 0.35 → NeedsRetake (user retakes)
   ├─ SafetyRules.decide()  ── symptoms can only RAISE the tier
   └─ WoundRepository.saveAssessment() ── all photos + which one was analysed
        ▼
 Result screen ("Only the main photo (photo N) was checked by the model")
```

## 2. Files the model team must provide

| File | Notes |
|---|---|
| `detector.onnx` (or `.tflite`) | Stage 1. State the exact runtime/opset. |
| `classifier.onnx` (or `.tflite`) | Stage 2. |
| `MODEL_CONTRACT.md` | Filled-in copy of section 3 below. |
| Preprocessing module v1.x + its hash | The exact code used in training. |
| ~100 calibration images | Only images whose licence allows redistribution. |
| Evaluation report | Per-class recall, Tier 3 recall, skin-tone and lighting breakdown, before **and** after quantisation. |

Place them in `assets/models/` (create the folder and add it to the
`assets:` list in `pubspec.yaml`). Keep total model size under 20 MB.

## 3. Contract to be filled in by the model team (do not guess)

| Item | Value from the model team |
|---|---|
| Runtime + version (ONNX Runtime Mobile / LiteRT) | ? |
| Detector input: width × height, colour order (RGB/BGR), dtype, layout (NCHW/NHWC), value range, mean/std | ? |
| Detector output tensor(s) and how to read box + confidence | ? |
| Crop rule (15 % padding, square) — reference implementation | ? |
| Classifier input: 224×224, colour order, dtype, layout, normalisation | ? |
| Classifier output: label list in index order | ? |
| **Label → RiskTier mapping (doctor-approved)** | ? |
| Confidence handling / abstain rule | ? |
| How many images one analysis accepts (`maxInputImages`) | ? (assumed 1) |
| Model version string + preprocessing hash | ? |

The app developers must not invent any of these values.

## 4. Connecting a real model

1. Choose a Flutter runtime that is proven to load **the delivered files**
   (test on a real Android 9 phone first). If no plugin supports them, use a
   platform channel to native ONNX Runtime/LiteRT.
2. Create `lib/services/model/real_wound_model_service.dart` implementing
   `WoundModelService`:
   - `modelVersion` → the version + preprocessing hash from the contract.
   - `isDemo` → `false`.
   - `maxInputImages` → from the contract (1 unless stated otherwise).
   - `analyze(images)` → Stage 1, release its buffers, Stage 2, map the
     label with the doctor-approved table, return `ModelOutput`.
3. In `lib/main.dart`, at the line marked **MODEL INTEGRATION POINT**,
   replace `const DemoWoundModelService()` with the new class.
   ⚠ From that moment checks are **clinical**: the app refuses every check
   until the question file is `doctor_approved` with an approval record
   (`docs/QUESTION_CONFIG.md`). This is intentional — do not bypass it.
   For development with a real model before approval, keep using DEMO.
4. If the model accepts several images, change only
   `AssessmentService.modelInputIndices` and update the note shown on the
   result screen (`analysedPhotoNote`).

## 5. Integration tests to add

Create `test/model_integration_test.dart` (runs on a device with
`flutter test integration_test/...` if the runtime is native):

- Every calibration image gives the output listed in the team's reference
  file (same label, confidence within the agreed tolerance).
- Output label → tier mapping matches the approved table exactly.
- `isDemo == false`, version string matches the contract.
- Low-confidence images produce `NeedsRetake`.
- An urgent symptom answer still forces Tier 3 for every label
  (`SafetyRules` tests already cover this for all tiers).
- Measure on a low-end phone: model size < 20 MB, peak RAM < 120 MB,
  latency < 150 ms per photo.

## 6. Files that UI-only changes must NOT touch

- `lib/services/model/*` — model boundary
- `lib/services/assessment_service.dart` — pipeline order
- `lib/domain/safety_rules.dart` — clinical rules (doctor approval needed)
- `lib/domain/risk_tier.dart` — tier numbers are stored in the database
- `lib/features/assessment/data/questions/*.json` — clinical content
- `lib/data/app_database.dart` — schema and migrations
