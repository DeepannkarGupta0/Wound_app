import 'dart:typed_data';

import '../data/wound_repository.dart';
import '../domain/body_region.dart';
import '../domain/image_quality.dart';
import '../domain/safety_rules.dart';
import '../features/assessment/data/questions/question_set.dart';
import 'model/wound_model_service.dart';

/// A photo taken during the check, with its own quality result.
class CapturedPhoto {
  const CapturedPhoto({required this.jpeg, required this.quality});
  final Uint8List jpeg;
  final QualityReport quality;
}

/// Outcome of checking one wound.
sealed class AssessmentOutcome {
  const AssessmentOutcome();
}

/// The detector was not confident it saw a wound — ask for a new photo.
class NeedsRetake extends AssessmentOutcome {
  const NeedsRetake();
}

/// The assessment was saved; show its result.
class Saved extends AssessmentOutcome {
  const Saved(this.assessmentId);
  final int assessmentId;
}

/// DEMO = stand-in model, development/testing only, every result labelled
/// DEMO and no photo analysed. CLINICAL = a real model is connected.
enum AssessmentMode { demo, clinical }

/// Thrown when a clinical assessment would run with questions that are not
/// doctor-approved. Nothing is analysed or saved.
class ClinicalUseBlocked implements Exception {
  const ClinicalUseBlocked(this.reason);
  final String reason;
  @override
  String toString() => 'Clinical assessment blocked: $reason';
}

/// Runs the full check, in the order fixed by the project specification:
///
///   photos (each quality-checked) → choose model input → AI model
///   → safety rules (symptoms can only raise the tier) → save.
///
/// MULTI-PHOTO STRATEGY: up to four photos are SAVED. The current model
/// contract accepts one image, so only the photo the user marked as primary
/// is analysed, and that is recorded and shown ("Photo N was checked").
/// When a model accepts more images ([WoundModelService.maxInputImages]),
/// [modelInputIndices] is the single place to change.
class AssessmentService {
  AssessmentService(this._model, this._wounds);

  /// Development/testing override: when built with
  /// `--dart-define=ALLOW_DRAFT_CLINICAL=true`, a real model may run with the
  /// draft question set (clearly labelled as draft testing in the UI).
  /// Default builds stay blocked until doctors approve the question file.
  static const bool allowDraftClinical = bool.fromEnvironment('ALLOW_DRAFT_CLINICAL');

  final WoundModelService _model;
  final WoundRepository _wounds;

  AssessmentMode get mode => _model.isDemo ? AssessmentMode.demo : AssessmentMode.clinical;

  /// A clinical check needs a doctor-approved question set. DEMO checks may
  /// use draft questions (they are labelled DEMO and never analyse photos).
  /// The explicit development override above is off in release builds.
  bool canRunWith(QuestionSet set) =>
      mode == AssessmentMode.demo || set.isDoctorApproved || allowDraftClinical;

  /// Which photos are sent to the model: all photos (primary first), up to
  /// what the model accepts. The DEMO model accepts only 1 (the primary one).
  List<int> modelInputIndices(int photoCount, int primaryIndex) {
    if (_model.maxInputImages < 1) throw StateError('Model accepts no images.');
    final indices = <int>[primaryIndex];
    for (var i = 0; i < photoCount && indices.length < _model.maxInputImages; i++) {
      if (i != primaryIndex) indices.add(i);
    }
    return indices;
  }

  Future<AssessmentOutcome> run({
    required int patientId,
    required List<CapturedPhoto> photos,
    required int primaryIndex,
    required QuestionSet questionSet,
    required Map<String, bool> answers,
    int? woundId,
    BodyRegion? newRegion,
  }) async {
    if (photos.isEmpty || photos.length > WoundRepository.maxPhotosPerAssessment) {
      throw ArgumentError('Take between 1 and ${WoundRepository.maxPhotosPerAssessment} photos.');
    }
    if (photos.any((p) => !p.quality.passed)) {
      throw ArgumentError('Every photo must pass the quality check before it is saved.');
    }
    if (primaryIndex < 0 || primaryIndex >= photos.length) throw RangeError.index(primaryIndex, photos);
    // Enforced here (not only in the UI), before any model call or save.
    if (!canRunWith(questionSet)) {
      throw ClinicalUseBlocked(
        'question set ${questionSet.id} ${questionSet.version} is "${questionSet.status.key}", not doctor-approved',
      );
    }

    final inputs = modelInputIndices(photos.length, primaryIndex);
    final output = await _model.analyze([for (final i in inputs) photos[i].jpeg]);
    if (output.detectionConfidence < WoundModelService.minDetectionConfidence) {
      return const NeedsRetake();
    }

    final decision = SafetyRules.decide(
      imageTier: output.imageTier,
      answers: answers,
      requiredQuestionIds: questionSet.questions.where((q) => q.required).map((q) => q.id),
    );
    final id = await _wounds.saveAssessment(
      woundId: woundId,
      patientId: patientId,
      newRegion: newRegion,
      photos: [for (final p in photos) PhotoToSave(jpeg: p.jpeg, qualityStatus: p.quality.statusKey)],
      primaryIndex: primaryIndex,
      // The DEMO model does not look at photos, so no photo is recorded as
      // analysed — nothing may imply the photo was medically examined.
      analysedIndex: output.isDemo ? null : inputs.first,
      analysedIndices: output.isDemo ? null : inputs,
      model: output,
      questionSetId: questionSet.id,
      questionSetVersion: questionSet.version,
      answers: answers,
      decision: decision,
    );
    return Saved(id);
  }
}
