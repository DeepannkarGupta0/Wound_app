import 'package:sqflite_sqlcipher/sqlite_api.dart';

import '../core/l10n/app_language.dart';
import '../domain/patient_id.dart';
import 'models.dart';

/// Reads and writes patient records. Screens never write SQL themselves.
class PatientRepository {
  PatientRepository(this._db);

  final Database _db;

  /// Registers a new patient with a fresh 6-digit Patient ID and a UUID.
  /// Only called after the patient has agreed to the consent screen.
  Future<Patient> register({
    required String name,
    required int age,
    required String village,
    required AppLanguage language,
  }) async {
    final number = await PatientId.generate(_numberExists);
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = await _db.insert('patients', {
      'uuid': PatientId.newUuid(),
      'patient_number': number,
      'name': name.trim(),
      'age': age,
      'village': village.trim(),
      'language': language.code,
      'consent_at': now,
      'created_at': now,
      'updated_at': now,
    });
    return (await _byId(id))!;
  }

  /// Looks up a patient on this phone by the ID they typed: the 6-digit ID,
  /// or a pre-v2 10-digit ID. Returns null for anything else.
  Future<Patient?> findByNumber(String typed) async {
    final String column;
    if (PatientId.isValid(typed)) {
      column = 'patient_number';
    } else if (PatientId.isLegacy(typed)) {
      column = 'legacy_patient_number';
    } else {
      return null;
    }
    final rows = await _db.query('patients', where: '$column = ?', whereArgs: [typed], limit: 1);
    return rows.isEmpty ? null : Patient.fromRow(rows.first);
  }

  Future<Patient?> findByUuid(String uuid) async {
    final rows = await _db.query('patients', where: 'uuid = ?', whereArgs: [uuid], limit: 1);
    return rows.isEmpty ? null : Patient.fromRow(rows.first);
  }

  Future<Patient> update(Patient patient) async {
    await _db.update(
      'patients',
      {
        'name': patient.name.trim(),
        'age': patient.age,
        'village': patient.village.trim(),
        'language': patient.language.code,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [patient.id],
    );
    return (await _byId(patient.id))!;
  }

  /// Permanently removes the patient with all wounds, reports, photos,
  /// medicines and doctor notes, and forgets them as the remembered patient.
  Future<void> deleteForever(Patient patient) async {
    await _db.transaction((txn) async {
      // Remember photo ids first (reports point at photos), delete the
      // patient (everything else follows via ON DELETE CASCADE), then the photos.
      final photoIds = (await txn.rawQuery(
        '''
        SELECT ap.photo_id FROM assessment_photos ap
        JOIN assessments a ON a.id = ap.assessment_id
        JOIN wounds w ON w.id = a.wound_id WHERE w.patient_id = ?''',
        [patient.id],
      )).map((r) => r['photo_id']).toSet();
      await txn.delete('patients', where: 'id = ?', whereArgs: [patient.id]);
      for (final id in photoIds) {
        await txn.delete('photos', where: 'id = ?', whereArgs: [id]);
      }
      await txn.delete('app_session', where: 'patient_uuid = ?', whereArgs: [patient.uuid]);
    });
  }

  Future<bool> _numberExists(String number) async =>
      (await _db.query('patients', columns: ['id'], where: 'patient_number = ?', whereArgs: [number])).isNotEmpty;

  Future<Patient?> _byId(int id) async {
    final rows = await _db.query('patients', where: 'id = ?', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : Patient.fromRow(rows.first);
  }
}
