import 'package:sqflite_sqlcipher/sqlite_api.dart';

import 'models.dart';

/// Medication history and doctor opinions, always per wound.
///
/// These are records TYPED IN by people. The app never generates, suggests
/// or changes them. Older entries are never overwritten: a medicine change
/// is recorded by marking the old entry 'changed' or 'stopped' (with an end
/// date) and adding a new entry.
class CareRecordsRepository {
  CareRecordsRepository(this._db);

  final Database _db;

  Future<int> addMedication({
    required int woundId,
    required String name,
    required DateTime startDate,
    required EnteredBy enteredBy,
    String? instructions,
    DateTime? endDate,
    String? notes,
  }) {
    if (name.trim().isEmpty) throw ArgumentError('Medicine name is required.');
    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.insert('medications', {
      'wound_id': woundId,
      'name': name.trim(),
      'instructions': _clean(instructions),
      'start_date': startDate.millisecondsSinceEpoch,
      'end_date': endDate?.millisecondsSinceEpoch,
      'status': MedicationStatus.active.key,
      'notes': _clean(notes),
      'entered_by': enteredBy.key,
      'created_at': now,
      'updated_at': now,
    });
  }

  /// Marks an entry as changed or stopped. The entry itself is kept.
  Future<void> endMedication(int id, MedicationStatus status, DateTime endDate) {
    if (status == MedicationStatus.active) throw ArgumentError('Use changed or stopped.');
    return _db.update(
      'medications',
      {
        'status': status.key,
        'end_date': endDate.millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Newest first; nothing is ever filtered out.
  Future<List<Medication>> medicationsForWound(int woundId) async {
    final rows = await _db.query(
      'medications',
      where: 'wound_id = ?',
      whereArgs: [woundId],
      orderBy: 'start_date DESC, id DESC',
    );
    return rows.map(Medication.fromRow).toList();
  }

  Future<int> addDoctorNote({
    required int woundId,
    required DateTime visitDate,
    required EnteredBy enteredBy,
    String? professionalName,
    String? observations,
    String? advice,
    DateTime? followUpDate,
  }) {
    if (_clean(observations) == null && _clean(advice) == null) {
      throw ArgumentError('Write the observations or the advice.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    return _db.insert('doctor_notes', {
      'wound_id': woundId,
      'visit_date': visitDate.millisecondsSinceEpoch,
      'professional_name': _clean(professionalName),
      'observations': _clean(observations),
      'advice': _clean(advice),
      'follow_up_date': followUpDate?.millisecondsSinceEpoch,
      'entered_by': enteredBy.key,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<List<DoctorNote>> doctorNotesForWound(int woundId) async {
    final rows = await _db.query(
      'doctor_notes',
      where: 'wound_id = ?',
      whereArgs: [woundId],
      orderBy: 'visit_date DESC, id DESC',
    );
    return rows.map(DoctorNote.fromRow).toList();
  }

  static String? _clean(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
}
