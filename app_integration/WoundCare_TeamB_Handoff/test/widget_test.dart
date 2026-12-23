import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:woundcare_app/app.dart';
import 'package:woundcare_app/core/l10n/app_language.dart';
import 'package:woundcare_app/data/models.dart';
import 'package:woundcare_app/domain/body_region.dart';
import 'package:woundcare_app/domain/image_quality.dart';
import 'package:woundcare_app/domain/patient_id.dart';
import 'package:woundcare_app/features/assessment/assessment_draft.dart';
import 'package:woundcare_app/features/assessment/data/questions/question_set.dart';
import 'package:woundcare_app/features/assessment/symptom_questions_screen.dart';
import 'package:woundcare_app/services/assessment_service.dart';
import 'package:woundcare_app/services/session_service.dart';

import 'test_helpers.dart';

void main() {
  late Database db;
  late TestEnv env;
  late QuestionSet questions;

  // Loaded once, outside the widget tests' fake clock (real file reads
  // never finish inside it).
  setUpAll(() async => questions = await QuestionSetLoader.load());

  setUp(() async {
    db = await openTestDatabase();
    env = await createTestEnv(db, prefs: {'language': 'en'}, questions: questions);
  });
  tearDown(() => db.close());

  Future<void> pumpApp(WidgetTester tester, {SessionState session = const NoSession()}) async {
    tester.view.physicalSize = const Size(1080, 2600);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(WoundCareApp(services: env.services, initialSession: session));
    await tester.pumpAndSettle();
  }

  /// Registers a patient in the database and opens the app on their Home.
  Future<Patient> openAs(WidgetTester tester, String name) async {
    final p = await env.services.patients.register(
      name: name,
      age: 50,
      village: 'Arang',
      language: AppLanguage.english,
    );
    await env.services.sessions.activate(p);
    await pumpApp(tester, session: ActiveSession(p));
    return p;
  }

  Future<int> saveCheck(Patient p, {BodyRegion region = BodyRegion.leftFoot, int? woundId, int photos = 1}) async {
    final out = await env.services.assessments.run(
      patientId: p.id,
      photos: [
        for (var i = 0; i < photos; i++)
          CapturedPhoto(
            jpeg: testJpeg(),
            quality: const QualityReport(issues: []),
          ),
      ],
      primaryIndex: 0,
      questionSet: env.services.questions.set!,
      answers: const {'heat_or_swelling': false, 'pus_odour_fever': false, 'diabetes_or_numbness': false},
      woundId: woundId,
      newRegion: woundId == null ? region : null,
    );
    return (out as Saved).assessmentId;
  }

  Future<void> scrollTo(WidgetTester tester, Finder f) =>
      tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);

  testWidgets('new patient: language → details → consent → 6-digit ID → Home, remembered after restart', (
    tester,
  ) async {
    env = await createTestEnv(db, questions: questions); // first launch: no language saved yet
    await pumpApp(tester);

    expect(find.text('Choose your language'), findsWidgets);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('New patient'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter the name.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Sunita');
    await tester.enterText(find.widgetWithText(TextFormField, 'Age (years)'), '58');
    await tester.enterText(find.widgetWithText(TextFormField, 'Village'), 'Arang');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await scrollTo(tester, find.textContaining('not a medical diagnosis'));
    expect(await db.query('patients'), isEmpty, reason: 'nothing saved before consent');
    await tester.tap(find.text('I understand and agree'));
    await tester.pumpAndSettle();

    final number = (await db.query('patients')).single['patient_number']! as String;
    expect(number, matches(RegExp(r'^[0-9]{6}$')));
    expect(find.text(PatientId.format(number)), findsOneWidget);
    await tester.tap(find.text('Go to home'));
    await tester.pumpAndSettle();
    expect(find.text('Namaste, Sunita'), findsOneWidget);

    // "Restart": a new app instance resolves the remembered session.
    final resumed = await env.services.sessions.resolve();
    expect(resumed, isA<ActiveSession>());
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, session: resumed);
    expect(find.text('Namaste, Sunita'), findsOneWidget);
  });

  testWidgets('returning patient: short ID, unknown ID, then real ID', (tester) async {
    final p = await env.services.patients.register(
      name: 'Mohan',
      age: 70,
      village: 'Kurud',
      language: AppLanguage.english,
    );
    await pumpApp(tester);
    await tester.tap(find.text('Already registered'));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.number);
    await tester.enterText(find.byType(TextField), '1234567');
    expect(field.controller!.text, '123456');
    await tester.enterText(find.byType(TextField), '12a34');
    expect(field.controller!.text, '1234');

    await tester.enterText(find.byType(TextField), '12345');
    await tester.tap(find.text('Open my records'));
    await tester.pumpAndSettle();
    expect(find.text('Please type the 6-digit Patient ID.'), findsOneWidget);

    final other = p.patientNumber == '000000' ? '000001' : '000000';
    await tester.enterText(find.byType(TextField), other);
    await tester.tap(find.text('Open my records'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No record with this number'), findsOneWidget);
    expect(find.text('Register as a new patient'), findsOneWidget);

    await tester.enterText(find.byType(TextField), p.patientNumber);
    await tester.tap(find.text('Open my records'));
    await tester.pumpAndSettle();
    expect(find.text('Namaste, Mohan'), findsOneWidget);
  });

  testWidgets('after 15 idle days the ID lock shows no patient data', (tester) async {
    final p = await env.services.patients.register(
      name: 'Kamla',
      age: 66,
      village: 'Raipur',
      language: AppLanguage.english,
    );
    await env.services.sessions.activate(p);
    env.clock.now = env.clock.now.add(const Duration(days: 16));
    final state = await env.services.sessions.resolve();
    expect(state, isA<LockedSession>());

    await pumpApp(tester, session: state);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.textContaining('Kamla'), findsNothing);

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.keyboardType, TextInputType.number);
    await tester.enterText(find.byType(TextField), '${p.patientNumber}9');
    expect(field.controller!.text, p.patientNumber);
    await tester.enterText(find.byType(TextField), p.patientNumber.substring(0, 5));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('does not match'), findsOneWidget);
    expect(find.textContaining('Kamla'), findsNothing);

    final wrong = p.patientNumber == '000000' ? '000001' : '000000';
    await tester.enterText(find.byType(TextField), wrong);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('does not match'), findsOneWidget);
    expect(find.textContaining('Kamla'), findsNothing);

    await tester.enterText(find.byType(TextField), p.patientNumber);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Namaste, Kamla'), findsOneWidget);
  });

  testWidgets('new wound: body diagram → photos screen → camera error with retry', (tester) async {
    await openAs(tester, 'Asha');
    await tester.tap(find.text('Check my wound'));
    await tester.pumpAndSettle();

    expect(find.text('Where is the new wound?'), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Left heel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Selected: Left heel'), findsOneWidget);
    await scrollTo(tester, find.text('Continue'));
    await tester.tap(find.text('Continue'));
    // No camera driver in tests: wait past the 10 s camera timeout.
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.textContaining('Wound photos'), findsOneWidget);
    expect(find.text('The camera could not be started on this device.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('existing wounds: choose one, or add a new wound', (tester) async {
    final p = await openAs(tester, 'Ravi');
    await saveCheck(p, region: BodyRegion.rightFoot);
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, session: ActiveSession(p));

    expect(find.text('Add a new wound'), findsOneWidget);
    await tester.tap(find.text('Check my wound'));
    await tester.pumpAndSettle();
    expect(find.text('Which wound?'), findsOneWidget);
    expect(find.text('Right foot'), findsOneWidget);
    await tester.tap(find.text('Add a new wound'));
    await tester.pumpAndSettle();
    expect(find.text('Where is the new wound?'), findsOneWidget);
  });

  testWidgets('4-photo check: questions from config → urgent result, DEMO, photo 2 analysed', (tester) async {
    await openAs(tester, 'Geeta');
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => SymptomQuestionsScreen(
          draft: AssessmentDraft(
            target: const AssessmentTarget.newWound(BodyRegion.leftHeel),
            photos: [
              for (var i = 0; i < 4; i++)
                CapturedPhoto(
                  jpeg: testJpeg(30 * i + 40),
                  quality: const QualityReport(issues: []),
                ),
            ],
            primaryIndex: 1,
            onFinished: () => navigator.popUntil((r) => r.isFirst),
            onRetake: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Question text comes from the JSON configuration.
    expect(find.text('Is there pus or a bad smell from the wound, or do you have a fever?'), findsOneWidget);
    // DEMO testing with draft questions is clearly labelled as such.
    expect(find.textContaining('DEMO testing — these questions are drafts'), findsOneWidget);
    Future<void> answer(String label, int index) async {
      final f = find.text(label).at(index);
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pump();
    }

    await answer('No', 0);
    await answer('Yes', 1); // pus / odour / fever
    await answer('No', 2);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.text('Not Recovering'), findsOneWidget); // 2-label patient output; symptom rule overrides DEMO Tier 1
    expect(find.textContaining('DEMO'), findsWidgets);
    expect(find.textContaining('not a medical diagnosis'), findsOneWidget);
    // DEMO must never imply the photo was analysed.
    expect(find.textContaining('your photos were NOT analysed'), findsOneWidget);
    await scrollTo(tester, find.textContaining('DEMO: no photo was analysed'));
    expect(find.textContaining('was checked by the model'), findsNothing);
    expect(find.byIcon(Icons.memory_rounded), findsNothing);
    expect(find.text('Photo 4'), findsOneWidget);
    expect((await db.query('assessment_photos')).length, 4);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Left heel'), findsWidgets); // the new wound is listed on Home
    // …and its tier is labelled DEMO on the Home wound card and report list.
    expect(find.text('DEMO'), findsWidgets);
  });

  testWidgets('CLINICAL model with DRAFT questions: the check is blocked before any answer', (tester) async {
    env = await createTestEnv(db, prefs: {'language': 'en'}, questions: questions, model: const FakeClinicalModel());
    await openAs(tester, 'Clinic');
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => SymptomQuestionsScreen(
          draft: AssessmentDraft(
            target: const AssessmentTarget.newWound(BodyRegion.leftHeel),
            photos: [
              CapturedPhoto(
                jpeg: testJpeg(),
                quality: const QualityReport(issues: []),
              ),
            ],
            primaryIndex: 0,
            onFinished: () {},
            onRetake: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('have not been approved by the doctors'), findsOneWidget);
    expect(find.text('Yes'), findsNothing, reason: 'no questions can be answered');
    expect(find.text('Continue'), findsNothing);
    expect(await db.query('assessments'), isEmpty);
  });

  testWidgets('while speaking, a banner says it is the phone voice, not a recording', (tester) async {
    await openAs(tester, 'Ravi');
    env.tts.hold = Completer<void>();
    await tester.tap(find.byTooltip('Listen').first);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Phone voice (computer-generated) — not a human recording'), findsOneWidget);
    await tester.tap(find.byTooltip('Stop').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Phone voice'), findsNothing);
  });

  testWidgets('wound history: medicines (kept when changed) and doctor visits', (tester) async {
    final p = await openAs(tester, 'Lata');
    await saveCheck(p, region: BodyRegion.leftCalf);
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, session: ActiveSession(p));

    await tester.tap(find.text('Back of left leg').first);
    await tester.pumpAndSettle();
    expect(find.text('Check this wound'), findsOneWidget);

    await tester.tap(find.text('Medicines'));
    await tester.pumpAndSettle();
    expect(find.text('No medicines written for this wound.'), findsOneWidget);
    await tester.tap(find.text('Add medicine'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Medicine name'), 'Cream A');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Cream A'), findsOneWidget);
    await tester.tap(find.text('Medicine changed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Medicine changed').last); // confirm button
    await tester.pumpAndSettle();
    expect(find.text('Changed'), findsOneWidget);
    expect(find.text('Cream A'), findsOneWidget, reason: 'old entry is kept');

    await tester.pump(const Duration(seconds: 5)); // let the "Saved." message close
    await tester.pumpAndSettle();
    await tester.tap(find.text('Doctor visits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add doctor visit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Write what the doctor saw or the advice given.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Advice given'), 'Keep the foot dry');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Keep the foot dry'), findsOneWidget);
  });

  testWidgets('trash: move a report to trash and restore it', (tester) async {
    final p = await openAs(tester, 'Meena');
    final id = await saveCheck(p, region: BodyRegion.chest);
    await tester.pumpWidget(const SizedBox());
    await pumpApp(tester, session: ActiveSession(p));

    await scrollTo(tester, find.text('Previous reports'));
    await tester.tap(find.text('Chest').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move to trash bin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to trash bin').last);
    await tester.pumpAndSettle();
    expect((await env.services.wounds.assessmentById(id))!.deletedAt, isNotNull);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Trash bin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();
    expect(find.text('The trash bin is empty.'), findsOneWidget);
    expect((await env.services.wounds.assessmentById(id))!.deletedAt, isNull);
  });

  testWidgets('profile: language change is saved; switch patient returns to Welcome', (tester) async {
    final p = await openAs(tester, 'Mohan');
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text(PatientId.format(p.patientNumber)), findsOneWidget);

    await tester.tap(find.text('Change language'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('छत्तीसगढ़ी'));
    await tester.pumpAndSettle();
    expect(find.text('मोर प्रोफ़ाइल'), findsOneWidget);
    expect((await env.services.patients.findByUuid(p.uuid))!.language, AppLanguage.chhattisgarhi);

    await tester.tap(find.text('दूसर मरीज'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('दूसर मरीज').last);
    await tester.pumpAndSettle();
    expect(find.text('नवा मरीज'), findsOneWidget); // Welcome, in Chhattisgarhi
    expect(await env.services.sessions.resolve(), isA<NoSession>());
  });

  const lettersOnly = 'Please use letters and spaces only. Numbers and symbols are not allowed.';
  String fieldText(WidgetTester tester, Finder f) => tester.widget<TextFormField>(f).controller!.text;

  testWidgets('registration: name and village refuse digits, symbols and emojis, typed or pasted', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('New patient'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Name');
    final village = find.widgetWithText(TextFormField, 'Village');

    await tester.enterText(name, ' Ram@ 1  Kumar😀');
    await tester.pump();
    expect(fieldText(tester, name), 'Ram Kumar');
    expect(find.text(lettersOnly), findsOneWidget);
    await tester.enterText(name, 'Ram Kumar ');
    await tester.pump();
    expect(find.text(lettersOnly), findsNothing);

    await tester.enterText(village, 'आरंग#७ ३');
    await tester.pump();
    expect(fieldText(tester, village), 'आरंग ');
    expect(find.text(lettersOnly), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextFormField, 'Age (years)'), '60');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('I understand and agree'));
    await tester.tap(find.text('I understand and agree'));
    await tester.pumpAndSettle();
    final row = (await db.query('patients')).single;
    expect(row['name'], 'Ram Kumar');
    expect(row['village'], 'आरंग');
  });

  testWidgets('edit profile: an old invalid name is kept until fixed; invalid values cannot be saved', (tester) async {
    final p = await openAs(tester, 'Ram@7');
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit profile'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Name');
    expect(fieldText(tester, name), 'Ram@7', reason: 'stored value is shown as is, not rewritten');

    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(find.text(lettersOnly), findsOneWidget);
    expect((await env.services.patients.findByUuid(p.uuid))!.name, 'Ram@7');

    await tester.enterText(name, 'सुनीता  देवी 9!');
    await tester.pump();
    expect(fieldText(tester, name), 'सुनीता देवी ');
    await tester.tap(find.text('Save profile'));
    await tester.pumpAndSettle();
    expect(find.text('Profile saved.'), findsOneWidget);
    final saved = (await env.services.patients.findByUuid(p.uuid))!;
    expect(saved.name, 'सुनीता देवी');
    expect(saved.village, 'Arang');
  });

  testWidgets('about: developer credits, DEMO model status and disclaimer', (tester) async {
    await openAs(tester, 'Ravi');
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About this app'));
    await tester.pumpAndSettle();
    expect(find.text('App to Document and Enhance Wound Recovery'), findsOneWidget);
    expect(find.text('Designed & developed by'), findsOneWidget);
    expect(find.text('Aradhy Dwivedi'), findsOneWidget);
    expect(find.text('Sakshi Patel'), findsOneWidget);
    expect(find.text('DEMO — not connected to the real AI model yet'), findsOneWidget);
    expect(find.text('2.0.5 (7)'), findsOneWidget); // same as pubspec.yaml
    await scrollTo(tester, find.textContaining('not a medical diagnosis'));
  });

  testWidgets('listen button speaks the screen in the chosen language', (tester) async {
    await openAs(tester, 'Ravi');
    await tester.tap(find.byTooltip('Listen').first);
    await tester.pumpAndSettle();
    expect(env.tts.spoken.single.$2, 'en-IN');
    expect(env.tts.spoken.single.$1, contains('Check my wound'));
  });
}
