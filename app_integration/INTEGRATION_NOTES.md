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
