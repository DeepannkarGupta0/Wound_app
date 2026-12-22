import 'dart:convert';
import 'dart:typed_data';

import 'package:sqflite_sqlcipher/sqlite_api.dart';

import '../domain/body_region.dart';
import '../domain/safety_rules.dart';
import '../services/model/wound_model_service.dart';
import 'models.dart';

class PhotoToSave {
  const PhotoToSave({required this.jpeg, required this.qualityStatus});
  final Uint8List jpeg;
  final String qualityStatus;
}

/// Reads and writes wounds, assessments, photos and the trash bin.
///
/// "Move to trash" only sets `deleted_at`, so it can be undone.
/// "Delete forever" really removes the rows and the photos.
class WoundRepository {
  WoundRepository(this._db);

  final Database _db;

  static const maxPhotosPerAssessment = 4;

  static const _woundSummarySql = '''
    SELECT w.*,
      (SELECT a.final_tier FROM assessments a
        WHERE a.wound_id = w.id AND a.deleted_at IS NULL
        ORDER BY a.taken_at DESC LIMIT 1) AS latest_tier,
      (SELECT a.model_is_demo FROM assessments a
        WHERE a.wound_id = w.id AND a.deleted_at IS NULL
        ORDER BY a.taken_at DESC LIMIT 1) AS latest_is_demo,
      (SELECT MAX(a.taken_at) FROM assessments a
        WHERE a.wound_id = w.id AND a.deleted_at IS NULL) AS latest_at,
      (SELECT COUNT(*) FROM assessments a
        WHERE a.wound_id = w.id AND a.deleted_at IS NULL) AS assessment_count
    FROM wounds w''';

  /// The patient's wounds that are not in the trash, newest activity first.
  Future<List<Wound>> activeWounds(int patientId) async {
    final rows = await _db.rawQuery(
      '''
      $_woundSummarySql
      WHERE w.patient_id = ? AND w.deleted_at IS NULL
      ORDER BY COALESCE(latest_at, w.created_at) DESC''',
      [patientId],
    );
    return rows.map(Wound.fromRow).toList();
  }

  Future<Wound?> woundById(int woundId) async {
    final rows = await _db.rawQuery('$_woundSummarySql WHERE w.id = ?', [woundId]);
    return rows.isEmpty ? null : Wound.fromRow(rows.first);
  }

  /// Saves all photos and the assessment in ONE transaction, so a report is
  /// never saved with missing photos (or photos without a report).
  ///
  /// Give either [woundId] (existing wound) or [patientId] + [newRegion]
  /// (a new wound is created in the same transaction).
  /// [analysedIndex] is the main photo the model looked at — null for DEMO
  /// results, where no photo is analysed; [primaryIndex] is the one the user
  /// marked as main photo. [analysedIndices] lists every photo the model
  /// actually looked at (defaults to [analysedIndex]).
  /// `assessments.photo_id` stores the analysed photo, or the main photo when
  /// none was analysed (the column is NOT NULL).
  Future<int> saveAssessment({
    int? woundId,
    int? patientId,
    BodyRegion? newRegion,
    required List<PhotoToSave> photos,
    required int primaryIndex,
    required int? analysedIndex,
    List<int>? analysedIndices,
    required ModelOutput model,
    required String questionSetId,
    required String questionSetVersion,
    required Map<String, bool> answers,
    required TriageDecision decision,
  }) {
    if (photos.isEmpty || photos.length > maxPhotosPerAssessment) {
      throw ArgumentError('An assessment needs 1–$maxPhotosPerAssessment photos.');
    }
    if (woundId == null && (patientId == null || newRegion == null)) {
      throw ArgumentError('Give woundId, or patientId and newRegion.');
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final analysedPositions = (analysedIndices ?? [?analysedIndex]).toSet();
    final sortedAnalysedPositions = analysedPositions.toList()..sort();
    return _db.transaction((txn) async {
      woundId ??= await txn.insert('wounds', {
        'patient_id': patientId,
        'body_region': newRegion!.key,
        'body_side': newRegion.side.key,
        'created_at': now,
        'updated_at': now,
      });

      final photoIds = <int>[];
      for (final photo in photos) {
        photoIds.add(
          await txn.insert('photos', {'jpeg': photo.jpeg, 'byte_size': photo.jpeg.length, 'created_at': now}),
        );
      }

      final id = await txn.insert('assessments', {
        'wound_id': woundId,
        'photo_id': photoIds[analysedIndex ?? primaryIndex],
        'taken_at': now,
        'quality_status': photos[analysedIndex ?? primaryIndex].qualityStatus,
        'model_version': model.modelVersion,
        'model_is_demo': model.isDemo ? 1 : 0,
        'model_result': jsonEncode({
          ...model.toJson(),
          'analysed_photo_position': analysedIndex,
          'analysed_photo_positions': sortedAnalysedPositions,
          'photos_analysed': analysedPositions.isNotEmpty,
          'symptom_override': decision.symptomOverride,
        }),
        'question_set_id': questionSetId,
        'question_set_version': questionSetVersion,
        'answers_json': jsonEncode(answers),
        // v1 columns (NOT NULL). answers_json is authoritative.
        'heat_or_swelling': answers['heat_or_swelling'] == true ? 1 : 0,
        'pus_odour_fever': answers['pus_odour_fever'] == true ? 1 : 0,
        'diabetes_numbness': answers['diabetes_or_numbness'] == true ? 1 : 0,
        'final_tier': decision.finalTier.level,
        'recommended_action': decision.finalTier.actionKey,
        'updated_at': now,
      });

      for (var i = 0; i < photos.length; i++) {
        await txn.insert('assessment_photos', {
          'assessment_id': id,
          'photo_id': photoIds[i],
          'position': i,
          'is_primary': i == primaryIndex ? 1 : 0,
          'analysed_by_model': analysedPositions.contains(i) ? 1 : 0,
          'quality_status': photos[i].qualityStatus,
        });
      }
      await txn.update('wounds', {'updated_at': now}, where: 'id = ?', whereArgs: [woundId]);
      return id;
    });
  }

  static const _assessmentSelect = '''
    SELECT a.*, w.body_region FROM assessments a
    JOIN wounds w ON w.id = a.wound_id''';

  Future<Assessment?> assessmentById(int id) async {
    final rows = await _db.rawQuery('$_assessmentSelect WHERE a.id = ?', [id]);
    return rows.isEmpty ? null : Assessment.fromRow(rows.first);
  }

  Future<List<AssessmentPhoto>> assessmentPhotos(int assessmentId) async {
    final rows = await _db.query(
      'assessment_photos',
      where: 'assessment_id = ?',
      whereArgs: [assessmentId],
      orderBy: 'position',
    );
    return rows.map(AssessmentPhoto.fromRow).toList();
  }

  /// A wound's reports, oldest first (chronological timeline).
  Future<List<Assessment>> assessmentsForWound(int woundId) async {
    final rows = await _db.rawQuery(
      '''
      $_assessmentSelect
      WHERE a.wound_id = ? AND a.deleted_at IS NULL
      ORDER BY a.taken_at ASC, a.id ASC''',
      [woundId],
    );
    return rows.map(Assessment.fromRow).toList();
  }

  Future<List<Assessment>> recentAssessments(int patientId, {int limit = 5}) async {
    final rows = await _db.rawQuery(
      '''
      $_assessmentSelect
      WHERE w.patient_id = ? AND a.deleted_at IS NULL AND w.deleted_at IS NULL
      ORDER BY a.taken_at DESC, a.id DESC LIMIT ?''',
      [patientId, limit],
    );
    return rows.map(Assessment.fromRow).toList();
  }

  /// Photo bytes, loaded only when a photo is actually shown.
  Future<Uint8List?> photo(int photoId) async {
    final rows = await _db.query('photos', columns: ['jpeg'], where: 'id = ?', whereArgs: [photoId]);
    return rows.isEmpty ? null : rows.first['jpeg'] as Uint8List;
  }

  Future<void> moveWoundToTrash(int woundId) => _setDeleted('wounds', woundId, DateTime.now());
  Future<void> moveAssessmentToTrash(int id) => _setDeleted('assessments', id, DateTime.now());
  Future<void> restoreWound(int woundId) => _setDeleted('wounds', woundId, null);
  Future<void> restoreAssessment(int id) => _setDeleted('assessments', id, null);

  /// Everything in the patient's trash bin, most recently deleted first.
  /// A report inside a trashed wound is not listed separately — restoring
  /// the wound brings its reports, medicines and doctor notes back with it.
  Future<List<TrashItem>> trash(int patientId) async {
    final wounds = (await _db.rawQuery(
      '''
      $_woundSummarySql
      WHERE w.patient_id = ? AND w.deleted_at IS NOT NULL''',
      [patientId],
    )).map(Wound.fromRow);
    final reports = (await _db.rawQuery(
      '''
      $_assessmentSelect
      WHERE w.patient_id = ? AND a.deleted_at IS NOT NULL AND w.deleted_at IS NULL''',
      [patientId],
    )).map(Assessment.fromRow);
    return [...wounds.map(TrashItem.wound), ...reports.map(TrashItem.assessment)]
      ..sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
  }

  /// Permanently deletes a wound with all its reports, photos, medicines
  /// and doctor notes.
  Future<void> deleteWoundForever(int woundId) => _db.transaction((txn) async {
    // Order matters: reports point at photos. Remember the photo ids,
    // delete the wound (reports, links, medicines and notes cascade),
    // then delete the photos.
    final photoIds = (await txn.rawQuery(
      '''
          SELECT ap.photo_id FROM assessment_photos ap
          JOIN assessments a ON a.id = ap.assessment_id WHERE a.wound_id = ?''',
      [woundId],
    )).map((r) => r['photo_id']).toSet();
    await txn.delete('wounds', where: 'id = ?', whereArgs: [woundId]);
    for (final id in photoIds) {
      await txn.delete('photos', where: 'id = ?', whereArgs: [id]);
    }
  });

  /// Permanently deletes one report and all its photos.
  Future<void> deleteAssessmentForever(int id) => _db.transaction((txn) async {
    final photoIds = (await txn.query(
      'assessment_photos',
      columns: ['photo_id'],
      where: 'assessment_id = ?',
      whereArgs: [id],
    )).map((r) => r['photo_id']).toSet();
    await txn.delete('assessments', where: 'id = ?', whereArgs: [id]);
    for (final photoId in photoIds) {
      await txn.delete('photos', where: 'id = ?', whereArgs: [photoId]);
    }
  });

  Future<void> _setDeleted(String table, int id, DateTime? at) => _db.update(
    table,
    {'deleted_at': at?.millisecondsSinceEpoch, 'updated_at': DateTime.now().millisecondsSinceEpoch},
    where: 'id = ?',
    whereArgs: [id],
  );
}
