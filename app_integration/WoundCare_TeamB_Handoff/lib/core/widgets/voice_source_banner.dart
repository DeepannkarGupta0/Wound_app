import 'package:material_ui/material_ui.dart';

import '../../app_scope.dart';
import '../../services/voice_service.dart';
import '../l10n/language_scope.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// Small banner near the bottom of the screen, shown ONLY while something is
/// being spoken, saying exactly what the user is hearing:
///  * an approved human recording,
///  * the phone's computer voice (text-to-speech) — not a recording, or
///  * a Hindi computer voice reading Chhattisgarhi text — no native recording.
/// It also has a Stop button. Placed once, above every page (MaterialApp.builder).
class VoiceSourceBanner extends StatelessWidget {
  const VoiceSourceBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final voice = context.services.voice;
    return ValueListenableBuilder<VoiceOutcome?>(
      valueListenable: voice.activeSource,
      builder: (context, source, _) {
        if (source == null || source == VoiceOutcome.unavailable) return const SizedBox.shrink();
        final s = context.strings;
        final (IconData icon, String text, Color bg) = switch (source) {
          VoiceOutcome.recording => (Icons.mic_rounded, s.voiceSourceRecording, AppColors.paleGreen),
          VoiceOutcome.tts => (Icons.smart_toy_outlined, s.voiceSourceTts, AppColors.paleGreen),
          _ => (Icons.translate_rounded, s.voiceHindiForChhattisgarhi, AppColors.warningAmber),
        };
        // Bottom of the screen, above the full-width main button (same
        // offset as snackbars), so it never hides the page title, the
        // Listen button or the screen's main action.
        return SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpacing.sm, AppSpacing.sm, AppSpacing.sm, 96),
              child: Semantics(
                liveRegion: true,
                child: Material(
                  color: bg,
                  elevation: 2,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AppSpacing.maxContentWidth),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.xs, AppSpacing.xs),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, color: AppColors.ink, size: 22),
                          const SizedBox(width: AppSpacing.sm),
                          Flexible(child: Text(text, style: Theme.of(context).textTheme.bodyMedium)),
                          // No `tooltip:` here — this banner sits outside the
                          // Navigator's Overlay (MaterialApp.builder), and
                          // tooltips need an Overlay. The Semantics label keeps
                          // it accessible to screen readers.
                          Semantics(
                            button: true,
                            label: s.stopSpeaking,
                            child: IconButton(
                              icon: const Icon(Icons.stop_rounded, color: AppColors.ink),
                              onPressed: voice.stop,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
