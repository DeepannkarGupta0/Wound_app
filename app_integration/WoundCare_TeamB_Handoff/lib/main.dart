import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'app_scope.dart';
import 'data/app_database.dart';
import 'data/app_preferences.dart';
import 'data/care_records_repository.dart';
import 'data/patient_repository.dart';
import 'data/wound_repository.dart';
import 'features/assessment/data/questions/question_set.dart';
import 'services/model/real_wound_model_service.dart';
import 'services/session_service.dart';
import 'services/voice_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final preferences = await AppPreferences.load();
  final database = await AppDatabase.openEncrypted();
  final patients = PatientRepository(database);
  final sessions = SessionService(database, patients);

  ({QuestionSet? set, Object? error}) questions;
  try {
    questions = (set: await QuestionSetLoader.load(), error: null);
  } catch (e) {
    questions = (set: null, error: e);
  }

  final services = AppServices(
    preferences: preferences,
    patients: patients,
    wounds: WoundRepository(database),
    careRecords: CareRecordsRepository(database),
    sessions: sessions,
    // ▼ MODEL INTEGRATION POINT — real on-device TWA ONNX pipeline
    //   (docs/MODEL_INTEGRATION.md). Patient labels: Recovering / Not Recovering.
    model: RealWoundModelService(),
    voice: HybridVoiceService(tts: FlutterTtsEngine(), clips: NativeClipPlayer(), catalog: await ClipCatalog.load()),
    questions: questions,
  );

  // Remembered patient? Straight to Home, or the ID lock after 15 days.
  final initialSession = await sessions.resolve();

  runApp(WoundCareApp(services: services, initialSession: initialSession));
}
