import 'dart:typed_data';

import '../../domain/risk_tier.dart';
import 'wound_model_service.dart';

/// Stand-in used until the model team delivers the real models.
///
/// It does NOT look at the photo. It always returns Tier 1 so the rest of
/// the app (symptom rules, saving, history) can be built and tested.
/// Every result produced with it is marked DEMO on screen and in the database.
class DemoWoundModelService implements WoundModelService {
  const DemoWoundModelService({this.delay = const Duration(milliseconds: 600)});

  /// Small pause so the "checking" screen behaves like the real model will.
  final Duration delay;

  @override
  String get modelVersion => 'demo-0.2';

  @override
  bool get isDemo => true;

  @override
  int get maxInputImages => 1;

  @override
  Future<ModelOutput> analyze(List<Uint8List> jpegImages) async {
    if (jpegImages.isEmpty || jpegImages.length > maxInputImages) {
      throw ArgumentError('DEMO model accepts exactly $maxInputImages photo.');
    }
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return ModelOutput(detectionConfidence: 1.0, imageTier: RiskTier.healing, modelVersion: modelVersion, isDemo: true);
  }
}
