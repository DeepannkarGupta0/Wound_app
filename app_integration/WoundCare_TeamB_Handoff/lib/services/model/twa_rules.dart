import '../../domain/risk_tier.dart';

double _round(double v, [int digits = 3]) => double.parse(v.toStringAsFixed(digits));

/// Raw TWA findings combined across the captured photos (1–4).
///
/// These are internal medical values for the doctor/health-worker record.
/// The patient only sees [RiskTier] mapped to Recovering / Not Recovering.
class TwaFindings {
  const TwaFindings({
    required this.gateLabel,
    required this.gateScope,
    required this.gateConfidence,
    required this.detectionConfidence,
    required this.woundDetected,
    required this.woundAreaPercent,
    required this.tissuePct,
    required this.attributeLabels,
    required this.attributeConfidence,
    required this.photosAnalysed,
  });

  final String gateLabel;
  final String gateScope;
  final double gateConfidence;
  final double detectionConfidence;
  final bool woundDetected;
  final double woundAreaPercent;
  final Map<String, double> tissuePct;
  final Map<String, String> attributeLabels;
  final Map<String, double> attributeConfidence;
  final int photosAnalysed;

  Map<String, Object?> toJson() => {
    'wound_type_gate': {'label': gateLabel, 'scope': gateScope, 'confidence': _round(gateConfidence)},
    'detection_confidence': _round(detectionConfidence),
    'wound_region': {'wound_detected': woundDetected, 'wound_area_percent': _round(woundAreaPercent)},
    'wound_bed_tissue_pct': {for (final e in tissuePct.entries) e.key: _round(e.value, 1)},
    'attributes': {
      for (final e in attributeLabels.entries)
        e.key: {'label': e.value, 'confidence': _round(attributeConfidence[e.key] ?? 0.0)},
    },
    'photos_analysed': photosAnalysed,
  };
}

/// Result of applying the TWA -> triage rule table to image findings only.
class TwaRuleResult {
  const TwaRuleResult({
    required this.imageTier,
    required this.internalBucket,
    required this.remark,
    required this.reasons,
    required this.findings,
  });

  /// Internal 4-tier level (0–3) used for safety-rule combining and storage.
  final RiskTier imageTier;

  /// Internal bucket: Healed / Healing / Not healing / Go to hospital.
  final String internalBucket;

  /// Plain remark for the internal record (the app shows localized advice).
  final String remark;
  final List<String> reasons;
  final TwaFindings findings;
}

/// Pure Dart implementation of the TWA rule table
/// (contracts/TWA_TO_4_LABELS_DRAFT.md — DRAFT pending doctor sign-off).
///
/// Patient label mapping (22 Dec 2026):
///   Tier 0/1/2 -> Recovering; Tier 3 -> Not Recovering + "Go to hospital now".
abstract final class TwaRules {
  static const gateClasses = [
    'Abrasions',
    'Bruises',
    'Burns',
    'Cut',
    'Diabetic Wounds',
    'Laseration',
    'Normal',
    'Pressure Wounds',
    'Surgical Wounds',
    'Venous Wounds',
  ];

  static const ulcerInScope = {'Diabetic Wounds', 'Pressure Wounds', 'Venous Wounds'};

  static const attributeOrder = [
    'wound_type',
    'wound_thickness',
    'tissue_color',
    'drainage_amount',
    'drainage_type',
    'infection',
  ];

  static const attributeVocabularies = {
    'wound_type': ['arterial', 'atypical', 'pressure', 'surgical', 'traumatic', 'unknown', 'venous'],
    'wound_thickness': ['not_applicable', 'stage_I', 'stage_II', 'stage_III', 'stage_IV', 'unstageable'],
    'tissue_color': ['hard_dry_black', 'other', 'pink_white', 'red_granular', 'red_moist', 'yellow_brown_grey'],
    'drainage_amount': ['copious', 'minimal', 'moderate', 'no_exudate', 'not_applicable', 'scant'],
    'drainage_type': ['not_applicable', 'purulent', 'sanguineous', 'serosanguinous', 'serous'],
    'infection': ['infected', 'not_infected', 'unclear'],
  };

  static const tissueClasses = ['epithelial', 'slough', 'granulation', 'necrotic'];

  /// Combines per-photo engine results (averaging probabilities of the photos
  /// that show a wound; gate confidence = best photo confidence).
  static TwaFindings combine(Map<Object?, Object?> raw) {
    final photos = _asList(raw['photos']).map(_asMap).toList();
    if (photos.isEmpty) throw StateError('ONNX engine returned no photo results');

    final gateProbSum = List<double>.filled(gateClasses.length, 0.0);
    var maxGateConfidence = 0.0;
    for (final photo in photos) {
      final gate = _asMap(photo['gate']);
      final conf = _asDouble(gate['confidence']);
      if (conf > maxGateConfidence) maxGateConfidence = conf;
      final probs = _asDoubles(gate['probabilities']);
      if (probs.length == gateClasses.length) {
        for (var i = 0; i < gateProbSum.length; i++) {
          gateProbSum[i] += probs[i];
        }
      } else {
        final idx = gateClasses.indexOf(_asString(gate['label']));
        if (idx >= 0) gateProbSum[idx] += 1.0;
      }
    }
    var gateBest = 0;
    for (var i = 1; i < gateProbSum.length; i++) {
      if (gateProbSum[i] > gateProbSum[gateBest]) gateBest = i;
    }
    final gateLabel = gateClasses[gateBest];
    final gateScope = gateLabel == 'Normal'
        ? 'normal'
        : (ulcerInScope.contains(gateLabel) ? 'in_scope_ulcer' : 'out_of_scope');
    final gateConfidence = gateProbSum[gateBest] / photos.length;

    final detected = <bool>[];
    final areas = <double>[];
    var sumArea = 0.0;
    for (final photo in photos) {
      final seg = _asMap(photo['binseg']);
      detected.add(_asBool(seg['wound_detected']));
      final area = _asDouble(seg['wound_area_percent']);
      areas.add(area);
      sumArea += area;
    }
    final woundDetected = detected.any((d) => d);
    final usedIndices = <int>[
      for (var i = 0; i < photos.length; i++)
        if (!woundDetected || detected[i]) i,
    ];
    final used = [for (final i in usedIndices) photos[i]];
    final woundAreaPercent = woundDetected
        ? usedIndices.fold<double>(0.0, (s, i) => s + areas[i]) / usedIndices.length
        : sumArea / photos.length;

    // Average tissue percentages over the used photos.
    final tissuePct = {for (final name in tissueClasses) name: 0.0};
    for (final photo in used) {
      final tissue = _asMap(_asMap(photo['tissue'])['tissue_pct']);
      for (final name in tissueClasses) {
        tissuePct[name] = tissuePct[name]! + _asDouble(tissue[name]);
      }
    }
    for (final name in tissueClasses) {
      tissuePct[name] = tissuePct[name]! / used.length;
    }

    // Average attribute probabilities over the used photos, then argmax.
    final attributeLabels = <String, String>{};
    final attributeConfidence = <String, double>{};
    for (final attr in attributeOrder) {
      final vocab = attributeVocabularies[attr]!;
      final probSum = List<double>.filled(vocab.length, 0.0);
      for (final photo in used) {
        final attrs = _asMap(photo['attrs']);
        final item = _asMap(attrs[attr]);
        final probs = _asDoubles(item['probabilities']);
        if (probs.length == vocab.length) {
          for (var i = 0; i < probSum.length; i++) {
            probSum[i] += probs[i];
          }
        } else {
          final idx = vocab.indexOf(_asString(item['label']));
          if (idx >= 0) probSum[idx] += 1.0;
        }
      }
      var best = 0;
      for (var i = 1; i < probSum.length; i++) {
        if (probSum[i] > probSum[best]) best = i;
      }
      attributeLabels[attr] = vocab[best];
      attributeConfidence[attr] = probSum[best] / used.length;
    }

    return TwaFindings(
      gateLabel: gateLabel,
      gateScope: gateScope,
      gateConfidence: gateConfidence,
      detectionConfidence: maxGateConfidence,
      woundDetected: woundDetected,
      woundAreaPercent: woundAreaPercent,
      tissuePct: Map.unmodifiable(tissuePct),
      attributeLabels: Map.unmodifiable(attributeLabels),
      attributeConfidence: Map.unmodifiable(attributeConfidence),
      photosAnalysed: photos.length,
    );
  }

  /// Applies the guideline-based draft rule table to image findings only.
  /// Symptoms are applied separately by SafetyRules (they can only raise the tier).
  static TwaRuleResult decide(TwaFindings f) {
    final reasons = <String>[];
    final nec = f.tissuePct['necrotic'] ?? 0.0;
    final slough = f.tissuePct['slough'] ?? 0.0;
    final epi = f.tissuePct['epithelial'] ?? 0.0;
    final gran = f.tissuePct['granulation'] ?? 0.0;
    final exAmount = f.attributeLabels['drainage_amount'] ?? '';
    final exType = f.attributeLabels['drainage_type'] ?? '';
    final infection = f.attributeLabels['infection'] ?? '';
    final thickness = f.attributeLabels['wound_thickness'] ?? '';

    TwaRuleResult result(RiskTier tier, String bucket, String remark) => TwaRuleResult(
      imageTier: tier,
      internalBucket: bucket,
      remark: remark,
      reasons: List.unmodifiable(reasons),
      findings: f,
    );

    if (!f.woundDetected) {
      reasons.add(
        'binary wound segmentation found only ${f.woundAreaPercent.toStringAsFixed(1)}% '
        'wound area (<1%) — no clear open wound seen',
      );
      reasons.add(
        'wound-type gate: "${f.gateLabel}" (${f.gateConfidence.toStringAsFixed(2)})',
      );
      return result(RiskTier.healthy, 'Healed', 'Routine care');
    }

    // 1) Urgent red flags (draft thresholds from published guidelines).
    var urgent = false;
    if (exType == 'purulent') {
      urgent = true;
      reasons.add('exudate type purulent');
    }
    if (nec >= 10.0) {
      urgent = true;
      reasons.add('necrotic tissue ${nec.toStringAsFixed(1)}% >= 10%');
    }
    if (thickness == 'stage_IV' && infection == 'infected') {
      urgent = true;
      reasons.add('deep stage_IV + infected');
    }
    if (urgent) {
      return result(RiskTier.urgent, 'Go to hospital', 'Go to hospital now');
    }

    // 2) Wound types outside the ulcer training scope: guideline-based referral.
    if (f.gateScope == 'out_of_scope') {
      reasons.add(
        'wound type "${f.gateLabel}" is not an ulcer type; referral advised until validated',
      );
      return result(RiskTier.warning, 'Not healing', 'Visit clinic / ASHA soon');
    }

    // 3) Healed / closed wound.
    if (epi >= 90.0 &&
        slough < 5.0 &&
        nec < 1.0 &&
        (exAmount == 'no_exudate' || exAmount == 'scant') &&
        infection != 'infected') {
      reasons.add(
        'epithelialising ${epi.toStringAsFixed(1)}% >= 90%, low slough/necrotic, no infection',
      );
      return result(RiskTier.healthy, 'Healed', 'Routine care');
    }

    // 4) Not healing / warning signs (no hospital red flags).
    var notHealing = false;
    if (slough >= 30.0) {
      notHealing = true;
      reasons.add('slough ${slough.toStringAsFixed(1)}% >= 30%');
    }
    if (nec > 0.0) {
      notHealing = true;
      reasons.add('necrotic tissue present (${nec.toStringAsFixed(1)}%)');
    }
    if (exAmount == 'moderate' || exAmount == 'copious') {
      notHealing = true;
      reasons.add('exudate level $exAmount');
    }
    if (infection == 'infected') {
      notHealing = true;
      reasons.add('local infection label (without spreading signs)');
    }
    if (notHealing) {
      return result(RiskTier.warning, 'Not healing', 'Visit clinic / ASHA soon');
    }

    // 5) Healing normally.
    if (f.gateScope == 'normal') {
      reasons.add('gate said Normal but wound mask found ${f.woundAreaPercent.toStringAsFixed(1)}% area — segmentation wins');
    }
    reasons.add(
      'granulation ${gran.toStringAsFixed(1)}% + epithelial ${epi.toStringAsFixed(1)}%, '
      'low slough/necrotic, no red flags',
    );
    return result(RiskTier.healing, 'Healing', 'Keep clean, monitor');
  }

  static Map<Object?, Object?> _asMap(Object? v) =>
      v is Map ? v.cast<Object?, Object?>() : const <Object?, Object?>{};

  static List<Object?> _asList(Object? v) => v is List ? v : const <Object?>[];

  static List<double> _asDoubles(Object? v) {
    if (v is! List) return const [];
    return [for (final item in v) _asDouble(item)];
  }

  static double _asDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? 0.0;
    return 0.0;
  }

  static String _asString(Object? v) => v is String ? v : '';

  static bool _asBool(Object? v) => v is bool ? v : false;
}
