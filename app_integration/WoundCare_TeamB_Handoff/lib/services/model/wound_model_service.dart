import 'dart:typed_data';

import '../../domain/risk_tier.dart';

/// What the AI pipeline returns for one analysis.
class ModelOutput {
  const ModelOutput({
    required this.detectionConfidence,
    required this.imageTier,
    required this.modelVersion,
    required this.isDemo,
    this.medicalFindings,
  });

  /// Stage 1 (detector) confidence that a wound was found, 0–1.
  final double detectionConfidence;

  /// Stage 2 (classifier) result mapped to a triage tier.
  /// The label → tier mapping comes from the model team's contract.
  final RiskTier imageTier;

  /// Model + preprocessing version, saved with every assessment.
  final String modelVersion;

  /// True for the stand-in DEMO model. Results must then be labelled DEMO.
  final bool isDemo;

  /// Internal medical/TWA findings (for doctors/history; not shown to patient).
  final Map<String, Object?>? medicalFindings;

  Map<String, Object> toJson() {
    final json = <String, Object>{
      'detection_confidence': detectionConfidence,
      'image_tier': imageTier.level,
      'model_version': modelVersion,
      'is_demo': isDemo,
    };
    final findings = medicalFindings;
    if (findings != null) json['medical_findings'] = findings;
    return json;
  }
}

/// THE MODEL INTEGRATION BOUNDARY.
///
/// The app talks to the AI only through this interface. A real model is
/// added by writing one class that implements it and changing one line in
/// `lib/main.dart`. Full guide: docs/MODEL_INTEGRATION.md.
///
/// Rules for implementers:
///  * Preprocessing (crop, resize, colour order, normalisation, tensor
///    layout) must follow the model team's written contract EXACTLY. Do not
///    guess any of it.
///  * [analyze] receives JPEG bytes exactly as the camera produced them.
///  * Release Stage 1 buffers before Stage 2 to limit peak memory.
abstract interface class WoundModelService {
  /// Below this detection confidence the app asks the user to retake.
  static const double minDetectionConfidence = 0.35;

  String get modelVersion;
  bool get isDemo;

  /// How many photos ONE analysis accepts. Today's contract: 1.
  /// The app sends at most this many (see AssessmentService).
  int get maxInputImages;

  /// [jpegImages].length is between 1 and [maxInputImages].
  Future<ModelOutput> analyze(List<Uint8List> jpegImages);
}
