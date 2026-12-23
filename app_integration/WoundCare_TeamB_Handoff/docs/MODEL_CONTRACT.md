# Model contract - Team B (Wound App / WoundCare)

Status: **v1.1 (23 Dec 2026)**. Research / decision-support only - not a medical diagnosis.
Rules and question wording remain drafts pending doctor sign-off.

## Runtime

- **Runtime:** ONNX Runtime Android `com.microsoft.onnxruntime:onnxruntime-android:1.29.0`
  (opset 18 exports), CPU execution provider, called from Kotlin
  (`android/app/src/main/kotlin/in/woundcare/woundcare_app/WoundOnnxEngine.kt`)
  over the `woundcare/onnx_model` MethodChannel.
- **Offline:** all 5 model files are bundled in `assets/models/` (total ~112 MB uncompressed: float16 gate and two attribute models, float32 segmenters); no network calls, no uploads.
  no network calls, no uploads.
- **Model version string:** `twa-onnx-v1.1+retrained20261223+2label` (saved with every result).
- **Inputs per analysis:** 1–4 JPEG photos as produced by the camera (EXIF orientation applied
  in Kotlin before resizing). All photos are combined; `maxInputImages = 4`.
- **Combining photos:** wound-type gate probabilities, tissue % and attribute probabilities
  are averaged across photos that show a wound (area ≥ 1%); gate detection confidence is the
  best photo's gate confidence.

## Models and preprocessing

Camera photos and gallery uploads are both accepted (gallery photos are rotated, shrunk to max 1600 px and saved as JPEG in Dart before the quality check; EXIF is applied in Kotlin as well).

All models use raw RGB, resized (bilinear) to a square (no crop, no CLAHE), value range `0..1`
(`uint8 / 255`), ImageNet mean `[0.485, 0.456, 0.406]` / std `[0.229, 0.224, 0.225]`,
layout `NCHW`, dtype `float32`, input tensor name `input`.

| File | Task | Input | Output | Notes |
|---|---|---|---|---|
| `wound_type_gate_v1.onnx` | Wound-type gate, 10 classes (MobileNetV3-Large) | 3x224x224 | `logits` [1,10], softmax | Abrasions, Bruises, Burns, Cut, Diabetic Wounds, Laseration, Normal, Pressure Wounds, Surgical Wounds, Venous Wounds. Original split: acc 0.9329 / macro-F1 0.9335 (447 images). Leakage caveat: 327/447 test images have mirrored/near duplicates in train; on the 120 genuinely unseen images: **75.0% acc / 0.750 macro-F1** (old 192px model 73.3% / 0.695). Group accuracy 0.9732, ulcer-type recall 0.9788 on the original split. Float16 weights (input/output float32). |
| `wound_binseg_v1.onnx` | Binary wound mask | 3×256×256 | `logits` [1,2,256,256], softmax over channels | Wound class = channel 1; mask = prob ≥ 0.5; wound detected if area ≥ 1%. Val Dice 0.806 / IoU 0.675. Kept float32: float16 made CPU inference ~7x slower, INT8 dynamic gave Dice 0.796 and was ~4x slower. |
| `twa_tissue_seg_v1.onnx` | Wound-bed tissue segmentation | 3x384x384 | `logits` [1,5,384,384], softmax over channels | Classes: 0 background, 1 epithelial, 2 slough, 3 granulation, 4 necrotic. Probabilities masked to the wound mask; foreground classes normalised to percentages. Original-file checks: validation mDice **0.5355** (0.5485 with flip-TTA), dominant tissue 44/64 (45/64 with TTA); test DFU + WoundTiLS with TTA mDice 0.4961, dominant 30/37 (DFU 16/16, WoundTiLS 14/21). Float32 weights (float16 was ~6x slower on CPU). |
| `twa_attrs_v1.onnx` | 6 TWA wound-bed attributes (EfficientNet-B0) | 3x224x224 | `logits` [1,33], softmax per slice | Order/slices: wound_type (7), wound_thickness (6), tissue_color (6), drainage_amount (6), drainage_type (5), infection (3). Single-model test 0.6075 acc / 0.2934 macro-F1. Float16 weights (input/output float32). |
| `twa_attrs_v1_b1.onnx` | 6 TWA wound-bed attributes (EfficientNet-B1) | 3x224x224 | `logits` [1,33], softmax per slice | Same order/slices. Softmax probabilities are averaged with `twa_attrs_v1.onnx` in Kotlin before choosing the label. Ensemble on original files: validation 0.6531 acc / 0.2953 macro-F1; test **0.6294** acc / **0.2901** macro-F1 (n=152). Previous single model: test 0.6042 / 0.2930. Float16 weights. |

Sidecar JSON files with the same names in `assets/models/` record shapes, vocabularies and export
parity checks.

## Output → patient label

See `contracts/TWA_TO_4_LABELS_DRAFT.md` and `lib/services/model/twa_rules.dart`.

- **Patient-facing label only:** `Recovering` or `Not Recovering`.
- **Internal tiers:** 0 healthy/healed, 1 healing, 2 warning/slow-healing, 3 urgent.
- **Mapping:** Tier 0/1/2 → **Recovering**; Tier 3 → **Not Recovering** + remark
  "Go to hospital now".
- **Remarks:** Tier 0 routine care; Tier 1 keep clean/monitor; Tier 2 visit clinic / ASHA soon;
  Tier 3 go to hospital now.
- **Image rules (draft, guideline-based):**
  - No wound mask (<1% area) → Tier 0.
  - Tier 3 if purulent exudate, necrotic ≥10%, or stage_IV + infected.
  - Non-ulcer wound type (gate out-of-scope) → at least Tier 2 until validated.
  - Tier 0 (Healed) if epithelial ≥90%, slough <5%, necrotic <1%, no/scant exudate, not infected.
  - Tier 2 if slough ≥30%, any necrotic >0%, moderate/copious exudate, or infected label.
  - Otherwise Tier 1.
- **Symptoms (SafetyRules, can only raise):** heat/swelling = Yes → Tier 3; pus/odour/fever =
  Yes → Tier 3; diabetes/numbness = Yes → minimum Tier 2.
- **Internal findings** (gate label/confidence, wound area, tissue %, attributes, internal bucket,
  reasons) are saved in the assessment `model_result` JSON for doctors; not shown as labels to
  the patient.
- **Retake:** gate detection confidence < 0.35 → `NeedsRetake`.

## Limitations / pending

- Draft question wording and rules await doctor approval; the shipped question file stays
  `draft_pending_doctor_approval`. A development build with
  `--dart-define=ALLOW_DRAFT_CLINICAL=true` allows testing the real model with draft questions
  and shows a draft-testing warning. Default release builds remain blocked until approval.
- Research/decision-support only; not validated on real patient photos yet. Real doctor TWA
  photos are needed for final stress testing and threshold tuning.
- Peak RAM / latency on low-end Android 9 phones still needs on-device measurement.
