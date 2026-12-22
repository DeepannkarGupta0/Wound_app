# Testing report

## v2.0.1 (build 3) — independent review fixes, 16 Dec 2026

| Command | Result |
|---|---|
| `flutter pub get` | OK (exit 0) — no dependencies added |
| `flutter analyze` | **No issues found** |
| `dart format --line-length 120 lib test` | Clean (0 files changed on final run) |
| `flutter test` | **78 passed, 0 failed** (v2.0.0 had 64; 14 added, none removed) |
| `flutter build apk --debug` | OK — 202.2 MB |
| `flutter build apk --release --split-per-abi` | OK — armeabi-v7a **21.1 MB** (22,156,118 B), arm64-v8a **24.8 MB** (26,024,164 B), x86_64 26.6 MB (27,908,319 B) |
| `aapt2 dump badging` (arm64 release) | `package: name='in.woundcare.woundcare_app' versionName='2.0.1'` (application ID unchanged) |

New / changed tests:
- **Question approval:** shipped set is a draft; missing/unknown status rejected; "approved" without an approval record rejected; approved-with-record accepted.
- **Clinical blocking:** non-DEMO model + draft questions → `ClinicalUseBlocked`, nothing saved (repository test) and the questions screen blocks before any answer (widget test). DEMO + draft allowed.
- **DEMO never analyses:** the former test "primary photo is the one analysed" was split, not weakened — DEMO now asserts *no* photo is analysed; a clinical-model test asserts the main photo is analysed. Result screen asserts "DEMO: no photo was analysed" and no "checked by the model" text; Home wound summary carries the DEMO flag.
- **Voice source:** TTS / Hindi-for-Chhattisgarhi / recording reported while speaking and cleared after; banner shown while speaking and gone after Stop; shipped manifest has no clips.
- **Version:** pubspec `version:` equals About screen version+build; About shows "2.0.1 (3)".

Bug found and fixed while testing: the new voice banner's Stop button had a
tooltip, but the banner sits outside the Navigator's Overlay → runtime error
and an error box over the screen. Replaced the tooltip with a Semantics label.
Banner moved from top to bottom so it never covers the Listen button.

Emulator (v2.0.1 release installed **over** existing v2.0.0 data):
patient, session, wound and both existing reports preserved; old v2.0.0 DEMO
report now shows "DEMO: no photo was analysed" and no "analysed" chip; Home
wound card shows "Healing DEMO"; voice banner "Phone voice
(computer-generated) — not a human recording" shown while speaking; no
errors in logcat.

---

## v2.0.0 (16 Dec 2026)

Environment: Windows 11, Flutter 3.50.3 / Dart 3.14.3, AGP 9.3.1, Gradle 9.5.0,
NDK 28.2.13676358. Emulator: "Medium Phone API 37.0" (Android 17, x86_64,
1080×2400). All patient data used was dummy data.

## 1. Static checks

| Command | Result |
|---|---|
| `flutter pub get` | OK (no new packages in v2) |
| `flutter analyze` | **No issues found** |
| `dart format --line-length 120 lib test` | Applied; tree formatted |

## 2. Automated tests — `flutter test`: **64 passed, 0 failed**

| File | Tests | Covers |
|---|---|---|
| `test/domain_test.dart` | 34 | 6-digit ID (leading zeros, collisions, give-up), UUID; safety escalation for every image tier; diabetes record-only; unknown IDs never escalate; question config load + 7 rejection cases; photo quality (dark/bright/blurry/sharp/damaged); 15-day boundary; hybrid voice (English, Hinglish→Hindi text, Chhattisgarhi honest fallback, approved vs unapproved clip, no voice, no overlap); DEMO labelling |
| `test/repository_test.dart` | 19 | v1→v2 migration with real v1 file (patients, legacy ID, wounds, answers, photo links, bytes, FK check); 4 photos/primary/analysed; 0/5/failed-quality rejected; answers + set version; wounds independent (reports, medicines, notes); chronological timeline; medication change keeps old entry; doctor note rules; trash/restore/delete-forever (photos, links, medicines, notes); delete all data + session; session active/locked/unlock/restart/only-activity/switch/deleted patient/legacy unlock |
| `test/widget_test.dart` | 11 | New patient flow + restart; returning patient; 15-day lock hides data; new wound → camera error/retry; choose existing / add new wound; 4-photo check → questions → urgent DEMO result, photo 2 analysed; wound history medicines + doctor visits; trash restore; profile language + switch patient; About credits; Listen speaks the screen |

Not testable on the PC: SQLCipher encryption itself (desktop has no
SQLCipher) — verified on the emulator instead (below).

### Real bugs the tests found and that were fixed
- Body-diagram side labels overflowed on narrow layouts.
- Third tab in wound history was off-screen (scrolling tab bar).
- (v1) delete-forever violated a foreign key; damaged JPEG crashed quality check.

## 3. Android builds

| Build | Result | Size |
|---|---|---|
| `flutter build apk --debug` | OK | 237.9 MB (all ABIs + debug runtime; not for users) |
| `flutter build apk --release --split-per-abi` | OK | armeabi-v7a **21.1 MB** (22,155,322 B) · arm64-v8a **24.8 MB** (26,023,372 B) · x86_64 26.6 MB (27,841,991 B) |

Most of the size is the Flutter engine plus SQLCipher's native library;
encryption was deliberately not traded for size. The 32-bit armeabi-v7a APK
is the one most budget Android 9 phones need.

Release builds are signed with the **debug key** — not Play-Store ready.
Warning (non-blocking): `flutter_tts` applies the old Kotlin Gradle Plugin.

## 4. Emulator walkthrough (debug APK)

| Step | Result |
|---|---|
| Install + launch | OK. Log: `Database keying operation returned:0` (SQLCipher), `Connected to TTS engine` |
| Language → Welcome → New patient → consent → ID | OK; ID **028 384** (leading zero kept) |
| Home | OK |
| Check my wound → body diagram → Left foot | OK |
| Camera permission **denied** | Clear message + Try again |
| Permission granted → live preview with frame | OK |
| Photo 1 + quality check | "The photo is clear" + safety note |
| Back from questions keeps photos | OK |
| Photo 2, "Make main photo" | OK |
| Questions from JSON; Yes to pus/fever | OK |
| Result | DEMO banner, **Urgent** (symptom override), disclaimer, Photo 2 marked as analysed |
| Force-stop + relaunch | Opens straight to Home (session remembered) |
| Wound history tabs, add medicine (health worker) | OK, all 3 tabs visible |
| Profile, About credits | OK |
| Switch to Hindi | Whole UI in Hindi, Devanagari renders well |
| Listen in Hindi | Button switches to Stop while speaking; engine used hi-IN |
| Switch patient → Already registered → 028384 | Records reopened |
| **Database file encrypted?** | First bytes `205 016 ~ _ …` — not "SQLite format 3" → encrypted |
| Stray photo files? | None in app cache or storage |
| Crashes / Flutter errors / overflows in logcat | None |

Found on the device and fixed: the "Saved." message covered the bottom
button → snackbars now float above it.

## 5. Not verified — needs a physical low-end phone
- Real camera quality, focus, low light; quality thresholds tuning.
- Audible speech quality; **offline** Hindi voice (the emulator downloaded
  the hi-IN voice on first use — offline phones must have it pre-installed).
- 15-day lock on a real clock (covered by automated tests with a fake clock).
- Performance on 2–4 GB RAM Android 9 devices: startup, camera, memory.
- Model latency/RAM (no real model yet).
- Screen reader (TalkBack) pass.

## 6. Commands
```powershell
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```
