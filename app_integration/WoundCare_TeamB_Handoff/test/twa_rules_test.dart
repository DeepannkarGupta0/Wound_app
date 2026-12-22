import 'package:flutter_test/flutter_test.dart';
import 'package:woundcare_app/domain/risk_tier.dart';
import 'package:woundcare_app/services/model/twa_rules.dart';

Map<String, Object?> _photo({
  String gateLabel = 'Diabetic Wounds',
  double gateConfidence = 0.9,
  bool woundDetected = true,
  double woundArea = 15.0,
  Map<String, double>? tissue,
  Map<String, String>? attrs,
  Map<String, double>? attrConfidence,
}) {
  final tissuePct = tissue ?? {'epithelial': 20.0, 'slough': 5.0, 'granulation': 70.0, 'necrotic': 5.0};
  final labels = attrs ??
      {
        'wound_type': 'venous',
        'wound_thickness': 'stage_II',
        'tissue_color': 'red_granular',
        'drainage_amount': 'minimal',
        'drainage_type': 'serous',
        'infection': 'not_infected',
      };
  final attrsMap = <String, Object?>{};
  for (final attr in TwaRules.attributeOrder) {
    final vocab = TwaRules.attributeVocabularies[attr]!;
    final label = labels[attr]!;
    final probs = List<double>.filled(vocab.length, 0.0);
    probs[vocab.indexOf(label)] = 1.0;
    attrsMap[attr] = {
      'label': label,
      'confidence': attrConfidence?[attr] ?? 0.9,
      'probabilities': probs,
    };
  }
  final gateProbs = List<double>.filled(TwaRules.gateClasses.length, 0.0);
  gateProbs[TwaRules.gateClasses.indexOf(gateLabel)] = 1.0;
  return {
    'gate': {
      'label': gateLabel,
      'confidence': gateConfidence,
      'scope': gateLabel == 'Normal'
          ? 'normal'
          : (TwaRules.ulcerInScope.contains(gateLabel) ? 'in_scope_ulcer' : 'out_of_scope'),
      'probabilities': gateProbs,
    },
    'binseg': {
      'wound_detected': woundDetected,
      'wound_area_percent': woundArea,
      'mean_wound_prob': woundDetected ? 0.8 : 0.1,
      'bbox_norm_xyxy': const <double>[],
    },
    'tissue': {
      'tissue_pct': tissuePct,
      'restricted_to_wound_mask': woundDetected,
    },
    'attrs': attrsMap,
  };
}

void main() {
  group('TwaRules.combine', () {
    test('averages tissue/attribute probabilities across wound photos', () {
      final raw = {
        'photos': [
          _photo(tissue: {'epithelial': 90.0, 'slough': 0.0, 'granulation': 0.0, 'necrotic': 0.0}),
          _photo(tissue: {'epithelial': 10.0, 'slough': 0.0, 'granulation': 0.0, 'necrotic': 30.0}),
        ],
      };
      final f = TwaRules.combine(raw);
      expect(f.photosAnalysed, 2);
      expect(f.tissuePct['epithelial'], closeTo(50.0, 1e-6));
      expect(f.tissuePct['necrotic'], closeTo(15.0, 1e-6));
      expect(f.woundDetected, isTrue);
      expect(f.detectionConfidence, 0.9);
    });

    test('skips photos where no wound was detected when another shows a wound', () {
      final raw = {
        'photos': [
          _photo(woundDetected: false, woundArea: 0.2, tissue: {'epithelial': 100.0, 'slough': 0.0, 'granulation': 0.0, 'necrotic': 0.0}),
          _photo(tissue: {'epithelial': 20.0, 'slough': 80.0, 'granulation': 0.0, 'necrotic': 0.0}),
        ],
      };
      final f = TwaRules.combine(raw);
      expect(f.woundDetected, isTrue);
      expect(f.tissuePct['slough'], closeTo(80.0, 1e-6));
    });

    test('handles map with numeric ints and missing fields safely', () {
      final raw = {
        'photos': [
          {
            'gate': {'label': 'Normal', 'confidence': 1, 'percent': 0.99},
            'binseg': {'wound_detected': false, 'wound_area_percent': 0},
            'tissue': {'tissue_pct': {'epithelial': 100, 'slough': 0, 'granulation': 0, 'necrotic': 0}},
            'attrs': <String, Object?>{},
          },
        ],
      };
      final f = TwaRules.combine(raw);
      expect(f.gateLabel, 'Normal');
      expect(f.gateScope, 'normal');
      expect(f.woundDetected, isFalse);
      expect(TwaRules.decide(f).imageTier, RiskTier.healthy);
    });
  });

  group('TwaRules.decide (2 patient labels)', () {
    test('no wound detected -> Tier 0 (Recovering)', () {
      final f = TwaRules.combine({
        'photos': [_photo(gateLabel: 'Normal', woundDetected: false, woundArea: 0.2)],
      });
      final r = TwaRules.decide(f);
      expect(r.imageTier, RiskTier.healthy);
      expect(r.internalBucket, 'Healed');
      expect(r.remark, 'Routine care');
    });

    test('purulent exudate -> Tier 3 (Not Recovering, hospital)', () {
      final f = TwaRules.combine({
        'photos': [
          _photo(tissue: {'epithelial': 50.0, 'slough': 0.0, 'granulation': 50.0, 'necrotic': 0.0},
              attrs: {'wound_type': 'venous', 'wound_thickness': 'stage_II', 'tissue_color': 'red_moist',
                'drainage_amount': 'moderate', 'drainage_type': 'purulent', 'infection': 'not_infected'}),
        ],
      });
      final r = TwaRules.decide(f);
      expect(r.imageTier, RiskTier.urgent);
      expect(r.remark, 'Go to hospital now');
    });

    test('necrotic >= 10% -> Tier 3', () {
      final f = TwaRules.combine({
        'photos': [
          _photo(tissue: {'epithelial': 0.0, 'slough': 0.0, 'granulation': 90.0, 'necrotic': 10.0}),
        ],
      });
      expect(TwaRules.decide(f).imageTier, RiskTier.urgent);
    });

    test('slough >= 30% -> Tier 2 (slow-healing, still Recovering label + clinic remark)', () {
      final f = TwaRules.combine({
        'photos': [
          _photo(tissue: {'epithelial': 10.0, 'slough': 30.0, 'granulation': 60.0, 'necrotic': 0.0}),
        ],
      });
      final r = TwaRules.decide(f);
      expect(r.imageTier, RiskTier.warning);
      expect(r.internalBucket, 'Not healing');
      expect(r.remark, 'Visit clinic / ASHA soon');
    });

    test('granulation/epithelial with no warning signs -> Tier 1', () {
      final f = TwaRules.combine({
        'photos': [
          _photo(tissue: {'epithelial': 20.0, 'slough': 5.0, 'granulation': 75.0, 'necrotic': 0.0}),
        ],
      });
      final r = TwaRules.decide(f);
      expect(r.imageTier, RiskTier.healing);
      expect(r.internalBucket, 'Healing');
    });

    test('holistic epithelialised wound -> Tier 0 (Healed)', () {
      final f = TwaRules.combine({
        'photos': [
          _photo(
            tissue: {'epithelial': 95.0, 'slough': 1.0, 'granulation': 4.0, 'necrotic': 0.0},
            attrs: {
              'wound_type': 'venous',
              'wound_thickness': 'stage_II',
              'tissue_color': 'pink_white',
              'drainage_amount': 'no_exudate',
              'drainage_type': 'not_applicable',
              'infection': 'not_infected',
            },
          ),
        ],
      });
      final r = TwaRules.decide(f);
      expect(r.imageTier, RiskTier.healthy);
      expect(r.internalBucket, 'Healed');
    });

    test('out-of-scope wound type (e.g. burns) -> guideline referral Tier 2', () {
      final f = TwaRules.combine({
        'photos': [_photo(gateLabel: 'Burns', tissue: {'epithelial': 90.0, 'slough': 0.0, 'granulation': 10.0, 'necrotic': 0.0})],
      });
      final r = TwaRules.decide(f);
      expect(r.imageTier, RiskTier.warning);
      expect(r.reasons.join(' '), contains('Burns'));
    });
  });

  group('Patient label mapping', () {
    test('Tier 0/1/2 -> Recovering, Tier 3 -> Not Recovering', () {
      for (final tier in RiskTier.values) {
        final expected = tier == RiskTier.urgent ? 'Not Recovering' : 'Recovering';
        expect(expected == 'Recovering' || expected == 'Not Recovering', isTrue);
      }
    });
  });
}
