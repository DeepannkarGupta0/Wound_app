import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart' as cipher;
import 'package:sqflite_sqlcipher/sqlite_api.dart';

import '../domain/patient_id.dart';

/// Opens the app's local SQLite database, creates it and migrates it.
///
/// On the phone the database is encrypted with SQLCipher. The password is a
/// random 256-bit key created on first launch and kept in Android Keystore
/// via flutter_secure_storage — it is never written anywhere else.
/// Photos are stored inside this encrypted database (table `photos`), so
/// they never appear in the phone's gallery or in public folders.
///
/// MIGRATIONS: a new install creates the v1 tables and then runs every
/// upgrade step, so new and upgraded phones always end with the same schema.
/// sqflite runs onCreate/onUpgrade inside ONE transaction: if any step
/// fails, everything is rolled back and the old data is untouched.
/// History of versions: docs/DATABASE_MIGRATIONS.md.
abstract final class AppDatabase {
  static const int version = 2;
  static const String fileName = 'woundcare.db';
  static const String _keyName = 'woundcare_db_key_v1';

  /// Question set that v1 assessments were answered with (same wording).
  static const legacyQuestionSetId = 'woundcare_symptoms';
  static const legacyQuestionSetVersion = '1.0.0-draft';

  /// Opens (or creates/upgrades) the encrypted database on the device.
  static Future<Database> openEncrypted() async {
    const storage = FlutterSecureStorage();
    var key = await storage.read(key: _keyName);
    if (key == null) {
      final rng = Random.secure();
      key = base64Encode(List<int>.generate(32, (_) => rng.nextInt(256)));
      await storage.write(key: _keyName, value: key);
    }
    final dir = await cipher.getDatabasesPath();
    return cipher.openDatabase(
      p.join(dir, fileName),
      password: key,
      version: version,
      onConfigure: configure,
      onCreate: createSchema,
      onUpgrade: upgrade,
      // No onDowngrade: opening with an older app version fails instead of
      // deleting data.
    );
  }

  /// Turns on foreign-key checks (off by default in SQLite).
  static Future<void> configure(Database db) => db.execute('PRAGMA foreign_keys = ON');

  /// New install: build v1, then apply every upgrade step.
  static Future<void> createSchema(Database db, int targetVersion) async {
    await createV1(db);
    await upgrade(db, 1, targetVersion);
  }

  static Future<void> upgrade(Database db, int from, int to) async {
    if (from < 2 && to >= 2) await _v1ToV2(db);
  }

  // ---------------------------------------------------------------------
  // Version 1 (16 Dec 2026). Kept exactly as shipped — never edit it;
  // add a new upgrade step instead.
  // ---------------------------------------------------------------------
  static Future<void> createV1(Database db) async {
    final batch = db.batch()
      ..execute('''
        CREATE TABLE patients (
          id             INTEGER PRIMARY KEY AUTOINCREMENT,
          patient_number TEXT    NOT NULL UNIQUE,
          name           TEXT    NOT NULL,
          age            INTEGER NOT NULL,
          village        TEXT    NOT NULL,
          language       TEXT    NOT NULL,
          consent_at     INTEGER NOT NULL,
          created_at     INTEGER NOT NULL,
          updated_at     INTEGER NOT NULL,
          sync_status    TEXT    NOT NULL DEFAULT 'local_only'
        )''')
      ..execute('''
        CREATE TABLE wounds (
          id          INTEGER PRIMARY KEY AUTOINCREMENT,
          patient_id  INTEGER NOT NULL REFERENCES patients(id) ON DELETE CASCADE,
          body_region TEXT    NOT NULL,
          body_side   TEXT    NOT NULL,
          status      TEXT    NOT NULL DEFAULT 'active',
          created_at  INTEGER NOT NULL,
          updated_at  INTEGER NOT NULL,
          deleted_at  INTEGER,
          sync_status TEXT    NOT NULL DEFAULT 'local_only'
        )''')
      ..execute('''
        CREATE TABLE photos (
          id         INTEGER PRIMARY KEY AUTOINCREMENT,
          jpeg       BLOB    NOT NULL,
          created_at INTEGER NOT NULL
        )''')
      ..execute('''
        CREATE TABLE assessments (
          id                 INTEGER PRIMARY KEY AUTOINCREMENT,
          wound_id           INTEGER NOT NULL REFERENCES wounds(id) ON DELETE CASCADE,
          photo_id           INTEGER NOT NULL REFERENCES photos(id),
          taken_at           INTEGER NOT NULL,
          quality_status     TEXT    NOT NULL,
          model_version      TEXT    NOT NULL,
          model_is_demo      INTEGER NOT NULL,
          model_result       TEXT    NOT NULL,
          heat_or_swelling   INTEGER NOT NULL,
          pus_odour_fever    INTEGER NOT NULL,
          diabetes_numbness  INTEGER NOT NULL,
          final_tier         INTEGER NOT NULL,
          recommended_action TEXT    NOT NULL,
          updated_at         INTEGER NOT NULL,
          deleted_at         INTEGER,
          sync_status        TEXT    NOT NULL DEFAULT 'local_only'
        )''')
      ..execute('CREATE INDEX idx_wounds_patient ON wounds(patient_id)')
      ..execute('CREATE INDEX idx_assessments_wound ON assessments(wound_id, taken_at)');
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------
  // Version 2: 6-digit IDs + UUID, up to 4 photos per assessment,
  // versioned answers, medication history, doctor notes, session lock.
  // ---------------------------------------------------------------------
  static Future<void> _v1ToV2(Database db) async {
    // 1. Patients: internal UUID + new 6-digit ID; keep the old 10-digit ID
    //    so patients who wrote it down can still open their records.
    await db.execute('ALTER TABLE patients ADD COLUMN uuid TEXT');
    await db.execute('ALTER TABLE patients ADD COLUMN legacy_patient_number TEXT');
    final patients = await db.query('patients', columns: ['id', 'patient_number']);
    final used = <String>{};
    for (final row in patients) {
      final oldNumber = row['patient_number']! as String;
      final newNumber = await PatientId.generate((id) async => used.contains(id));
      used.add(newNumber);
      await db.update(
        'patients',
        {'uuid': PatientId.newUuid(), 'patient_number': newNumber, 'legacy_patient_number': oldNumber},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
    await db.execute('CREATE UNIQUE INDEX idx_patients_uuid ON patients(uuid)');
    await db.execute('CREATE UNIQUE INDEX idx_patients_legacy ON patients(legacy_patient_number)');

    // 2. Photo metadata.
    await db.execute('ALTER TABLE photos ADD COLUMN byte_size INTEGER');
    await db.execute('UPDATE photos SET byte_size = length(jpeg)');

    // 3. Up to four photos per assessment. assessments.photo_id stays and
    //    now means "the photo the model analysed"; every photo (including
    //    that one) is listed in assessment_photos, in order.
    await db.execute('''
      CREATE TABLE assessment_photos (
        id                INTEGER PRIMARY KEY AUTOINCREMENT,
        assessment_id     INTEGER NOT NULL REFERENCES assessments(id) ON DELETE CASCADE,
        photo_id          INTEGER NOT NULL REFERENCES photos(id),
        position          INTEGER NOT NULL CHECK (position BETWEEN 0 AND 3),
        is_primary        INTEGER NOT NULL DEFAULT 0,
        analysed_by_model INTEGER NOT NULL DEFAULT 0,
        quality_status    TEXT    NOT NULL,
        UNIQUE (assessment_id, position)
      )''');
    await db.execute('''
      INSERT INTO assessment_photos
        (assessment_id, photo_id, position, is_primary, analysed_by_model, quality_status)
      SELECT id, photo_id, 0, 1, 1, quality_status FROM assessments''');
    await db.execute('CREATE INDEX idx_assessment_photos ON assessment_photos(assessment_id, position)');

    // 4. Versioned answers. The three v1 columns stay (NOT NULL in v1) and
    //    are still filled for these three question IDs; answers_json is the
    //    authoritative record from v2 onwards.
    await db.execute('ALTER TABLE assessments ADD COLUMN question_set_id TEXT');
    await db.execute('ALTER TABLE assessments ADD COLUMN question_set_version TEXT');
    await db.execute('ALTER TABLE assessments ADD COLUMN answers_json TEXT');
    final old = await db.query(
      'assessments',
      columns: ['id', 'heat_or_swelling', 'pus_odour_fever', 'diabetes_numbness'],
    );
    for (final row in old) {
      await db.update(
        'assessments',
        {
          'question_set_id': legacyQuestionSetId,
          'question_set_version': legacyQuestionSetVersion,
          'answers_json': jsonEncode({
            'heat_or_swelling': row['heat_or_swelling'] == 1,
            'pus_odour_fever': row['pus_odour_fever'] == 1,
            'diabetes_or_numbness': row['diabetes_numbness'] == 1,
          }),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }

    // 5. Medication history and doctor opinions — user-entered, per wound.
    //    Old entries are never overwritten: a change is recorded by marking
    //    the old entry 'changed'/'stopped' and adding a new one.
    await db.execute('''
      CREATE TABLE medications (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        wound_id     INTEGER NOT NULL REFERENCES wounds(id) ON DELETE CASCADE,
        name         TEXT    NOT NULL,
        instructions TEXT,
        start_date   INTEGER NOT NULL,
        end_date     INTEGER,
        status       TEXT    NOT NULL DEFAULT 'active'
                     CHECK (status IN ('active', 'changed', 'stopped')),
        notes        TEXT,
        entered_by   TEXT    NOT NULL,
        created_at   INTEGER NOT NULL,
        updated_at   INTEGER NOT NULL,
        sync_status  TEXT    NOT NULL DEFAULT 'local_only'
      )''');
    await db.execute('''
      CREATE TABLE doctor_notes (
        id                INTEGER PRIMARY KEY AUTOINCREMENT,
        wound_id          INTEGER NOT NULL REFERENCES wounds(id) ON DELETE CASCADE,
        visit_date        INTEGER NOT NULL,
        professional_name TEXT,
        observations      TEXT,
        advice            TEXT,
        follow_up_date    INTEGER,
        entered_by        TEXT    NOT NULL,
        created_at        INTEGER NOT NULL,
        updated_at        INTEGER NOT NULL,
        sync_status       TEXT    NOT NULL DEFAULT 'local_only'
      )''');
    await db.execute('CREATE INDEX idx_medications_wound ON medications(wound_id, start_date)');
    await db.execute('CREATE INDEX idx_doctor_notes_wound ON doctor_notes(wound_id, visit_date)');

    // 6. The remembered patient for the 15-day inactivity lock (one row).
    await db.execute('''
      CREATE TABLE app_session (
        id             INTEGER PRIMARY KEY CHECK (id = 1),
        patient_uuid   TEXT    NOT NULL,
        last_active_at INTEGER NOT NULL
      )''');
  }
}
