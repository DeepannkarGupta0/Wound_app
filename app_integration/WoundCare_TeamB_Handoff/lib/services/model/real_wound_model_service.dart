import 'package:flutter/services.dart';

import '../../domain/risk_tier.dart';
import 'twa_rules.dart';
import 'wound_model_service.dart';

/// Real on-device model service: Kotlin ONNX Runtime pipeline in
/// `android/.../WoundOnnxEngine.kt` called over the `woundcare/onnx_model`
/// MethodChannel.
///
/// Models bundled in `assets/models/` (fully offline):
///  * wound_type_gate_v1.onnx  (224x224, MobileNetV3-Large, 10 wound types, float16)
///  * wound_binseg_v1.onnx     (256x256, binary wound mask)
///  * twa_attrs_v1.onnx        (224x224, EfficientNet-B0, 6 TWA attributes, float16)
///  * twa_attrs_v1_b1.onnx     (224x224, EfficientNet-B1, averaged with twa_attrs_v1, float16)
///  * twa_tissue_seg_v1.onnx   (384x384, 4 tissue classes)
///
/// All captured photos (up to 4) are sent to the engine and combined.
/// The engine returns raw probabilities; [TwaRules] maps them to the internal
/// triage tier and saves medical findings in `model_result` JSON.
class RealWoundModelService implements WoundModelService {
  RealWoundModelService({MethodChannel? channel}) : _channel = channel ?? const MethodChannel('woundcare/onnx_model');

  final MethodChannel _channel;

  static const String version = 'twa-onnx-v1.2+groupedgate20261223+2label';

  @override
  String get modelVersion => version;

  @override
  bool get isDemo => false;

  @override
  int get maxInputImages => 4;

  @override
  Future<ModelOutput> analyze(List<Uint8List> jpegImages) async {
    if (jpegImages.isEmpty || jpegImages.length > maxInputImages) {
      throw ArgumentError('The model accepts 1 to $maxInputImages photos.');
    }
    final raw = await _channel.invokeMethod<Map<Object?, Object?>>('analyze', {
      'images': jpegImages,
      // Flip TTA is used for a single photo; skipped for multi-photo checks to
      // keep analysis fast and the phone cool.
      'tta': jpegImages.length == 1,
    });
    if (raw == null) throw StateError('ONNX engine returned no result.');
    final findings = TwaRules.combine(raw);
    final decision = TwaRules.decide(findings);
    return ModelOutput(
      detectionConfidence: findings.detectionConfidence,
      imageTier: decision.imageTier,
      modelVersion: modelVersion,
      isDemo: false,
      medicalFindings: {
        ...findings.toJson(),
        'internal_rule_bucket': decision.internalBucket,
        'image_patient_label': decision.imageTier == RiskTier.urgent ? 'Not Recovering' : 'Recovering',
        'remark': decision.remark,
        'reasons': decision.reasons,
      },
    );
  }
}
