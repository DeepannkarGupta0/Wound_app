# WoundCare — technical decisions and open approvals

Why the app is built the way it is, and everything that still needs a
doctor, native speaker, supervisor or the model team before real patient
use. Update it whenever a decision changes.

## 1. Waiting for approval (blocks real patient use)

| Item | Where | Who approves |
|---|---|---|
| Disclaimer, tier names, next actions | `lib/core/l10n/strings_*.dart` | Project doctors |
| Question wording | `lib/features/assessment/data/questions/woundcare_symptoms_v1.json` | Project doctors |
| Which answers force Tier 3 (now heat/swelling, pus/odour/fever); diabetes/numbness record-only | `lib/domain/safety_rules.dart` | Project doctors |
| Hindi and Hinglish text | `strings_hindi.dart`, `strings_hinglish.dart`, question JSON | Fluent speaker |
| Chhattisgarhi text (uses "मितानिन" for ASHA) | `strings_chhattisgarhi.dart`, question JSON | Native speaker |
| Chhattisgarhi voice recordings (none yet) | `assets/audio/`, `docs/VOICE.md` | Native speaker + team |
| Model files, preprocessing, label→tier table, `maxInputImages` | `docs/MODEL_INTEGRATION.md` | Model team + doctors |
| Fallback when detector confidence < 0.35 (now: retake only) | `assessment_service.dart` | Model team + doctors |
| Primary-photo strategy for multi-photo checks (with a real model: only the user's main photo is analysed; DEMO analyses none) | `assessment_service.dart` | Model team |
| Changing the question file `status` to `doctor_approved` (+ approval record) — unlocks clinical checks | `woundcare_symptoms_v1.json` | Project doctors |
| Dataset acknowledgements on About screen (none shown until verified) | `about_screen.dart` | Model team |
| Cloud sync (not built) | — | Supervisor, hospital, ethics |
| Ethics approval and consent process before any real photo | — | Institution |
| Release signing / Play Store | — | Team |

Naming note: the original handoff calls the model team *Team A*; the v2
brief calls it *Team B*. Documents say "model team".

## 2. Decisions

**Storage.** SQLite + SQLCipher; random 256-bit key in Android Keystore.
Photos live inside the encrypted database; the camera's temporary JPEG is
deleted immediately. Android backup off. Migrations: `DATABASE_MIGRATIONS.md`.

**Patient ID (v2).** 6 random digits, stored as a String (leading zeros
kept), no check digit (all 1,000,000 IDs usable). Unique **only on this
phone**; offline phones can produce the same ID, so every patient also has a
UUID, which is the real identity. Pre-v2 10-digit IDs still work.

**Session.** The last opened patient is remembered (`app_session` table).
App opens straight to Home unless 15+ days passed since the last activity;
then an ID screen shows no patient data. Activity = opening, resuming,
leaving the app, saving data — never background timers. On resume after
15 days all open pages are closed before locking. **The ID check is not
strong authentication** (6 digits can be guessed); the phone's own screen
lock is still needed. "Switch patient" forgets the remembered patient.

**Wounds.** Patient → wounds → assessments → up to 4 photos. Medicines and
doctor notes belong to one wound. Tapping a body place that already has a
wound continues that wound.

**Multiple photos.** All photos are saved; each passes its own quality
check before the check can continue. Today's model contract takes one
image, so only the photo marked **main** is analysed; the result screen says
"Only the main photo (photo N) was checked". `AssessmentService.modelInputIndices`
is the single place to change when a multi-image model exists.

**Medicines and doctor notes** are typed by people (patient/family or
health worker, recorded as `entered_by`). The app never suggests, edits or
generates them. A medicine change marks the old entry changed/stopped with an
end date; nothing is overwritten.

**Questions** are versioned JSON validated at start-up; their clinical rule
must equal `SafetyRules.approvedRules`. Answers are saved by question ID
with the set version. A broken file blocks checks rather than running them
half-complete.

**Safety rules.** Final tier = max(image tier, symptom floor): the model can
never lower a symptom-driven tier.

**Model.** UI talks only to `WoundModelService`. DEMO model: always Tier 1,
labelled DEMO everywhere and in the database.

**DEMO vs clinical (v2.0.1, after independent review).**
- *DEMO mode* (`DemoWoundModelService`, today): development/testing only.
  Draft questions allowed but labelled "DEMO testing". The DEMO model never
  looks at photos, so **no photo is recorded as analysed**
  (`analysed_by_model = 0`, `model_result.photos_analysed = false`); the
  result screen says "DEMO: no photo was analysed"; the checking screen
  says "Preparing a DEMO result… The photos are not analysed"; every tier
  badge (Home wound cards, wound picker, report lists, comparisons) carries
  a DEMO tag. DEMO results saved by v2.0.0 are shown the same way.
- *Clinical mode* (any non-DEMO model): refused unless the question set is
  `doctor_approved` with an approval record. Enforced in the questions
  screen **and** in `AssessmentService.run` (throws `ClinicalUseBlocked`
  before any model call or save).

**Version.** `pubspec.yaml` `version:` = About screen version + build
(2.0.1+3); a test fails if they differ. Application ID unchanged.

**Photo quality.** Brightness 55–215 and Laplacian variance ≥ 40 on a
320-px copy, in a background isolate. Starting values — tune on real phones.

**Voice.** Hybrid offline: approved clip → phone TTS. Hinglish speaks the
Hindi text. Chhattisgarhi without a recording uses the Hindi voice. While
speaking, a banner always shows the source (approved recording / phone
computer voice / Hindi voice reading Chhattisgarhi). No recordings exist
yet; none are generated. Only one sentence plays at a time; speech stops
on navigation and when the app is backgrounded.

**Dependencies.** No new packages in v2 (clips use a small native
MediaPlayer channel). `flutter_tts` still applies the old Kotlin Gradle
plugin — Flutter warns this will break in a future version; watch for an
update.

## 3. Not built on purpose
Cloud sync, Workmanager, any network call, analytics, QR codes, diagnosis,
medicines suggestions, recovery dates.
