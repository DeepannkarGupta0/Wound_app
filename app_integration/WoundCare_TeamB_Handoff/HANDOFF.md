# WoundCare — Handoff package for Team B

**App to Document and Enhance Wound Recovery** — offline-first Android app
(Flutter) for wound self-monitoring in rural Chhattisgarh.
Designed and developed by **Aradhy Dwivedi** and **Sakshi Patel**.

| | |
|---|---|
| Source snapshot | Git branch `chore/comment-cleanup`, commit `dfaad5f0b8124751d985323ba07f21123e423e76` (2026-12-21) |
| App version | 2.0.5 (build 7) — `pubspec.yaml` `version: 2.0.5+7` |
| Application ID | `in.woundcare.woundcare_app` |
| Platform in scope | **Android only** (minSdk 28 / Android 9, targetSdk 36) |
| Package prepared | 2026-12-22 |

> ⚠ **Research decision-support only — not a diagnosis. Not for clinical use.**
> No real AI model is connected. Every result is produced by a stand-in
> **DEMO** model that does not look at the photos, and is labelled DEMO.

This file is written for the handoff only. It does not replace the project
documents in `docs/` — read those for detail. Where this file and `docs/`
differ, see "Known documentation mismatches" below.

---

## 1. Current status

| Area | Status |
|---|---|
| Registration, consent, 6-digit Patient ID, 15-day inactivity lock, switch patient | Implemented |
| Encrypted local database (SQLCipher), migration v1→v2, trash/restore, delete all data | Implemented |
| Several wounds per patient; reports, medicines and doctor notes per wound | Implemented |
| Up to 4 photos per check, each with an on-device quality check | Implemented |
| 3 symptom questions (versioned JSON) + safety rule: urgent symptoms force Tier 3 | Implemented — **wording and rules await doctor approval** |
| English, Hindi, Hinglish, Chhattisgarhi | Implemented — **text awaits native-speaker review** |
| Offline voice: approved recordings first, phone text-to-speech otherwise, on-screen source banner | Implemented — **no recordings exist yet** |
| Name/Village accept letters and spaces only; Patient ID fields accept exactly 6 digits | Implemented (latest commits) |
| **Wound result from photos** | **DEMO only** — stand-in model, photos NOT analysed |
| Real detector/classifier, preprocessing, label→tier table | **Awaiting Team B** (this package) |
| Clinical use | **Blocked in code** until a real model is connected AND the question file is doctor-approved |

Last verified on the original machine: `flutter analyze` — no issues;
`flutter test` — 85 tests passed; `flutter build apk --release` — succeeded.
(Package-level verification results are reported separately with the ZIP.)

---

## 2. Requirements

| Tool | Version used to build this snapshot |
|---|---|
| Flutter | **3.50.3** (stable) |
| Dart | **3.14.3** (`pubspec.yaml` requires `sdk: ^3.14.3`) |
| Android Gradle Plugin | 9.3.1 (`android/settings.gradle.kts`) |
| Gradle | 9.5.0 (`android/gradle/wrapper/gradle-wrapper.properties`) |
| Kotlin | 2.4.20 |
| Android NDK | **28.2.13676358** — install it from Android Studio → SDK Manager → SDK Tools → NDK (Side by side). The build fails without it. |
| JDK | The JDK bundled with Android Studio |

Older Flutter versions are not expected to work: the project uses the
`material_ui` package (`import 'package:material_ui/material_ui.dart'`),
which is the template default in this Flutter version.

---

## 3. Setup, run, analyze, test

Extract the ZIP, open a terminal in the extracted `WoundCare_TeamB_Handoff`
folder, then:

```powershell
flutter pub get
```
```powershell
flutter analyze
```
```powershell
flutter test
```
```powershell
flutter run
```

- `flutter run` needs an Android device or emulator (Android 9+). The app
  uses the camera; on an emulator, set the emulator camera to "Emulated"
  or "Webcam".
- Tests run on the desktop: the database tests use `sqflite_common_ffi`
  with in-memory databases, so no device is needed.
- Build an APK for local testing:
  ```powershell
  flutter build apk --release
  ```
  This is signed with the **debug key** (no release signing is configured).
  It is **not** Play Store ready.
- Files that Flutter or Gradle regenerate on the first build were left out
  on purpose: `android/local.properties`, the Gradle wrapper scripts/jar,
  `GeneratedPluginRegistrant`, `.dart_tool/`, `build/`.

Code style: format with `dart format --line-length 120` (project convention).

---

## 4. Implemented features (user flow)

1. **First launch:** choose language → New patient → name, age, village →
   consent → a random **6-digit Patient ID** is shown (read aloud on request).
   No login, no password; the ID is an identifier, not authentication.
2. **Returning:** the last patient is remembered. After **15 days without
   use**, an ID screen appears that shows no patient data. "Already
   registered" opens records saved on this phone by Patient ID.
3. **Home:** Patient ID card, "Check my wound", wound list, previous reports.
4. **Wound check:** choose an existing wound or tap a body place on the
   diagram → take **up to 4 photos** (each must pass the quality check;
   one is marked **main**) → **3 symptom questions** → analysis → result
   (tier, next step, disclaimer).
5. **Wound history:** reports, photo comparison, medicines and doctor notes
   (typed by people; the app never suggests medicines).
6. **Profile:** edit details, language, voice settings, trash bin, privacy,
   delete all data, About (credits).

---

## 5. Architecture

```
lib/
  main.dart            wires services; MODEL INTEGRATION POINT (line ~36)
  app.dart, app_scope.dart   MaterialApp + InheritedWidget scopes (no state-management package)
  core/      theme, l10n (AppStrings + 4 language classes), shared widgets
  domain/    pure rules: patient_id, person_text, risk_tier, safety_rules,
             image_quality, body_region
  data/      app_database (SQLCipher, schema v2, migrations), repositories, models
  services/  assessment_service (pipeline), session_service (15-day lock),
             voice_service, model/ (THE AI BOUNDARY)
  features/  onboarding, home, camera, assessment, wounds, profile, shell
    assessment/data/questions/woundcare_symptoms_v1.json   versioned questions
assets/audio/manifest.json    voice-clip manifest (empty: no recordings)
test/        domain_test, repository_test, widget_test, test_helpers
docs/        decisions, migrations, model guide, questions, voice, testing report
android/     Android project (Kotlin MainActivity with a small audio-clip channel)
```

Key design points:
- **All data stays on the phone.** No network calls, no cloud sync, no
  analytics. Android backup is disabled (`android:allowBackup="false"`).
- **Encryption:** SQLCipher database; random 256-bit key created on first
  launch and kept in Android Keystore (`flutter_secure_storage`). Photos are
  stored inside the encrypted database, never in the gallery.
- **Identity:** each patient has an internal UUID (real identity) plus the
  6-digit display ID (unique only on one phone).
- **Localisation:** a missing translation is a compile error (abstract
  `AppStrings`).

---

## 6. AI integration entry point

The app talks to the AI **only** through one interface:

`lib/services/model/wound_model_service.dart`

```dart
abstract interface class WoundModelService {
  static const double minDetectionConfidence = 0.35;
  String get modelVersion;      // model + preprocessing version, saved with every result
  bool get isDemo;              // must be false for a real model
  int get maxInputImages;       // how many photos ONE analysis accepts
  Future<ModelOutput> analyze(List<Uint8List> jpegImages);
}

class ModelOutput {
  final double detectionConfidence; // Stage 1 confidence, 0–1
  final RiskTier imageTier;         // Stage 2 label mapped to a tier
  final String modelVersion;
  final bool isDemo;
}
```

- **Today:** `lib/services/model/demo_wound_model_service.dart`
  (`DemoWoundModelService`) — always Tier 1, `isDemo = true`.
- **To connect a real model:** write
  `lib/services/model/real_wound_model_service.dart` implementing the
  interface, then in `lib/main.dart` replace `const DemoWoundModelService()`
  at the line marked **MODEL INTEGRATION POINT**.
- **Pipeline** (`lib/services/assessment_service.dart`, `AssessmentService.run`):
  1. validates photos (1–4, all passed quality check);
  2. refuses clinical use unless the question set is doctor-approved
     (`canRunWith` → throws `ClinicalUseBlocked`);
  3. `modelInputIndices` picks the photos sent to the model — today only
     the **main** photo;
  4. `analyze(...)`;
  5. `detectionConfidence < 0.35` → `NeedsRetake` (user retakes);
  6. `SafetyRules.decide` — final tier = max(image tier, symptom floor);
     **the model can never lower a symptom-driven tier**;
  7. saves all photos, which one was analysed, the model output and answers.
- **Input to `analyze`:** JPEG bytes exactly as the Android camera produced
  them (the `camera` plugin), one per list entry. Any decoding, cropping,
  resizing and normalisation happen inside your implementation.
- **Tiers** (`lib/domain/risk_tier.dart`, stored as numbers — do not
  renumber): 0 healthy/healed · 1 healing · 2 warning/slow-healing · 3 urgent.

Full guide: `docs/MODEL_INTEGRATION.md`.

---

## 7. Model input/output and preprocessing contract

**Nothing below has been confirmed by the model team.** The app developers
did not, and must not, invent these values. Team B must provide them in
writing (a filled-in `MODEL_CONTRACT.md`) before integration.

| Item | Status |
|---|---|
| Model files (Stage 1 detector, Stage 2 classifier) and format (ONNX / TFLite) | **NEEDS CONFIRMATION** |
| Runtime and version (e.g. ONNX Runtime Mobile, LiteRT), opset | **NEEDS CONFIRMATION** |
| Detector input: width × height, RGB/BGR, dtype, NCHW/NHWC, value range, mean/std | **NEEDS CONFIRMATION** |
| Detector output tensors and how to read box + confidence | **NEEDS CONFIRMATION** |
| Crop rule between stages | **NEEDS CONFIRMATION** — the original project plan mentions "+15 % padding, square"; not confirmed |
| Classifier input size, colour order, dtype, layout, normalisation | **NEEDS CONFIRMATION** — the original plan mentions 224×224; not confirmed |
| Classifier output: label list in index order | **NEEDS CONFIRMATION** |
| Label → RiskTier (0–3) mapping | **NEEDS CONFIRMATION and doctor approval** |
| Confidence / abstain rule | **NEEDS CONFIRMATION** — the app currently uses 0.35 on detector confidence (from the original plan) and asks for a retake below it |
| Images per analysis (`maxInputImages`) | **NEEDS CONFIRMATION** — the app assumes 1 (main photo only) |
| EXIF orientation handling of camera JPEGs | **NEEDS CONFIRMATION** — say whether the model expects the image rotated upright |
| Model version string + preprocessing code hash | **NEEDS CONFIRMATION** |
| Size / speed targets on a low-end Android 9 phone | Proposed in the docs: model < 20 MB, peak RAM < 120 MB, < 150 ms per photo — **to be agreed** |

Deliverables requested from Team B (see `docs/MODEL_INTEGRATION.md` §2):
model files; filled-in contract; the exact preprocessing code used in
training plus its hash; ~100 calibration images **whose licence allows
redistribution** (no real patient photos without ethics approval) with the
expected outputs; an evaluation report (per-class recall, Tier 3 recall,
skin-tone and lighting breakdown, before and after quantisation).
Model files go in `assets/models/` (create it and add it to `assets:` in
`pubspec.yaml`).

---

## 8. Responsibilities

**Team B (model team):**
- Train, evaluate and export the detector and classifier.
- Deliver the written preprocessing contract and reference preprocessing code.
- Propose the label → tier mapping for doctor approval.
- Implement or support `RealWoundModelService` and choose a runtime proven to
  load the delivered files on a real Android 9 device.
- Add model integration tests (`docs/MODEL_INTEGRATION.md` §5): reference
  outputs on calibration images, label→tier table, `isDemo == false`,
  low-confidence → retake, urgent symptoms still force Tier 3, performance.
- Provide verified dataset acknowledgements/licences for the About screen.

**App team (Aradhy Dwivedi, Sakshi Patel):** UI, data, safety pipeline,
languages, voice, reviews of any change to the files listed in §9.

**Project doctors:** question wording, safety rules, tier names/next steps,
disclaimer, label→tier table, and switching the question file to
`doctor_approved`.

---

## 9. Clinical safety restrictions (must not be bypassed)

- The app **does not diagnose** and **never suggests medicines**. Results
  are triage guidance only, with a disclaimer on every result screen.
- **Symptoms can only raise the tier:** final tier = max(image tier,
  symptom floor). Heat/swelling and pus/odour/fever force Tier 3.
  Diabetes/numbness is recorded only. (`lib/domain/safety_rules.dart`)
- **Clinical gate:** with any non-DEMO model, every check is refused until
  the question file has `status: doctor_approved` with `approval.approved_by`
  and `approval.approved_on`. This is enforced in the UI **and** in
  `AssessmentService.run`. Do not remove it. For development with a real
  model before approval, keep using the DEMO model.
- DEMO results must stay labelled DEMO and must never mark a photo as analysed.
- Do not change without review: `lib/services/model/*` (boundary),
  `lib/services/assessment_service.dart` (pipeline order),
  `lib/domain/safety_rules.dart`, `lib/domain/risk_tier.dart` (numbers are
  stored), `lib/features/assessment/data/questions/*.json`,
  `lib/data/app_database.dart` (schema and migrations).
- **No real patient photos or data** may be used before ethics approval and
  consent. Use dummy data for development.
- No cloud sync, uploads, analytics or external APIs. Keep SQLCipher, the
  Keystore key design, and Android backup disabled. Do not add permissions
  without agreement.

---

## 10. Known limitations and pending work

- **No real model**; every result is DEMO (photos not analysed).
- Question wording, safety rules, tier names, next steps and disclaimer
  **await doctor approval**; question file is `draft_pending_doctor_approval`.
- Hindi, Hinglish and Chhattisgarhi text **await native-speaker review**.
  No Chhattisgarhi recordings exist; Chhattisgarhi falls back to the Hindi
  phone voice (the app says so on screen).
- Patient ID is unique only on one phone (UUID is the real identity); the
  15-day ID check is not strong authentication.
- Photo-quality thresholds (brightness 55–215, Laplacian variance ≥ 40)
  are starting values — tune on real phones.
- Not yet tested on real low-end phones (camera, offline Hindi voice must be
  installed, performance, TalkBack).
- **No release signing**; not Play Store ready.
- `flutter_tts` still applies the legacy Kotlin Gradle plugin; Flutter warns
  this will break in a future version.
- Only Android is in scope: the iOS, macOS, Linux, Windows and web template
  folders are not included. They can be regenerated with
  `flutter create --platforms=<platform> .` if ever needed (not tested).
- Ethics approval and consent process are required before any real photo.

### Known documentation mismatches (in `docs/`, not fixed in this package)

- `docs/DECISIONS.md` says "Pre-v2 10-digit IDs still work". Since commit
  `bbebe44` the Patient ID fields accept exactly 6 digits. Patients migrated
  from v1 were already given a new 6-digit ID by the v2 database migration,
  which they can use; the 10-digit lookup code remains but is no longer
  reachable from the UI.
- `docs/TESTING_REPORT.md` reflects an earlier test count (78). The current
  suite has 85 tests.
- Older documents call the model team "Team A"; it is "Team B" here.

---

## 11. Package contents

Included: `lib/`, `android/`, `assets/`, `test/`, `docs/`, `pubspec.yaml`,
`pubspec.lock`, `README.md`, `analysis_options.yaml`, `.metadata`,
`.gitignore`, and this `HANDOFF.md`. Exported from the commit above with
`git archive` (committed files only), plus this file.

Not included: `.git/` history, `build/`, `.dart_tool/`, IDE files (`.idea/`,
`*.iml`), machine-specific `android/local.properties`, regenerated Gradle
wrapper and plugin-registrant files, unused platform folders (`ios/`,
`macos/`, `linux/`, `windows/`, `web/`), any APK, any patient data.
