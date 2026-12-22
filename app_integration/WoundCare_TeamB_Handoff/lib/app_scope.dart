import 'package:material_ui/material_ui.dart';

import 'data/app_preferences.dart';
import 'data/care_records_repository.dart';
import 'data/models.dart';
import 'data/patient_repository.dart';
import 'data/wound_repository.dart';
import 'features/assessment/data/questions/question_set.dart';
import 'services/assessment_service.dart';
import 'services/model/wound_model_service.dart';
import 'services/session_service.dart';
import 'services/voice_service.dart';

class AppServices {
  AppServices({
    required this.preferences,
    required this.patients,
    required this.wounds,
    required this.careRecords,
    required this.sessions,
    required this.model,
    required this.voice,
    required this.questions,
  }) : assessments = AssessmentService(model, wounds);

  final AppPreferences preferences;
  final PatientRepository patients;
  final WoundRepository wounds;
  final CareRecordsRepository careRecords;
  final SessionService sessions;
  final WoundModelService model;
  final VoiceService voice;
  final AssessmentService assessments;

  /// The validated question set, or the error explaining why it is unusable.
  /// The app still opens if the file is broken, but checks are blocked.
  final ({QuestionSet? set, Object? error}) questions;
}

/// Which patient's records are open, the 15-day lock, and a counter that
/// goes up whenever data changes so screens know to reload.
///
/// All date logic lives in [SessionService]; this class only holds state.
class SessionController extends ChangeNotifier {
  SessionController(this._service, SessionState initial) {
    _apply(initial);
  }

  final SessionService _service;
  Patient? _patient;
  String? _lockedUuid;
  int _revision = 0;

  Patient? get patient => _patient;
  bool get isLocked => _lockedUuid != null;
  int get revision => _revision;

  void _apply(SessionState state) {
    switch (state) {
      case NoSession():
        _patient = null;
        _lockedUuid = null;
      case ActiveSession(:final patient):
        _patient = patient;
        _lockedUuid = null;
      case LockedSession(:final patientUuid):
        _patient = null; // nothing about the patient is kept on screen
        _lockedUuid = patientUuid;
    }
  }

  Future<void> open(Patient patient) async {
    await _service.activate(patient);
    _apply(ActiveSession(patient));
    notifyListeners();
  }

  /// Returns false for a wrong ID (and reveals nothing).
  Future<bool> unlock(String typedId) async {
    final uuid = _lockedUuid;
    if (uuid == null) return false;
    final patient = await _service.unlock(uuid, typedId);
    if (patient == null) return false;
    _apply(ActiveSession(patient));
    notifyListeners();
    return true;
  }

  /// "Switch patient": forget the remembered patient (records stay saved).
  Future<void> switchPatient() async {
    await _service.clear();
    _apply(const NoSession());
    notifyListeners();
  }

  /// App came back to the foreground: lock if 15+ days passed.
  /// Returns true if the session is now locked.
  Future<bool> onResumed() async {
    if (_patient == null) return isLocked;
    final state = await _service.resolve();
    final wasOpen = _patient != null;
    _apply(state);
    if (wasOpen && _patient == null) notifyListeners();
    return isLocked;
  }

  /// App going to the background: inactivity is counted from now.
  Future<void> onPaused() async {
    if (_patient != null) await _service.touch();
  }

  void patientDeleted() {
    _apply(const NoSession());
    notifyListeners();
  }

  /// Call after saving, editing or deleting anything.
  void dataChanged({Patient? updatedPatient}) {
    if (updatedPatient != null) _patient = updatedPatient;
    _revision++;
    if (_patient != null) _service.touch();
    notifyListeners();
  }
}

class VoiceSettings extends ChangeNotifier {
  VoiceSettings(this._prefs);

  final AppPreferences _prefs;

  bool get enabled => _prefs.voiceEnabled;
  bool get slow => _prefs.voiceSlow;

  Future<void> setEnabled(bool value) async {
    await _prefs.setVoiceEnabled(value);
    notifyListeners();
  }

  Future<void> setSlow(bool value) async {
    await _prefs.setVoiceSlow(value);
    notifyListeners();
  }
}

class VoiceStopObserver extends NavigatorObserver {
  VoiceStopObserver(this._voice);
  final VoiceService _voice;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _voice.stop();
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _voice.stop();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _voice.stop();
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});

  final AppServices services;

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => services != oldWidget.services;
}

class SessionScope extends InheritedNotifier<SessionController> {
  const SessionScope({super.key, required SessionController controller, required super.child})
    : super(notifier: controller);
}

class VoiceSettingsScope extends InheritedNotifier<VoiceSettings> {
  const VoiceSettingsScope({super.key, required VoiceSettings settings, required super.child})
    : super(notifier: settings);
}

extension AppScopeContext on BuildContext {
  AppServices get services => dependOnInheritedWidgetOfExactType<ServicesScope>()!.services;

  /// Rebuilds the calling widget when the open patient or their data changes.
  SessionController get session => dependOnInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  /// Same as [session] but without rebuilding — use inside button handlers.
  SessionController get sessionNoListen => getInheritedWidgetOfExactType<SessionScope>()!.notifier!;

  VoiceSettings get voiceSettings => dependOnInheritedWidgetOfExactType<VoiceSettingsScope>()!.notifier!;
}
