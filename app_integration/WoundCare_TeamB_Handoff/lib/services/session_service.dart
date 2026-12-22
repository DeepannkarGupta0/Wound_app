import 'package:sqflite_sqlcipher/sqlite_api.dart';

import '../data/models.dart';
import '../data/patient_repository.dart';
import '../domain/patient_id.dart';

/// What the app should show when it starts or comes back to the foreground.
sealed class SessionState {
  const SessionState();
}

/// No remembered patient → Welcome screen.
class NoSession extends SessionState {
  const NoSession();
}

/// Remembered patient, recently active → straight to Home.
class ActiveSession extends SessionState {
  const ActiveSession(this.patient);
  final Patient patient;
}

/// Remembered patient, but 15+ days without use → ask for the Patient ID.
/// Holds only the UUID: nothing about the patient is shown while locked.
class LockedSession extends SessionState {
  const LockedSession(this.patientUuid);
  final String patientUuid;
}

/// Remembers which patient is using the app and applies the inactivity lock.
///
/// "Last active" is only updated by foreground events (opening the app,
/// returning to it, leaving it, saving data) — never by timers or
/// background work — so a session can't stay alive forever on its own.
///
/// ⚠ The Patient ID check is NOT strong authentication: anyone who knows or
/// guesses a 6-digit ID can pass it. It keeps casual users out of an
/// unattended phone; it does not replace the phone's own screen lock.
class SessionService {
  SessionService(this._db, this._patients, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final Database _db;
  final PatientRepository _patients;
  final DateTime Function() _clock;

  static const lockAfter = Duration(days: 15);

  static bool isExpired(DateTime lastActive, DateTime now) => now.difference(lastActive) >= lockAfter;

  /// Decides the starting screen, and refreshes "last active" when the
  /// session is still valid.
  Future<SessionState> resolve() async {
    final rows = await _db.query('app_session', where: 'id = 1');
    if (rows.isEmpty) return const NoSession();
    final uuid = rows.first['patient_uuid']! as String;
    final lastActive = DateTime.fromMillisecondsSinceEpoch(rows.first['last_active_at']! as int);

    final patient = await _patients.findByUuid(uuid);
    if (patient == null) {
      await clear(); // patient was deleted
      return const NoSession();
    }
    if (isExpired(lastActive, _clock())) return LockedSession(uuid);
    await touch();
    return ActiveSession(patient);
  }

  /// Remembers [patient] as the active patient, starting the 15-day clock.
  Future<void> activate(Patient patient) => _db.insert('app_session', {
    'id': 1,
    'patient_uuid': patient.uuid,
    'last_active_at': _clock().millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Records activity now (only if a session exists).
  Future<void> touch() =>
      _db.update('app_session', {'last_active_at': _clock().millisecondsSinceEpoch}, where: 'id = 1');

  /// Unlocks a locked session if [typedId] belongs to the remembered patient.
  /// A wrong ID returns null and reveals nothing about any patient.
  Future<Patient?> unlock(String patientUuid, String typedId) async {
    final patient = await _patients.findByUuid(patientUuid);
    if (patient == null) return null;
    final id = PatientId.normalise(typedId);
    final matches = id == patient.patientNumber || (id.isNotEmpty && id == patient.legacyPatientNumber);
    if (!matches) return null;
    await activate(patient);
    return patient;
  }

  /// Forgets the remembered patient ("Switch patient").
  Future<void> clear() => _db.delete('app_session', where: 'id = 1');
}
