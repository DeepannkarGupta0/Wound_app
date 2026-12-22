import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:woundcare_app/app_scope.dart';
import 'package:woundcare_app/data/app_database.dart';
import 'package:woundcare_app/data/app_preferences.dart';
import 'package:woundcare_app/data/care_records_repository.dart';
import 'package:woundcare_app/data/patient_repository.dart';
import 'package:woundcare_app/data/wound_repository.dart';
import 'package:woundcare_app/features/assessment/data/questions/question_set.dart';
import 'package:woundcare_app/domain/risk_tier.dart';
import 'package:woundcare_app/services/model/demo_wound_model_service.dart';
import 'package:woundcare_app/services/model/wound_model_service.dart';
import 'package:woundcare_app/services/session_service.dart';
import 'package:woundcare_app/services/voice_service.dart';

/// Fresh in-memory database built exactly like a new install
/// (v1 tables + every upgrade step). Not encrypted: SQLCipher only runs on
/// the phone; the schema and SQL are identical.
Future<Database> openTestDatabase() {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(
      version: AppDatabase.version,
      singleInstance: false,
      onConfigure: AppDatabase.configure,
      onCreate: AppDatabase.createSchema,
      onUpgrade: AppDatabase.upgrade,
    ),
  );
}

/// Opens [path] at a chosen schema version (for migration tests).
Future<Database> openFileDatabase(String path, int version) {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: version,
      singleInstance: false,
      onConfigure: AppDatabase.configure,
      onCreate: (db, v) async {
        await AppDatabase.createV1(db);
        await AppDatabase.upgrade(db, 1, v);
      },
      onUpgrade: AppDatabase.upgrade,
    ),
  );
}

/// A clock the tests can move forward.
class TestClock {
  DateTime now = DateTime(2026, 12, 1, 10);
  DateTime call() => now;
}

/// Deterministic "random" numbers for ID tests.
class SequenceRandom implements Random {
  SequenceRandom(this.values);
  final List<int> values;
  int _i = 0;
  @override
  int nextInt(int max) => values[_i++ % values.length] % max;
  @override
  double nextDouble() => 0.5;
  @override
  bool nextBool() => true;
}

/// Records what would have been spoken.
class FakeTts implements TtsEngine {
  FakeTts({this.available = const {'en-IN', 'hi-IN'}});
  final Set<String> available;
  final spoken = <(String text, String locale)>[];
  int stops = 0;

  @override
  Future<bool> isAvailable(String locale) async => available.contains(locale);

  /// When set, speak() waits for it — lets tests look at the screen WHILE
  /// a sentence is being spoken.
  Completer<void>? hold;
  bool _speaking = false;

  @override
  Future<void> speak(String text, {required String locale, required double rate}) async {
    spoken.add((text, locale));
    final h = hold;
    if (h == null) return;
    _speaking = true;
    await h.future;
    _speaking = false;
  }

  /// Like the real engine: stop() only ends a sentence that is playing
  /// (VoiceService calls stop() before every new sentence).
  @override
  Future<void> stop() async {
    stops++;
    final h = hold;
    if (_speaking && h != null && !h.isCompleted) h.complete();
  }
}

/// Stand-in for a REAL (non-DEMO) model, used only to test clinical-mode
/// rules. It does not analyse anything either; it just reports isDemo=false.
class FakeClinicalModel implements WoundModelService {
  const FakeClinicalModel();
  @override
  String get modelVersion => 'test-clinical-1';
  @override
  bool get isDemo => false;
  @override
  int get maxInputImages => 1;
  @override
  Future<ModelOutput> analyze(List<Uint8List> jpegImages) async => const ModelOutput(
    detectionConfidence: 0.9,
    imageTier: RiskTier.healing,
    modelVersion: 'test-clinical-1',
    isDemo: false,
  );
}

/// The shipped question file, but marked doctor-approved with an approval
/// record — to test that ONLY such a set can enter a clinical check.
Map<String, dynamic> approvedQuestionJson() {
  final json = jsonDecode(File(QuestionSetLoader.activeAsset).readAsStringSync()) as Map<String, dynamic>;
  json['status'] = 'doctor_approved';
  json['approval'] = {'approved_by': 'Test Doctor (TEST ONLY)', 'approved_on': '2026-12-16'};
  return json;
}

class FakeClips implements ClipPlayer {
  final played = <String>[];
  @override
  Future<bool> play(String assetPath) async {
    played.add(assetPath);
    return true;
  }

  @override
  Future<void> stop() async {}
}

/// A real (tiny) JPEG, so image widgets in tests get valid bytes.
Uint8List testJpeg([int shade = 120]) =>
    img.encodeJpg(img.Image(width: 8, height: 8)..clear(img.ColorRgb8(shade, shade, shade)));

class TestEnv {
  TestEnv(this.db, this.services, this.clock, this.tts);
  final Database db;
  final AppServices services;
  final TestClock clock;
  final FakeTts tts;
}

Future<TestEnv> createTestEnv(
  Database db, {
  Map<String, Object> prefs = const {},
  QuestionSet? questions,
  WoundModelService model = const DemoWoundModelService(delay: Duration.zero),
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final clock = TestClock();
  final patients = PatientRepository(db);
  final tts = FakeTts();
  final services = AppServices(
    preferences: await AppPreferences.load(),
    patients: patients,
    wounds: WoundRepository(db),
    careRecords: CareRecordsRepository(db),
    sessions: SessionService(db, patients, clock: clock.call),
    model: model,
    voice: HybridVoiceService(tts: tts, clips: FakeClips(), catalog: ClipCatalog.empty),
    questions: (set: questions ?? await QuestionSetLoader.load(), error: null),
  );
  return TestEnv(db, services, clock, tts);
}
