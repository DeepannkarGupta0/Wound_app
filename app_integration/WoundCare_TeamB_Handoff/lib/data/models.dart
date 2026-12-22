import 'dart:convert';

import '../core/l10n/app_language.dart';
import '../domain/body_region.dart';
import '../domain/risk_tier.dart';

DateTime _time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms! as int);
DateTime? _timeOrNull(Object? ms) => ms == null ? null : _time(ms);

class Patient {
  const Patient({
    required this.id,
    required this.uuid,
    required this.patientNumber,
    required this.name,
    required this.age,
    required this.village,
    required this.language,
    required this.createdAt,
    required this.updatedAt,
    this.legacyPatientNumber,
  });

  /// Internal database row id (never shown).
  final int id;

  /// Permanent internal identity (never shown, never changes).
  final String uuid;

  /// The 6-digit numeric Patient ID shown to users (a String: keeps leading zeros).
  final String patientNumber;

  /// Pre-v2 10-digit ID, still accepted when typed in. Null for new patients.
  final String? legacyPatientNumber;
  final String name;
  final int age;
  final String village;
  final AppLanguage language;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory Patient.fromRow(Map<String, Object?> row) => Patient(
    id: row['id']! as int,
    uuid: row['uuid']! as String,
    patientNumber: row['patient_number']! as String,
    legacyPatientNumber: row['legacy_patient_number'] as String?,
    name: row['name']! as String,
    age: row['age']! as int,
    village: row['village']! as String,
    language: AppLanguage.fromCode(row['language'] as String?),
    createdAt: _time(row['created_at']),
    updatedAt: _time(row['updated_at']),
  );

  Patient copyWith({String? name, int? age, String? village, AppLanguage? language}) => Patient(
    id: id,
    uuid: uuid,
    patientNumber: patientNumber,
    legacyPatientNumber: legacyPatientNumber,
    name: name ?? this.name,
    age: age ?? this.age,
    village: village ?? this.village,
    language: language ?? this.language,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}

/// One wound on the patient's body. A patient may have several, each with
/// its own photos, reports, medicines and doctor notes.
class Wound {
  const Wound({
    required this.id,
    required this.patientId,
    required this.region,
    required this.createdAt,
    this.deletedAt,
    this.latestTier,
    this.latestIsDemo = false,
    this.latestAt,
    this.assessmentCount = 0,
  });

  final int id;
  final int patientId;
  final BodyRegion region;
  final DateTime createdAt;
  final DateTime? deletedAt;

  /// Summary of the most recent assessment (null if none yet).
  final RiskTier? latestTier;

  /// True when [latestTier] came from the DEMO model (must be labelled DEMO).
  final bool latestIsDemo;
  final DateTime? latestAt;
  final int assessmentCount;

  BodySide get side => region.side;

  factory Wound.fromRow(Map<String, Object?> row) => Wound(
    id: row['id']! as int,
    patientId: row['patient_id']! as int,
    region: BodyRegion.fromKey(row['body_region']! as String),
    createdAt: _time(row['created_at']),
    deletedAt: _timeOrNull(row['deleted_at']),
    latestTier: row['latest_tier'] == null ? null : RiskTier.fromLevel(row['latest_tier']! as int),
    latestIsDemo: row['latest_is_demo'] == 1,
    latestAt: _timeOrNull(row['latest_at']),
    assessmentCount: (row['assessment_count'] as int?) ?? 0,
  );
}

/// One check of a wound: photos + answers + result.
class Assessment {
  const Assessment({
    required this.id,
    required this.woundId,
    required this.analysedPhotoId,
    required this.takenAt,
    required this.modelVersion,
    required this.isDemo,
    required this.questionSetVersion,
    required this.answers,
    required this.finalTier,
    required this.recommendedAction,
    this.region,
    this.deletedAt,
  });

  final int id;
  final int woundId;

  /// The photo the model actually analysed (also listed in its photos).
  final int analysedPhotoId;
  final DateTime takenAt;
  final String modelVersion;
  final bool isDemo;

  /// Question set version the answers belong to (e.g. "1.0.0-draft").
  final String questionSetVersion;

  /// Question ID → Yes (true) / No (false).
  final Map<String, bool> answers;
  final RiskTier finalTier;

  /// Language-independent key, e.g. 'tier_2_action'.
  final String recommendedAction;

  /// Body region of the wound (filled by queries that join the wounds table).
  final BodyRegion? region;
  final DateTime? deletedAt;

  factory Assessment.fromRow(Map<String, Object?> row) {
    final answersJson = row['answers_json'] as String?;
    return Assessment(
      id: row['id']! as int,
      woundId: row['wound_id']! as int,
      analysedPhotoId: row['photo_id']! as int,
      takenAt: _time(row['taken_at']),
      modelVersion: row['model_version']! as String,
      isDemo: row['model_is_demo'] == 1,
      questionSetVersion: (row['question_set_version'] as String?) ?? '',
      answers: answersJson == null
          ? const {}
          : (jsonDecode(answersJson) as Map<String, dynamic>).map((k, v) => MapEntry(k, v as bool)),
      finalTier: RiskTier.fromLevel(row['final_tier']! as int),
      recommendedAction: row['recommended_action']! as String,
      region: row['body_region'] == null ? null : BodyRegion.fromKey(row['body_region']! as String),
      deletedAt: _timeOrNull(row['deleted_at']),
    );
  }
}

/// One photo inside an assessment (position 0–3).
class AssessmentPhoto {
  const AssessmentPhoto({
    required this.photoId,
    required this.position,
    required this.isPrimary,
    required this.analysedByModel,
  });

  final int photoId;
  final int position;
  final bool isPrimary;
  final bool analysedByModel;

  factory AssessmentPhoto.fromRow(Map<String, Object?> row) => AssessmentPhoto(
    photoId: row['photo_id']! as int,
    position: row['position']! as int,
    isPrimary: row['is_primary'] == 1,
    analysedByModel: row['analysed_by_model'] == 1,
  );
}

/// Who typed a medical record into the app.
enum EnteredBy {
  patientOrCaregiver('patient_or_caregiver'),
  healthWorker('health_worker');

  const EnteredBy(this.key);
  final String key;
  static EnteredBy fromKey(String key) => values.firstWhere((e) => e.key == key);
}

enum MedicationStatus {
  active('active'),
  changed('changed'),
  stopped('stopped');

  const MedicationStatus(this.key);
  final String key;
  static MedicationStatus fromKey(String key) => values.firstWhere((e) => e.key == key);
}

/// A medicine entry typed in by the patient, caregiver or health worker.
/// The app never suggests or changes medicines.
class Medication {
  const Medication({
    required this.id,
    required this.woundId,
    required this.name,
    required this.startDate,
    required this.status,
    required this.enteredBy,
    this.instructions,
    this.endDate,
    this.notes,
  });

  final int id;
  final int woundId;
  final String name;
  final String? instructions;
  final DateTime startDate;
  final DateTime? endDate;
  final MedicationStatus status;
  final String? notes;
  final EnteredBy enteredBy;

  factory Medication.fromRow(Map<String, Object?> row) => Medication(
    id: row['id']! as int,
    woundId: row['wound_id']! as int,
    name: row['name']! as String,
    instructions: row['instructions'] as String?,
    startDate: _time(row['start_date']),
    endDate: _timeOrNull(row['end_date']),
    status: MedicationStatus.fromKey(row['status']! as String),
    notes: row['notes'] as String?,
    enteredBy: EnteredBy.fromKey(row['entered_by']! as String),
  );
}

/// A doctor / health-worker visit, typed in by a person — never generated.
class DoctorNote {
  const DoctorNote({
    required this.id,
    required this.woundId,
    required this.visitDate,
    required this.enteredBy,
    this.professionalName,
    this.observations,
    this.advice,
    this.followUpDate,
  });

  final int id;
  final int woundId;
  final DateTime visitDate;
  final String? professionalName;
  final String? observations;
  final String? advice;
  final DateTime? followUpDate;
  final EnteredBy enteredBy;

  factory DoctorNote.fromRow(Map<String, Object?> row) => DoctorNote(
    id: row['id']! as int,
    woundId: row['wound_id']! as int,
    visitDate: _time(row['visit_date']),
    professionalName: row['professional_name'] as String?,
    observations: row['observations'] as String?,
    advice: row['advice'] as String?,
    followUpDate: _timeOrNull(row['follow_up_date']),
    enteredBy: EnteredBy.fromKey(row['entered_by']! as String),
  );
}

class TrashItem {
  const TrashItem.wound(Wound this.wound) : assessment = null;
  const TrashItem.assessment(Assessment this.assessment) : wound = null;

  final Wound? wound;
  final Assessment? assessment;

  DateTime get deletedAt => (wound?.deletedAt ?? assessment?.deletedAt)!;
}
