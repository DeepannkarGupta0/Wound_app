# App integration notes (22 Dec 2026)

Folder: `app_integration/WoundCare_TeamB_Handoff` (copy of the Team B Flutter app handoff).

## What was added / changed

### Models (offline, bundled)
`assets/models/` (added to `pubspec.yaml` `assets:`):
- `wound_type_gate_v1.onnx` (5.8 MB, wound type / normal gate, 192×192)
- `wound_binseg_v1.onnx` (42.0 MB, binary wound mask, 256×256)
- `twa_tissue_seg_v1.onnx` (42.0 MB, 4 tissue classes, 384×384)
- `twa_attrs_v1.onnx` (15.4 MB, 6 TWA attributes, EfficientNet-B0, 224×224)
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

APK output: `build/app/outputs/flutter-apk/app-release.apk` (193.7 MB, arm64-v8a + armeabi-v7a;
x86_64 native libs excluded). Copied to `dist/WoundCare_TWA_test_2.0.1.apk`
(SHA-256 `251F9807D82731C632EE549CDA53BA1550B87D7DE150E7D86E6C40B60AF33FED`).
For a normal release build (blocked until doctors approve the question file), omit
`--dart-define=ALLOW_DRAFT_CLINICAL=true`.
