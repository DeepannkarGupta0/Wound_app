# WoundCare

**App to Document and Enhance Wound Recovery** — an offline-first Android
app (Flutter) that helps patients in rural Chhattisgarh photograph their
wounds at home, answer three questions, and see when to seek care.

> ⚠ Research decision-support only — **not a diagnosis.** The AI model is
> not connected yet; every result is labelled **DEMO** and **no photo is
> analysed**. Medical wording, questions and rules are provisional until
> approved by the project doctors. **Not for clinical use.**

Version **2.0.2 (build 4)** · application ID `in.woundcare.woundcare_app`.
Designed & developed by **Aradhy Dwivedi** and **Sakshi Patel**.
The AI model is prepared separately by the project's model team (Team B).

Photos can be taken with the camera or uploaded from the phone gallery (up to 4).

## Status at a glance

| Area | Status |
|---|---|
| Registration, 6-digit ID, 15-day lock, switch patient | ✅ Implemented |
| Encrypted local database, migration v1→v2, trash, delete all data | ✅ Implemented |
| Multiple wounds; reports, medicines, doctor notes per wound | ✅ Implemented |
| Up to 4 photos per check, per-photo quality check | ✅ Implemented |
| Safety rule: urgent symptoms force Tier 3 | ✅ Implemented (rule itself awaits doctors) |
| Four languages | ✅ Implemented (text awaits native-speaker review) |
| Voice: phone TTS with on-screen source banner; recordings slot | ✅ Implemented (no recordings yet) |
| **Wound result from photos** | 🧪 **DEMO only** — stand-in model, photos NOT analysed, every result labelled DEMO |
| Real detector/classifier, preprocessing, label→tier table | ⏳ **Awaiting Team B** (model files + written contract) |
| Question wording and clinical rules | ⏳ **Awaiting doctor approval** — question file is `draft_pending_doctor_approval` |
| Tier names, next-step actions, disclaimer wording | ⏳ **Awaiting doctor approval** |
| Chhattisgarhi recordings | ⏳ Awaiting native speaker (none generated or faked) |
| Clinical use | 🚫 **Blocked by code** until a real model is connected AND the questions are marked doctor-approved |

**DEMO vs clinical:** with the DEMO model the app runs end-to-end for
development and testing — draft questions are allowed but shown as
"DEMO testing", and every result says the photos were not analysed. As soon
as a real (non-DEMO) model is connected, a check is refused unless the
question file is `doctor_approved` with an approval record
(`AssessmentService.canRunWith`). See `docs/QUESTION_CONFIG.md`.

## Features
- No login: register → consent → 6-digit Patient ID; remembered on the
  phone, with an ID check after 15 days of inactivity; switch patient.
- English, Hindi, Hinglish, Chhattisgarhi (drafts pending native review).
- Several wounds per patient; each has its own photos, reports, medicine
  history and doctor notes.
- Wound check: choose wound → up to 4 photos (each quality-checked) →
  3 questions → result with safety rules (urgent symptoms force Tier 3).
- Encrypted local database (SQLCipher); photos never in the gallery;
  trash bin with restore; delete all data. No network use.
- Offline voice: approved recordings first, phone text-to-speech otherwise;
  a banner always says which one is speaking.

## Run it

```powershell
flutter pub get
flutter test
flutter run
```

Build an APK: `flutter build apk --release --split-per-abi`
(signed with the debug key — **not** Play Store ready).

## Project layout
```
lib/
  core/       theme, languages (l10n), shared widgets
  domain/     pure rules: Patient ID, safety rules, photo quality, tiers
  data/       encrypted database, migrations, repositories
  services/   session lock, assessment pipeline, model boundary, voice
  features/   screens (onboarding, home, camera, assessment, wounds, profile)
    assessment/data/questions/   versioned symptom questions (JSON)
assets/audio/ prerecorded voice clips + manifest
docs/         decisions, migrations, model guide, questions, voice, tests
```

## Documentation
- [docs/DECISIONS.md](docs/DECISIONS.md) — decisions and **pending approvals**
- [docs/MODEL_INTEGRATION.md](docs/MODEL_INTEGRATION.md) — for the model team
- [docs/DATABASE_MIGRATIONS.md](docs/DATABASE_MIGRATIONS.md)
- [docs/QUESTION_CONFIG.md](docs/QUESTION_CONFIG.md)
- [docs/VOICE.md](docs/VOICE.md)
- [docs/TESTING_REPORT.md](docs/TESTING_REPORT.md)
- [docs/AUDIT_2026-12-16.md](docs/AUDIT_2026-12-16.md)
