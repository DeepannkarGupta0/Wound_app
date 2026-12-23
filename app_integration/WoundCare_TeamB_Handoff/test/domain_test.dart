import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show TextEditingValue, TextSelection;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:woundcare_app/core/l10n/app_language.dart';
import 'package:woundcare_app/core/l10n/app_strings.dart';
import 'package:woundcare_app/domain/image_quality.dart';
import 'package:woundcare_app/domain/patient_id.dart';
import 'package:woundcare_app/domain/person_text.dart';
import 'package:woundcare_app/domain/risk_tier.dart';
import 'package:woundcare_app/domain/safety_rules.dart';
import 'package:woundcare_app/features/assessment/data/questions/question_set.dart';
import 'package:woundcare_app/features/profile/about_screen.dart';
import 'package:woundcare_app/services/model/demo_wound_model_service.dart';
import 'package:woundcare_app/services/session_service.dart';
import 'package:woundcare_app/services/voice_service.dart';

import 'test_helpers.dart';

/// Clip player whose playback lasts until [release] is called.
class _HoldingClips implements ClipPlayer {
  final _done = Completer<bool>();
  bool _playing = false;
  void release() {
    if (!_done.isCompleted) _done.complete(true);
  }

  @override
  Future<bool> play(String assetPath) {
    _playing = true;
    return _done.future;
  }

  /// Like the real player: stop() only ends a clip that is playing.
  @override
  Future<void> stop() async {
    if (_playing) release();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PatientId (6 digits)', () {
    test('generates 6-digit strings, keeping leading zeros', () async {
      final id = await PatientId.generate((_) async => false, random: SequenceRandom([4219]));
      expect(id, '004219');
      expect(PatientId.isValid(id), isTrue);
    });

    test('random IDs are always 6 digits and valid', () async {
      for (var i = 0; i < 300; i++) {
        final id = await PatientId.generate((_) async => false);
        expect(id, matches(RegExp(r'^[0-9]{6}$')));
      }
    });

    test('re-draws on a collision and never returns a taken ID', () async {
      final taken = {'111111', '222222'};
      final id = await PatientId.generate(
        (c) async => taken.contains(c),
        random: SequenceRandom([111111, 222222, 333333]),
      );
      expect(id, '333333');
    });

    test('gives up instead of looping forever when every try collides', () async {
      expect(() => PatientId.generate((_) async => true, maxAttempts: 5), throwsStateError);
    });

    test('validation, legacy IDs, formatting and speech', () {
      expect(PatientId.isValid('004219'), isTrue);
      expect(PatientId.isValid('12345'), isFalse);
      expect(PatientId.isValid('1234567'), isFalse);
      expect(PatientId.isValid('12a456'), isFalse);
      expect(PatientId.isLegacy('1234567890'), isTrue);
      expect(PatientId.isLegacy('0234567890'), isFalse);
      expect(PatientId.format('004219'), '004 219');
      expect(PatientId.forSpeech('004219'), '0 0 4, 2 1 9');
      expect(PatientId.normalise(' 004-219 '), '004219');
    });

    test('UUIDs are version 4 and unique', () {
      final ids = {for (var i = 0; i < 500; i++) PatientId.newUuid()};
      expect(ids.length, 500);
      for (final id in ids.take(20)) {
        expect(id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
      }
    });
  });

  group('SafetyRules', () {
    const required = ['heat_or_swelling', 'pus_odour_fever', 'diabetes_or_numbness'];
    const allNo = {'heat_or_swelling': false, 'pus_odour_fever': false, 'diabetes_or_numbness': false};

    test('urgent symptom overrides EVERY image result', () {
      for (final urgentId in ['heat_or_swelling', 'pus_odour_fever']) {
        for (final image in RiskTier.values) {
          final d = SafetyRules.decide(
            imageTier: image,
            answers: {...allNo, urgentId: true},
            requiredQuestionIds: required,
          );
          expect(d.finalTier, RiskTier.urgent, reason: '$urgentId / $image');
        }
      }
    });

    test('a reassuring image can never lower the tier; no answers → image tier kept', () {
      expect(
        SafetyRules.decide(imageTier: RiskTier.healthy, answers: allNo, requiredQuestionIds: required).finalTier,
        RiskTier.healthy,
      );
      expect(
        SafetyRules.decide(imageTier: RiskTier.warning, answers: allNo, requiredQuestionIds: required).finalTier,
        RiskTier.warning,
      );
    });

    test('diabetes/numbness Yes raises the tier to at least Tier 2 (warning)', () {
      for (final image in [RiskTier.healthy, RiskTier.healing, RiskTier.warning]) {
        final d = SafetyRules.decide(
          imageTier: image,
          answers: {...allNo, 'diabetes_or_numbness': true},
          requiredQuestionIds: required,
        );
        expect(d.finalTier, RiskTier.warning, reason: '$image');
      }
      final urgent = SafetyRules.decide(
        imageTier: RiskTier.urgent,
        answers: {...allNo, 'diabetes_or_numbness': true},
        requiredQuestionIds: required,
      );
      expect(urgent.finalTier, RiskTier.urgent, reason: 'can only raise, never lower');
    });

    test('an unknown question ID never escalates by itself', () {
      final d = SafetyRules.decide(
        imageTier: RiskTier.healing,
        answers: {...allNo, 'unknown_new_question': true},
        requiredQuestionIds: required,
      );
      expect(d.finalTier, RiskTier.healing);
    });

    test('refuses when a required question is unanswered', () {
      expect(
        () => SafetyRules.decide(
          imageTier: RiskTier.healing,
          answers: {'heat_or_swelling': true},
          requiredQuestionIds: required,
        ),
        throwsArgumentError,
      );
    });
  });

  group('Question configuration', () {
    Map<String, dynamic> realJson() =>
        jsonDecode(File('lib/features/assessment/data/questions/woundcare_symptoms_v1.json').readAsStringSync())
            as Map<String, dynamic>;

    test('the shipped file loads, is valid, ordered, and has all 4 languages', () async {
      final set = await QuestionSetLoader.load();
      expect(set.id, 'woundcare_symptoms');
      expect(set.version, '1.0.0-draft');
      expect(set.questions.map((q) => q.id), ['heat_or_swelling', 'pus_odour_fever', 'diabetes_or_numbness']);
      for (final q in set.questions) {
        for (final language in AppLanguage.values) {
          expect(q.textFor(language), isNotEmpty);
        }
      }
    });

    test('file rules match the approved SafetyRules', () {
      final set = QuestionSet.fromJson(realJson());
      for (final q in set.questions) {
        expect(q.clinicalRule, SafetyRules.approvedRules[q.id]);
      }
    });

    QuestionConfigException? errorFor(void Function(Map<String, dynamic> json) change) {
      final json = realJson();
      change(json);
      try {
        QuestionSet.fromJson(json);
        return null;
      } on QuestionConfigException catch (e) {
        return e;
      }
    }

    List<dynamic> qs(Map<String, dynamic> j) => j['questions'] as List<dynamic>;
    Map<String, dynamic> q0(Map<String, dynamic> j) => qs(j)[0] as Map<String, dynamic>;

    test('rejects a text edit that silently changes escalation', () {
      expect(errorFor((j) => q0(j)['clinical_rule'] = 'record_only'), isNotNull);
    });
    test('rejects a missing translation', () {
      expect(errorFor((j) => (q0(j)['text'] as Map<String, dynamic>).remove('hne')), isNotNull);
    });
    test('rejects duplicate IDs', () {
      expect(errorFor((j) => (qs(j)[1] as Map<String, dynamic>)['id'] = 'heat_or_swelling'), isNotNull);
    });
    test('rejects unknown answer types', () {
      expect(errorFor((j) => q0(j)['type'] = 'slider'), isNotNull);
    });
    test('rejects dropping an approved urgent question', () {
      expect(errorFor((j) => qs(j).removeAt(1)), isNotNull);
    });
    test('rejects a missing version', () {
      expect(errorFor((j) => j.remove('version')), isNotNull);
    });

    test('the shipped question set is a DRAFT, not doctor-approved', () {
      final set = QuestionSet.fromJson(realJson());
      expect(set.status, QuestionSetStatus.draftPendingDoctorApproval);
      expect(set.isDoctorApproved, isFalse);
    });
    test('rejects a missing or unknown status', () {
      expect(errorFor((j) => j.remove('status')), isNotNull);
      expect(errorFor((j) => j['status'] = 'approved'), isNotNull);
    });
    test('"doctor_approved" without a written approval record is rejected', () {
      expect(errorFor((j) => j['status'] = 'doctor_approved'), isNotNull);
      expect(
        errorFor((j) {
          j['status'] = 'doctor_approved';
          j['approval'] = {'approved_by': 'Dr. X'}; // no date
        }),
        isNotNull,
      );
    });
    test('"doctor_approved" with an approval record is accepted', () {
      final set = QuestionSet.fromJson(approvedQuestionJson());
      expect(set.isDoctorApproved, isTrue);
      expect(set.approvedBy, isNotEmpty);
      expect(set.approvedOn, '2026-12-16');
    });
    test('sorts questions by order', () {
      final json = realJson();
      (qs(json)[0] as Map<String, dynamic>)['order'] = 9;
      final set = QuestionSet.fromJson(json);
      expect(set.questions.last.id, 'heat_or_swelling');
    });
  });

  group('ImageQuality (per photo)', () {
    img.Image solid(int v) => img.Image(width: 640, height: 480)..clear(img.ColorRgb8(v, v, v));
    img.Image checkerboard() {
      final image = img.Image(width: 640, height: 480);
      for (var y = 0; y < 480; y++) {
        for (var x = 0; x < 640; x++) {
          final on = ((x ~/ 8) + (y ~/ 8)).isEven;
          final v = on ? 200 : 60;
          image.setPixelRgb(x, y, v, v, v);
        }
      }
      return image;
    }

    QualityReport check(img.Image image) => ImageQuality.check(img.encodeJpg(image, quality: 90));

    test('dark → too dark', () => expect(check(solid(20)).issues, [QualityIssue.tooDark]));
    test('very bright → too bright', () => expect(check(solid(250)).issues, contains(QualityIssue.tooBright)));
    test('featureless → blurry', () => expect(check(solid(130)).issues, [QualityIssue.blurry]));
    test('sharp, well-lit → passes', () => expect(check(checkerboard()).passed, isTrue));
    test('damaged file → unreadable, no crash', () {
      expect(ImageQuality.check(Uint8List.fromList([0xFF, 0xD8, 1, 2, 3])).issues, [QualityIssue.unreadable]);
    });
    test('gallery photo → smaller JPEG that fits the photo limit', () {
      final big = img.Image(width: 2000, height: 1000)..clear(img.ColorRgb8(120, 80, 60));
      final out = preparePickedPhoto(Uint8List.fromList(img.encodePng(big)));
      expect(out, isNotNull);
      final decoded = img.decodeJpg(out!)!;
      expect(decoded.width, 1600);
      expect(decoded.height, 800);
    });
    test('gallery damaged file → null, no crash', () {
      expect(preparePickedPhoto(Uint8List.fromList([1, 2, 3])), isNull);
    });
  });

  group('Session expiry rule', () {
    final t0 = DateTime(2026, 12, 1, 10);
    test('just under 15 days → still active', () {
      expect(SessionService.isExpired(t0, t0.add(const Duration(days: 14, hours: 23, minutes: 59))), isFalse);
    });
    test('exactly 15 days → locked', () {
      expect(SessionService.isExpired(t0, t0.add(const Duration(days: 15))), isTrue);
    });
  });

  group('Voice source is always reported (review finding 3)', () {
    Future<VoiceOutcome?> sourceWhileSpeaking(
      AppLanguage language, {
      ClipCatalog catalog = ClipCatalog.empty,
      String? clipKey,
    }) async {
      final tts = FakeTts()..hold = Completer<void>();
      final clips = _HoldingClips();
      final v = HybridVoiceService(tts: tts, clips: clips, catalog: catalog);
      final done = v.speak((s) => s.welcomeTitle, language, slow: false, clipKey: clipKey);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      final during = v.activeSource.value;
      await v.stop();
      clips.release();
      await done;
      expect(v.activeSource.value, isNull, reason: 'cleared when speech ends');
      return during;
    }

    test('phone voice is reported as text-to-speech (not a recording)', () async {
      expect(await sourceWhileSpeaking(AppLanguage.english), VoiceOutcome.tts);
      expect(await sourceWhileSpeaking(AppLanguage.hindi), VoiceOutcome.tts);
    });
    test('Chhattisgarhi without a recording is reported as Hindi voice', () async {
      expect(await sourceWhileSpeaking(AppLanguage.chhattisgarhi), VoiceOutcome.hindiVoiceForChhattisgarhi);
    });
    test('an approved clip is reported as a recording', () async {
      final catalog = ClipCatalog.fromJson({
        'clips': [
          {'language': 'hne', 'key': 'k', 'asset': 'assets/audio/hne/k.ogg', 'approved': true},
        ],
      });
      expect(
        await sourceWhileSpeaking(AppLanguage.chhattisgarhi, catalog: catalog, clipKey: 'k'),
        VoiceOutcome.recording,
      );
    });
    test('no fake recordings ship: the manifest lists no approved clips', () {
      final manifest = jsonDecode(File(ClipCatalog.manifestAsset).readAsStringSync()) as Map<String, dynamic>;
      expect(manifest['clips'], isEmpty);
    });
  });

  test('pubspec version matches the About screen (review finding 4)', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.trim(), 'version: ${AboutScreen.appVersion}+${AboutScreen.appBuild}');
  });

  group('Voice (hybrid, offline)', () {
    late FakeTts tts;
    late FakeClips clips;
    HybridVoiceService voice(ClipCatalog catalog) {
      tts = FakeTts();
      clips = FakeClips();
      return HybridVoiceService(tts: tts, clips: clips, catalog: catalog);
    }

    test('English uses en-IN text-to-speech with the whole sentence', () async {
      final v = voice(ClipCatalog.empty);
      final outcome = await v.speak((s) => s.welcomeVoice, AppLanguage.english, slow: false);
      expect(outcome, VoiceOutcome.tts);
      expect(tts.spoken.single.$2, 'en-IN');
      expect(tts.spoken.single.$1, contains('New patient')); // full sentence, not a fragment
    });

    test('Hinglish is spoken from the Hindi (Devanagari) sentence', () async {
      final v = voice(ClipCatalog.empty);
      await v.speak((s) => s.welcomeTitle, AppLanguage.hinglish, slow: true);
      expect(tts.spoken.single, ('WoundCare में आपका स्वागत है', 'hi-IN'));
    });

    test('Chhattisgarhi without a recording is reported as Hindi voice, never as native', () async {
      final v = voice(ClipCatalog.empty);
      final outcome = await v.speak((s) => s.welcomeTitle, AppLanguage.chhattisgarhi, slow: false);
      expect(outcome, VoiceOutcome.hindiVoiceForChhattisgarhi);
    });

    test('an approved recording is played instead of text-to-speech', () async {
      final catalog = ClipCatalog.fromJson({
        'clips': [
          {'language': 'hne', 'key': 'welcomeVoice', 'asset': 'assets/audio/hne/welcome.ogg', 'approved': true},
          {'language': 'hne', 'key': 'homeVoice', 'asset': 'assets/audio/hne/home.ogg', 'approved': false},
        ],
      });
      final v = voice(catalog);
      expect(
        await v.speak((s) => s.welcomeVoice, AppLanguage.chhattisgarhi, slow: false, clipKey: 'welcomeVoice'),
        VoiceOutcome.recording,
      );
      expect(clips.played, ['assets/audio/hne/welcome.ogg']);
      // Unapproved clip is ignored → falls back honestly.
      expect(
        await v.speak((s) => s.homeVoice, AppLanguage.chhattisgarhi, slow: false, clipKey: 'homeVoice'),
        VoiceOutcome.hindiVoiceForChhattisgarhi,
      );
    });

    test('no voice installed → unavailable (caller shows a message)', () async {
      final v = HybridVoiceService(
        tts: FakeTts(available: {}),
        clips: FakeClips(),
        catalog: ClipCatalog.empty,
      );
      expect(await v.speak((s) => s.listen, AppLanguage.hindi, slow: false), VoiceOutcome.unavailable);
    });

    test('starting a sentence stops the previous one; nothing stays active', () async {
      final v = voice(ClipCatalog.empty);
      await v.speak((s) => s.listen, AppLanguage.english, slow: false);
      await v.speak((s) => s.listen, AppLanguage.english, slow: false);
      expect(tts.stops, greaterThanOrEqualTo(2));
      expect(v.activeToken.value, isNull);
    });
  });

  group('DEMO model', () {
    test('is labelled DEMO and accepts exactly one image', () async {
      const model = DemoWoundModelService(delay: Duration.zero);
      expect(model.isDemo, isTrue);
      expect(model.maxInputImages, 1);
      final out = await model.analyze([testJpeg()]);
      expect(out.isDemo, isTrue);
      expect(out.toJson()['is_demo'], isTrue);
      expect(() => model.analyze([testJpeg(), testJpeg()]), throwsArgumentError);
    });
  });

  test('home voice names only Check my wound; wound picker voice still names Add a new wound', () {
    for (final language in AppLanguage.values) {
      final s = AppStrings.of(language);
      expect(s.homeVoice, isNot(contains(s.addNewWound)), reason: language.name);
    }
    expect(AppStrings.of(AppLanguage.hindi).homeVoice, contains('मेरा घाव जाँचें'));
    expect(AppStrings.of(AppLanguage.hindi).homeVoice, isNot(contains('नया घाव जोड़ें')));
    expect(AppStrings.of(AppLanguage.hindi).whichWoundVoice, contains('नया घाव जोड़ें'));
  });

  group('PersonText (name and village)', () {
    test('accepts English, Hindi and Chhattisgarhi letters with single spaces', () {
      for (final ok in [
        'Sunita',
        'Ram Kumar',
        'José',
        'सुनीता देवी',
        'क्षितिज',
        'आरंग',
        'धमतरी',
        'मोर गाँव',
        'Ram कुमार',
      ]) {
        expect(PersonText.isValid(ok), isTrue, reason: ok);
      }
      expect(PersonText.isValid('  Ram   Kumar  '), isTrue, reason: 'spaces are cleaned before checking');
      expect(PersonText.clean('  Ram   Kumar  '), 'Ram Kumar');
    });

    test('rejects digits, symbols, punctuation and emojis', () {
      for (final bad in [
        '',
        '   ',
        'Ram1',
        'राम१',
        'Ram@',
        'R.K.',
        "D'Souza",
        'Ram-Kumar',
        'राम।',
        'Ram😀',
        '❤️',
        'Ram_',
      ]) {
        expect(PersonText.isValid(bad), isFalse, reason: bad);
      }
    });

    test('filter drops disallowed characters, extra and leading spaces', () {
      expect(PersonText.filter(' Ram@ 1  Kumar😀'), 'Ram Kumar');
      expect(PersonText.filter('सुनीता\t\tदेवी'), 'सुनीता देवी');
      expect(PersonText.filter('Ram '), 'Ram ', reason: 'a trailing space lets the next word be typed');
      expect(PersonText.filter('❤️👨‍👩‍👧'), '');
      expect(PersonText.hasDisallowed('Ram Kumar'), isFalse);
      expect(PersonText.hasDisallowed('Ram7'), isTrue);
    });

    test('formatter applies to pasted text and keeps the cursor in place', () {
      final f = PersonTextInputFormatter();
      const old = TextEditingValue(text: 'Ram', selection: TextSelection.collapsed(offset: 3));
      final pasted = f.formatEditUpdate(
        old,
        const TextEditingValue(text: 'Ram #1 Kumar!', selection: TextSelection.collapsed(offset: 13)),
      );
      expect(pasted.text, 'Ram Kumar');
      expect(pasted.selection.baseOffset, 9);
      const typed = TextEditingValue(text: 'सुनी', selection: TextSelection.collapsed(offset: 4));
      expect(identical(f.formatEditUpdate(old, typed), typed), isTrue, reason: 'valid input is left untouched');
    });
  });
}
