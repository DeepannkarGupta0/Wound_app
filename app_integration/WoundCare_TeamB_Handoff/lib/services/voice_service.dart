import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../core/l10n/app_language.dart';
import '../core/l10n/app_strings.dart';

/// How a sentence was (or was not) spoken — lets the UI be honest about it.
enum VoiceOutcome {
  /// An approved prerecorded clip was played.
  recording,

  /// The phone's offline text-to-speech voice for this language spoke.
  tts,

  /// Chhattisgarhi text read by a HINDI voice (no native recording yet).
  /// The UI tells the user this; it is never presented as native audio.
  hindiVoiceForChhattisgarhi,

  /// No recording and no usable voice on this phone.
  unavailable,
}

/// Reads instructions aloud. Hybrid, fully offline:
///  1. Approved prerecorded clip for this sentence + language (assets/audio).
///  2. Otherwise the phone's offline text-to-speech:
///     English → en-IN; Hindi → hi-IN; Hinglish → hi-IN reading the Hindi
///     (Devanagari) sentence, because a Hindi voice cannot read Roman Hindi
///     well; Chhattisgarhi → hi-IN reading the Chhattisgarhi text, reported
///     as [VoiceOutcome.hindiVoiceForChhattisgarhi].
///
/// Only one sentence plays at a time: starting a new one stops the old one.
abstract interface class VoiceService {
  /// The token of whatever is speaking right now (null when silent).
  ValueListenable<Object?> get activeToken;

  /// WHAT is speaking right now: an approved recording, the phone's
  /// text-to-speech, or a Hindi voice reading Chhattisgarhi (null when
  /// silent). The UI shows this so users always know which one they hear.
  ValueListenable<VoiceOutcome?> get activeSource;

  /// Speaks a complete sentence chosen by [pick]. [clipKey] names the
  /// prerecorded clip for fixed instructions (see assets/audio/manifest.json).
  /// [token] identifies the caller (e.g. one Listen button) for Play/Stop.
  Future<VoiceOutcome> speak(
    String Function(AppStrings s) pick,
    AppLanguage language, {
    required bool slow,
    String? clipKey,
    Object? token,
  });

  Future<void> stop();
}

/// The phone's text-to-speech engine (wrapped so tests can replace it).
abstract interface class TtsEngine {
  Future<bool> isAvailable(String locale);

  /// Completes when the sentence has finished or was stopped.
  Future<void> speak(String text, {required String locale, required double rate});
  Future<void> stop();
}

/// Plays bundled audio clips (wrapped so tests can replace it).
abstract interface class ClipPlayer {
  /// Completes with false if the clip could not be played; otherwise
  /// completes when playback ends or is stopped.
  Future<bool> play(String assetPath);
  Future<void> stop();
}

/// Approved recordings listed in assets/audio/manifest.json.
class ClipCatalog {
  const ClipCatalog(this._clips);

  /// language code → clip key → asset path (approved entries only).
  final Map<String, Map<String, String>> _clips;

  static const empty = ClipCatalog({});
  static const manifestAsset = 'assets/audio/manifest.json';

  String? lookup(AppLanguage language, String? clipKey) => clipKey == null ? null : _clips[language.code]?[clipKey];

  /// Reads the manifest. Entries without `"approved": true` are ignored, so
  /// a draft recording can never reach patients by accident.
  static ClipCatalog fromJson(Map<String, dynamic> json) {
    final result = <String, Map<String, String>>{};
    final clips = json['clips'];
    if (clips is! List) return empty;
    for (final c in clips) {
      if (c is Map<String, dynamic> &&
          c['approved'] == true &&
          c['language'] is String &&
          c['key'] is String &&
          c['asset'] is String) {
        result.putIfAbsent(c['language'] as String, () => {})[c['key'] as String] = c['asset'] as String;
      }
    }
    return ClipCatalog(result);
  }

  static Future<ClipCatalog> load([AssetBundle? bundle]) async {
    try {
      final raw = await (bundle ?? rootBundle).loadString(manifestAsset);
      return fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return empty; // no manifest → text-to-speech only
    }
  }
}

class HybridVoiceService implements VoiceService {
  HybridVoiceService({required this._tts, required this._clips, required this._catalog});

  final TtsEngine _tts;
  final ClipPlayer _clips;
  final ClipCatalog _catalog;
  final ValueNotifier<Object?> _active = ValueNotifier(null);
  final ValueNotifier<VoiceOutcome?> _source = ValueNotifier(null);

  @override
  ValueListenable<Object?> get activeToken => _active;

  @override
  ValueListenable<VoiceOutcome?> get activeSource => _source;

  static String localeFor(AppLanguage language) => language == AppLanguage.english ? 'en-IN' : 'hi-IN';

  @override
  Future<VoiceOutcome> speak(
    String Function(AppStrings s) pick,
    AppLanguage language, {
    required bool slow,
    String? clipKey,
    Object? token,
  }) async {
    await stop(); // never overlap two sentences
    final myToken = token ?? Object();
    _active.value = myToken;
    try {
      final clip = _catalog.lookup(language, clipKey);
      if (clip != null) {
        _source.value = VoiceOutcome.recording;
        if (await _clips.play(clip)) return VoiceOutcome.recording;
        _source.value = null; // clip could not be played → fall back below
      }
      if (_active.value != myToken) return VoiceOutcome.tts; // stopped meanwhile

      final locale = localeFor(language);
      if (!await _tts.isAvailable(locale)) return VoiceOutcome.unavailable;
      final textLanguage = language == AppLanguage.hinglish ? AppLanguage.hindi : language;
      final kind = language == AppLanguage.chhattisgarhi ? VoiceOutcome.hindiVoiceForChhattisgarhi : VoiceOutcome.tts;
      _source.value = kind; // shown on screen for as long as it speaks
      // Whole sentence in one call — never word by word.
      await _tts.speak(pick(AppStrings.of(textLanguage)), locale: locale, rate: slow ? 0.36 : 0.5);
      return kind;
    } catch (_) {
      return VoiceOutcome.unavailable;
    } finally {
      if (_active.value == myToken) {
        _active.value = null;
        _source.value = null;
      }
    }
  }

  @override
  Future<void> stop() async {
    _active.value = null;
    _source.value = null;
    try {
      await _clips.stop();
      await _tts.stop();
    } catch (_) {}
  }
}

/// [TtsEngine] backed by flutter_tts (Android's offline speech engine).
class FlutterTtsEngine implements TtsEngine {
  FlutterTtsEngine() {
    // speak() then waits until the sentence is finished.
    _tts.awaitSpeakCompletion(true);
  }

  final FlutterTts _tts = FlutterTts();

  @override
  Future<bool> isAvailable(String locale) async => await _tts.isLanguageAvailable(locale) == true;

  @override
  Future<void> speak(String text, {required String locale, required double rate}) async {
    await _tts.setLanguage(locale);
    await _tts.setSpeechRate(rate);
    await _tts.speak(text);
  }

  @override
  Future<void> stop() async => _tts.stop();
}

/// [ClipPlayer] using Android's built-in MediaPlayer through a tiny native
/// channel in MainActivity.kt — no extra audio package in the APK.
class NativeClipPlayer implements ClipPlayer {
  NativeClipPlayer() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'completed') _finish(true);
    });
  }

  static const _channel = MethodChannel('woundcare/audio_clips');
  Completer<bool>? _done;

  void _finish(bool value) {
    final done = _done;
    _done = null;
    if (done != null && !done.isCompleted) done.complete(value);
  }

  @override
  Future<bool> play(String assetPath) async {
    _finish(true);
    try {
      final started = await _channel.invokeMethod<bool>('play', {'asset': assetPath}) ?? false;
      if (!started) return false;
      final done = Completer<bool>();
      _done = done;
      return await done.future;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    _finish(true);
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // not on Android (e.g. tests)
    }
  }
}
