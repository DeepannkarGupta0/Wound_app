# App integration notes (22 Dec 2026, updated 23 Dec 2026)

Folder: `app_integration/WoundCare_TeamB_Handoff` (copy of the Team B Flutter app handoff).

## What was added / changed

### Models (offline, bundled)
`assets/models/` (added to `pubspec.yaml` `assets:`):
- `wound_type_gate_v1.onnx` (2.9 MB float16, wound type / normal gate, 192×192)
- `wound_binseg_v1.onnx` (42.0 MB, binary wound mask, 256×256)
- `twa_tissue_seg_v1.onnx` (42.0 MB, 4 tissue classes, 384×384)
- `twa_attrs_v1.onnx` (7.8 MB float16, 6 TWA attributes, EfficientNet-B0, 224×224)
- Sidecar `.json` contracts copied alongside for reference.

### Native Android (Kotlin)
- `android/app/src/main/kotlin/in/woundcare/woundcare_app/WoundOnnxEngine.kt`
  - ONNX Runtime Android pipeline: gate → binseg → attrs → tissue; one session loaded at a time.
  - EXIF orientation fix, RGB resize + ImageNet normalization matching training/export.
  - Returns raw probabilities per photo to Dart; no patient label logic in Kotlin.
- `MainActivity.kt`: added MethodChannel `woundcare/onnx_model` method `analyze`
  (runs on background thread, returns result on main thread).
- `android/app/build.gradle.kts`: added `com.microsoft.onnxruntime:onnxruntime-android:1.29.0`.
- `android/gradle.properties`: lower Gradle/Kotlin memory settings for this laptop.

### Dart
- `lib/services/model/twa_rules.dart`: pure Dart combining of 1–4 photo results + guideline-based
  draft rule table (Healed/Healing/Not healing/Go to hospital internally).
- `lib/services/model/real_wound_model_service.dart`: real `WoundModelService`
  (`maxInputImages = 4`, `isDemo = false`, version `twa-onnx-v1.0+gpu20261222+2label`).
  All captured photos are sent; flip TTA is used for single-photo checks only.
- `lib/services/model/wound_model_service.dart`: `ModelOutput.medicalFindings` optional map (saved
  in `model_result` JSON; no DB schema change).
- `lib/main.dart`: replaced `DemoWoundModelService()` with `RealWoundModelService()`.
- `lib/services/assessment_service.dart`: sends all photos (primary first) up to model limit;
  marks all analysed photos; dev-only `--dart-define=ALLOW_DRAFT_CLINICAL=true` override
  (default false, so normal release builds remain blocked until doctor approval).
- `lib/domain/safety_rules.dart` + question JSON: diabetes/numbness = Yes now raises floor to
  Tier 2 (`warning_if_yes`).
- `lib/data/wound_repository.dart`: saves all analysed photo positions in `model_result`.
- `lib/core/l10n/*`: patient labels are now only **Recovering** (Tier 0/1/2) and
  **Not Recovering** (Tier 3); remarks under "What to do next" (routine care / keep clean /
  visit clinic soon / go to hospital now). Note text updated to "All N photos were checked".
  Added draft-testing warning string in 4 languages.
- `lib/features/assessment/result_screen.dart`, `symptom_questions_screen.dart`: show the
  2 labels and development draft warning.

### Tests / docs
- `test/twa_rules_test.dart`: rule/combination tests.
- `test/domain_test.dart`: diabetes/numbness raises to Tier 2.
- `test/widget_test.dart`: result label expectation updated to "Not Recovering".
- `docs/MODEL_CONTRACT.md`: filled model/preprocessing contract.

## Build command used (Windows, Flutter 3.50.3 / Dart 3.14.3)

```powershell
$env:JAVA_HOME="D:\jdk-21"
$env:ANDROID_HOME="D:\sdk"
$env:ANDROID_SDK_ROOT="D:\sdk"
flutter build apk --release --target-platform android-arm,android-arm64 --dart-define=ALLOW_DRAFT_CLINICAL=true
```

Historical 2.0.1 build: one universal APK 193.7 MB at `dist/WoundCare_TWA_test_2.0.1.apk`.

23 Dec 2026 update (v2.0.2, build 4): split per ABI APKs ->
- `app-arm64-v8a-release.apk` **144.3 MB** (versionCode 2004, SHA-256 `287D071EC5FA0198A721D36D602CB6D556EC04D3C9A8B9D5010A895DC7B6AA0A`)
- `app-armeabi-v7a-release.apk` **131.9 MB** (versionCode 1004, SHA-256 `A00A9D7F5A0CC1A2DC18C0898212C67A65144E170EADD05A5C9CFB9DAF2F0210`)
Copied to `dist/WoundCare_TWA_test_2.0.2_arm64.apk` and `dist/WoundCare_TWA_test_2.0.2_arm32.apk`.
For a normal release build (blocked until doctors approve the question file), omit
`--dart-define=ALLOW_DRAFT_CLINICAL=true`.


## Update 23 Dec 2026 (v2.0.2, build 4)

### Gallery upload
- `image_picker` added. Camera screen now has **Upload from gallery**:
  - adds 1-4 photos (same 4-photo limit) or replaces one photo from review;
  - also available when camera permission is denied or camera cannot start;
  - gallery photos are rotated from EXIF, shrunk to max 1600 px and saved as JPEG (quality 88)
    in a background isolate (`preparePickedPhoto` in `lib/domain/image_quality.dart`);
  - same brightness/blur quality check runs before continuing.
- Temp picker cache copies are deleted after reading; originals are never touched.

### APK size changes (193.7 MB universal -> 144.3 MB arm64 / 131.9 MB arm32)
- Split per-phone-type APKs (`--split-per-abi --target-platform android-arm,android-arm64`).
- `wound_type_gate_v1.onnx` and `twa_attrs_v1.onnx` converted to float16 weights
  (`scripts/make_fp16_app_models.py`, I/O stays float32, no Kotlin changes):
  5.8 -> 2.9 MB and 15.4 -> 7.8 MB. Same test split: gate 0.915 acc / 0.913 F1 (was 0.913 / 0.910);
  attrs mean acc 0.604 / F1 0.293 identical; attrs speed unchanged, gate ~25 ms extra per photo
  on desktop CPU.
- `wound_binseg_v1.onnx` and `twa_tissue_seg_v1.onnx` stay float32: float16 kept accuracy
  (Dice 0.806 / mDice 0.554) but was ~6-7x slower on CPU, so not used.
- INT8 quantization was tested and rejected (details in the root README):
  - gate: static 4.9% / dynamic 9.2% accuracy (vs 91.3%)
  - attrs: static mean acc 0.580 / F1 0.252 (vs 0.604 / 0.293); dynamic collapsed
  - tissue: static mDice 0.442, dynamic 0.539 (vs 0.554) and slower
  - binseg: dynamic Dice 0.796 (vs 0.806) and ~4x slower
- `flutter analyze` clean; **98 tests passed** (2 new tests for gallery photo preparation).


## Update 23 Dec 2026 (v2.0.3, build 5) - retrained accuracy models

### Models changed
- `wound_type_gate_v1.onnx`: MobileNetV3-Large, 224x224 (was 192x192 Small). Test acc **0.9329** /
  macro-F1 **0.9335** on 447 original test images (was 0.9128 / 0.9102). Group accuracy 0.9732,
  ulcer-type recall 0.9788. Float16 (`onnx_size_bytes` 8,444,327).
- `twa_tissue_seg_v1.onnx`: low-LR fine-tune of previous checkpoint (`runs/tissue_seg_v6_ft25_...`).
  Validation mDice **0.5355** (0.5485 with flip-TTA) vs 0.5280; validation dominant 44/64
  (45/64 TTA) vs 40/64; test DFU + WoundTiLS dominant **30/37** with TTA (was 29/37); test mDice
  0.4961 TTA (was 0.4954). Float32, 44,077,052 bytes.
- `twa_attrs_v1.onnx`: EfficientNet-B0 retrained 60 epochs (epoch 14), float16 8,131,894 bytes.
- `twa_attrs_v1_b1.onnx`: new EfficientNet-B1 (epoch 11), float16 13,154,914 bytes.
  Two models are averaged per attribute (softmax probabilities) in `WoundOnnxEngine.combineAttrs`.
  Ensemble on original files: validation 0.6531 acc / 0.2953 F1; test **0.6294 acc / 0.2901 F1**
  (was 0.6042 / 0.2930 single B0).
- `wound_binseg_v1.onnx`: unchanged (val Dice 0.806).

### Code changes
- `WoundOnnxEngine.kt`: `GATE_SIZE = 224`; adds second attribute model stage; new `runAttrsLogits`
  + `combineAttrs` average the two models; `MODEL_VERSION = "twa-onnx-v1.1+retrained20261223+2label"`.
- `real_wound_model_service.dart`: model version updated.
- `assets/models/twa_attrs_v1_b1.onnx` + `.json` added; all sidecar JSONs updated.
- `scripts/export_twa_onnx.py`: `--attrs-name`, `--skip-tissue`; supports EfficientNet-B1.
- `scripts/export_gate_models_onnx.py`: supports MobileNetV3-Large, `--skip-binseg`.
- `scripts/make_fp16_app_models.py`: converts gate + both attribute models; always refreshes float32 copies.
- `scripts/train_twa_attributes.py`, `train_tissue_seg.py`, `train_wound_type.py`: added cache/strong-aug/
  loss/schedule options (defaults unchanged). Note: do not use label smoothing with weighted CE + ignore index
  in segmentation (it collapsed background/necrotic classes in local tests).
- App version 2.0.3+5; About screen/test updated.

### Resulting APKs (`--split-per-abi --target-platform android-arm,android-arm64 --dart-define=ALLOW_DRAFT_CLINICAL=true`)
- arm64-v8a: **160.6 MB** (versionCode 2005, SHA-256 `C2058774F3214B2F50B3642AC9EC8DA1C4B4E895E8CE7B73A572D37266009145`)
- armeabi-v7a: **148.2 MB** (versionCode 1005, SHA-256 `BCEB2FCFDF2249EF96744AA4AA534C7809FC0DA18F51A1C29A27F83F675AF7F3`)
- Copied to `dist/WoundCare_TWA_test_2.0.3_arm64.apk` and `dist/WoundCare_TWA_test_2.0.3_arm32.apk`.
- `flutter analyze` clean; `flutter test` **98 passed**. Still not tested on a physical phone.


## Update 23 Dec 2026 (v2.0.4, build 6) - duplicate-free grouped gate

- Added `scripts/make_wound_type_grouped_split.py` + `data/manifests/kaggle_woundtype_grouped_split.csv`:
  1,455 groups (original + mirrored + near-identical copies kept together), 2,048 train / 434 val / 458 test.
- Retrained gate (`runs/v4_large_grouped_20261223-144805/best.pt`, MobileNetV3-Large 224 px, epoch 12):
  grouped test acc **0.7860** / macro-F1 **0.8359** (458 unseen images); group accuracy 0.9017,
  ulcer-type recall 0.9292. Old split was leaked (327/447 test images had mirrored copies in train).
- Exported `wound_type_gate_v1.onnx` + float16, updated sidecars and `MODEL_VERSION`
  `twa-onnx-v1.2+groupedgate20261223+2label`; app version 2.0.4+6.
- APKs: arm64-v8a **160.6 MB** (versionCode 2006, SHA-256 `EC4BDB7F04B7AA7912FE3FFA81748E275D9BF1D734B9C4E382ADD106BCC8158A`);
  armeabi-v7a **148.2 MB** (versionCode 1006, SHA-256 `7B76D62C7FC73F509ED2524B9633EB08DDD61FBEDB746A7BCE5770E9112C576A`).
  Copied to `dist/WoundCare_TWA_test_2.0.4_arm64.apk` and `dist/WoundCare_TWA_test_2.0.4_arm32.apk`.
- `flutter analyze` clean; `flutter test` 98 passed.


## Update 23 Dec 2026 (v2.0.5, build 7) - all-float16 small APK + gate refresh

- Converted all 5 ONNX models to float16 (`scripts/make_fp16_app_models.py`):
  gate 8.1 MB, attrs 7.8 MB, attrs_b1 12.6 MB, binseg 21.0 MB, tissue 21.0 MB (~70 MB total).
  Float32 checks matched: binseg val Dice 0.8059 / IoU 0.6749; tissue val mDice 0.5356 (0.5485 TTA),
  test dominant 30/37; speed cost 6-7x slower CPU for the two segmentation models.
- Gate replaced with PNG-cache grouped-split model (`runs/v5_large_grouped_png_20261223-175127/best.pt`, epoch 12):
  app-style original-file check acc **0.7795** / macro-F1 **0.8198** on 458 unseen grouped test images;
  validation 0.8871 / 0.8876; group accuracy 0.9017, ulcer recall 0.9208. Extra seeds / EfficientNet-B0 /
  256 px / ensembles were tried; best clean test 78.6% (ensemble), not kept because <80% and bigger.
- `MODEL_VERSION` `twa-onnx-v1.3+fp16all20261223+2label`; app version 2.0.5+7.
- APKs: arm64-v8a **121.2 MB** (versionCode 2007, SHA-256 `BF34DC31708E1275349FC4BB92C28CCD087580CC42259D6D731386102AB43FC7`);
  armeabi-v7a **108.8 MB** (versionCode 1007, SHA-256 `D9B2C789F42C41F6D1B0DDCBF25AE089D81D19C410A461ECEBD64684E877EFD5`).
  Copied to `dist/WoundCare_TWA_test_2.0.5_arm64.apk` and `dist/WoundCare_TWA_test_2.0.5_arm32.apk`.
- `flutter analyze` clean; `flutter test` 98 passed.
