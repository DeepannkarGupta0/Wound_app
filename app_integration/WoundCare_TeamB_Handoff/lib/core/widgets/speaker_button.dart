import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../services/voice_service.dart';
import '../l10n/app_strings.dart';
import '../l10n/language_scope.dart';
import '../theme/app_colors.dart';

/// The round Listen button: tap to play, tap again to stop, tap after it
/// finishes to replay.
///
/// [text] picks the sentence from the strings, e.g. `(s) => s.cameraVoice`,
/// so it is always spoken in the user's current language. [clipKey] names
/// a prerecorded clip for fixed instructions (used when one is approved).
/// Hidden when the user turned voice guidance off in Profile.
class SpeakerButton extends StatefulWidget {
  const SpeakerButton({super.key, required this.text, this.clipKey});

  final String Function(AppStrings s) text;
  final String? clipKey;

  /// Speaks and shows a message if no voice is available. While speaking,
  /// the VoiceSourceBanner shows whether it is a recording, the phone's
  /// computer voice, or a Hindi voice reading Chhattisgarhi.
  /// Returns when speech ends.
  static Future<void> speak(
    BuildContext context,
    String Function(AppStrings s) text, {
    String? clipKey,
    Object? token,
  }) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final s = context.strings;
    final outcome = await context.services.voice.speak(
      text,
      context.language,
      slow: context.voiceSettings.slow,
      clipKey: clipKey,
      token: token,
    );
    if (outcome == VoiceOutcome.unavailable) {
      messenger?.showSnackBar(SnackBar(content: Text(s.voiceUnavailable)));
    }
  }

  @override
  State<SpeakerButton> createState() => _SpeakerButtonState();
}

class _SpeakerButtonState extends State<SpeakerButton> {
  final _token = Object();

  @override
  Widget build(BuildContext context) {
    if (!context.voiceSettings.enabled) return const SizedBox.shrink();
    final voice = context.services.voice;
    final s = context.strings;
    return ValueListenableBuilder<Object?>(
      valueListenable: voice.activeToken,
      builder: (context, active, _) {
        final speaking = identical(active, _token);
        return IconButton.filledTonal(
          tooltip: speaking ? s.stopSpeaking : s.listen,
          iconSize: 28,
          constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
          style: IconButton.styleFrom(
            backgroundColor: speaking ? AppColors.forestGreen : AppColors.paleGreen,
            foregroundColor: speaking ? AppColors.white : AppColors.forestGreen,
          ),
          icon: Icon(speaking ? Icons.stop_rounded : Icons.volume_up_rounded),
          onPressed: () => speaking
              ? voice.stop()
              : SpeakerButton.speak(context, widget.text, clipKey: widget.clipKey, token: _token),
        );
      },
    );
  }
}
