# Database schema and migrations

The database is SQLite encrypted with SQLCipher (`sqflite_sqlcipher`). The key
is a random 256-bit value in Android Keystore (`flutter_secure_storage`).
Photos are stored inside the encrypted database. Android backup is off.

## How migrations work

`lib/data/app_database.dart`:

- `createV1()` — the v1 schema exactly as shipped. **Never edit it.**
- `upgrade(db, from, to)` — runs each step (`_v1ToV2`, …) in order.
- A new install runs `createV1()` and then every upgrade step, so new and
  upgraded phones always have the same schema.
- sqflite runs creation/upgrade inside **one transaction**: if any step
  fails, everything rolls back and the old data is untouched.
- There is no `onDowngrade`: installing an older app fails to open the
  database instead of deleting data.

To add version 3: bump `version`, write `_v2ToV3`, call it from `upgrade`,
add a migration test that builds a v2 database with data and checks it
after upgrading.

## Version 1 (16 Dec 2026)

`patients`, `wounds`, `photos`, `assessments` (one `photo_id` per assessment,
three fixed symptom columns).

## Version 2 (16 Dec 2026)

| Change | Why | Existing data |
|---|---|---|
| `patients.uuid` (unique) | Permanent internal identity | Generated for every patient |
| `patients.patient_number` → 6 digits | New ID format | New unique 6-digit ID assigned |
| `patients.legacy_patient_number` (unique) | Old 10-digit ID still opens records | Old ID copied here |
| `photos.byte_size` | Metadata | Filled from `length(jpeg)` |
| `assessment_photos` (assessment, photo, position 0–3, is_primary, analysed_by_model, quality_status) | Up to 4 photos per assessment | Each old photo linked at position 0, primary + analysed |
| `assessments.photo_id` | Now means "photo the model analysed" | Unchanged |
| `assessments.question_set_id`, `question_set_version`, `answers_json` | Versioned questions | Filled from the three old columns (`woundcare_symptoms` / `1.0.0-draft`) |
| `medications` | Medicine history per wound | New, empty |
| `doctor_notes` | Doctor opinions per wound | New, empty |
| `app_session` (single row) | 15-day inactivity lock | New, empty |

The three v1 answer columns are kept (they are `NOT NULL`) and still
written for those three question IDs; `answers_json` is authoritative.

## Deletion rules

- Trash = `deleted_at` set; restore clears it.
- Delete report forever: its `assessment_photos` and all its photos.
- Delete wound forever: reports, photo links, photos, medicines, notes.
- Delete all my data: patient and everything above, plus the session row.
- Photo ids are read **before** deleting parents (reports reference
  photos), then the photos are deleted — tested in `repository_test.dart`.

## Tested

`test/repository_test.dart` → "migration v1 → v2 keeps every record" builds
a real v1 file, upgrades it, and checks patients, legacy ID lookup, wounds,
answers, photo links, photo bytes and `PRAGMA foreign_key_check`.
SQLCipher encryption itself can only be checked on a device (see
`docs/TESTING_REPORT.md`).
