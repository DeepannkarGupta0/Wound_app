import '../../domain/body_region.dart';
import '../../services/assessment_service.dart';

/// Which wound this check is for: an existing wound, or a new one.
class AssessmentTarget {
  const AssessmentTarget.existing(int this.woundId, this.region);
  const AssessmentTarget.newWound(this.region) : woundId = null;

  /// Null for a new wound (created when the check is saved).
  final int? woundId;
  final BodyRegion region;
}

/// Everything collected so far while checking a wound, passed from one
/// step to the next: which wound → photos → questions → result.
class AssessmentDraft {
  const AssessmentDraft({
    required this.target,
    required this.photos,
    required this.primaryIndex,
    required this.onFinished,
    required this.onRetake,
  });

  final AssessmentTarget target;

  /// 1–4 photos, kept in memory only (never written to a public folder).
  final List<CapturedPhoto> photos;

  /// The photo the user marked as main photo (the one the model analyses).
  final int primaryIndex;

  final void Function() onFinished;

  final void Function() onRetake;
}
