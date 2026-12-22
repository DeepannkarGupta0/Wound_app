import 'package:material_ui/material_ui.dart';

import 'app_scope.dart';
import 'core/l10n/app_language.dart';
import 'core/l10n/language_scope.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/voice_source_banner.dart';
import 'features/onboarding/lock_screen.dart';
import 'features/onboarding/welcome_screens.dart';
import 'features/shell/app_shell.dart';
import 'services/session_service.dart';

class WoundCareApp extends StatefulWidget {
  const WoundCareApp({super.key, required this.services, this.initialSession = const NoSession()});

  final AppServices services;
  final SessionState initialSession;

  @override
  State<WoundCareApp> createState() => _WoundCareAppState();
}

class _WoundCareAppState extends State<WoundCareApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();
  late final SessionController _session = SessionController(widget.services.sessions, widget.initialSession);
  late final VoiceSettings _voiceSettings = VoiceSettings(widget.services.preferences);
  late final LanguageController _language = LanguageController(
    widget.services.preferences.language ?? AppLanguage.english,
    onChanged: _onLanguageChanged,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Background → remember the time; foreground → apply the 15-day lock.
  /// If the lock applies, every open page (which may show medical
  /// information) is closed before the lock screen appears.
  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state == AppLifecycleState.paused) {
      widget.services.voice.stop();
      await _session.onPaused();
    } else if (state == AppLifecycleState.resumed) {
      final locked = await _session.onResumed();
      if (locked) _navigatorKey.currentState?.popUntil((r) => r.isFirst);
    }
  }

  /// Saves the language on the phone, and as the open patient's preference.
  Future<void> _onLanguageChanged(AppLanguage language) async {
    final services = widget.services;
    await services.preferences.setLanguage(language);
    final patient = _session.patient;
    if (patient != null && patient.language != language) {
      final updated = await services.patients.update(patient.copyWith(language: language));
      _session.dataChanged(updatedPatient: updated);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.dispose();
    _voiceSettings.dispose();
    _language.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ServicesScope(
      services: widget.services,
      child: LanguageScope(
        controller: _language,
        child: VoiceSettingsScope(
          settings: _voiceSettings,
          child: SessionScope(
            controller: _session,
            child: MaterialApp(
              navigatorKey: _navigatorKey,
              title: 'WoundCare',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light(),
              navigatorObservers: [VoiceStopObserver(widget.services.voice)],
              // Respect the phone's font-size setting, but cap it so screens
              // stay usable on small displays.
              builder: (context, child) => MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Stack(children: [child!, const VoiceSourceBanner()]),
              ),
              home: _RootGate(languageAlreadyChosen: widget.services.preferences.language != null),
            ),
          ),
        ),
      ),
    );
  }
}

/// Decides the first screen: language choice (first launch only) →
/// lock (15+ days idle) → Welcome (no patient) → main app.
class _RootGate extends StatefulWidget {
  const _RootGate({required this.languageAlreadyChosen});

  final bool languageAlreadyChosen;

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  late bool _languageChosen = widget.languageAlreadyChosen;

  @override
  Widget build(BuildContext context) {
    if (!_languageChosen) {
      return LanguageSelectScreen(
        onConfirmed: () async {
          final language = LanguageScope.of(context);
          await language.setLanguage(language.value); // saves the choice
          setState(() => _languageChosen = true);
        },
      );
    }
    final session = context.session;
    if (session.isLocked) return const LockScreen();
    return session.patient == null ? const WelcomeScreen() : const AppShell();
  }
}
