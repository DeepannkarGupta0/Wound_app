import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:woundcare_app/core/l10n/app_language.dart';
import 'package:woundcare_app/data/care_records_repository.dart';
import 'package:woundcare_app/data/models.dart';
import 'package:woundcare_app/data/patient_repository.dart';
import 'package:woundcare_app/data/wound_repository.dart';
import 'package:woundcare_app/domain/body_region.dart';
import 'package:woundcare_app/domain/image_quality.dart';
import 'package:woundcare_app/domain/patient_id.dart';
import 'package:woundcare_app/domain/risk_tier.dart';
import 'package:woundcare_app/features/assessment/data/questions/question_set.dart';
import 'package:woundcare_app/services/assessment_service.dart';
import 'package:woundcare_app/services/model/demo_wound_model_service.dart';
import 'package:woundcare_app/services/session_service.dart';

import 'test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Database db;
  late PatientRepository patients;
  late WoundRepository wounds;
  late CareRecordsRepository care;
  late AssessmentService service;
  late QuestionSet questions;

  setUpAll(() async => questions = await QuestionSetLoader.load());

  setUp(() async {
    db = await openTestDatabase();
    patients = PatientRepository(db);
    wounds = WoundRepository(db);
    care = CareRecordsRepository(db);
    service = AssessmentService(const DemoWoundModelService(delay: Duration.zero), wounds);
  });
  tearDown(() => db.close());

  const urgent = {'heat_or_swelling': false, 'pus_odour_fever': true, 'diabetes_or_numbness': true};
  const calm = {'heat_or_swelling': false, 'pus_odour_fever': false, 'diabetes_or_numbness': false};
  const ok = QualityReport(issues: []);
  List<CapturedPhoto> photos(int n) => [
    for (var i = 0; i < n; i++) CapturedPhoto(jpeg: testJpeg(40 * i + 20), quality: ok),
  ];

  Future<int> count(String table) async => (await db.rawQuery('SELECT COUNT(*) AS n FROM $table')).first['n']! as int;

  Future<Patient> newPatient([String name = 'Test']) =>
      patients.register(name: name, age: 60, village: 'Gram', language: AppLanguage.hindi);

  Future<int> check(
    Patient p, {
    int? woundId,
    BodyRegion? region,
    int n = 1,
    int primary = 0,
    Map<String, bool> answers = calm,
  }) async => ((await service.run(
    patientId: p.id,
    photos: photos(n),
    primaryIndex: primary,
    questionSet: questions,
    answers: answers,
    woundId: woundId,
    newRegion: region,
  )) as Saved).assessmentId;

  group('patients', () {
    test('register gives a 6-digit ID (string) and a UUID; lookup works', () async {
      final p = await newPatient(' Ramesh ');
      expect(p.patientNumber, matches(RegExp(r'^[0-9]{6}$')));
      expect(p.uuid, hasLength(36));
      expect(p.name, 'Ramesh');
      expect((await patients.findByNumber(p.patientNumber))?.id, p.id);
      expect((await patients.findByUuid(p.uuid))?.id, p.id);
      expect(await patients.findByNumber('12345'), isNull);
    });

    test('IDs never collide on one phone (200 patients)', () async {
      final ids = <String>{};
      for (var i = 0; i < 200; i++) {
        ids.add((await newPatient('P$i')).patientNumber);
      }
      expect(ids.length, 200);
    });
  });

  group('migration v1 → v2 keeps every record', () {
    test('patients, wounds, assessments and photos survive; old ID still works', () async {
      final dir = await Directory.systemTemp.createTemp('woundcare_migration');
      final path = '${dir.path}/legacy.db';
      final jpeg = testJpeg(90);

      // ---- build a v1 database exactly as v1 shipped ----
      final v1 = await openFileDatabase(path, 1);
      final now = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      final pid = await v1.insert('patients', {
        'patient_number': '9876543210',
        'name': 'Old Patient',
        'age': 70,
        'village': 'Kurud',
        'language': 'hi',
        'consent_at': now,
        'created_at': now,
        'updated_at': now,
      });
      final wid = await v1.insert('wounds', {
        'patient_id': pid,
        'body_region': 'left_heel',
        'body_side': 'back',
        'created_at': now,
        'updated_at': now,
      });
      final photoId = await v1.insert('photos', {'jpeg': jpeg, 'created_at': now});
      final aid = await v1.insert('assessments', {
        'wound_id': wid,
        'photo_id': photoId,
        'taken_at': now,
        'quality_status': 'passed',
        'model_version': 'demo-0.1',
        'model_is_demo': 1,
        'model_result': '{}',
        'heat_or_swelling': 0,
        'pus_odour_fever': 1,
        'diabetes_numbness': 0,
        'final_tier': 3,
        'recommended_action': 'tier_3_action',
        'updated_at': now,
      });
      await v1.close();

      // ---- open with v2: the upgrade runs ----
      final v2 = await openFileDatabase(path, 2);
      addTearDown(() async {
        await v2.close();
        await dir.delete(recursive: true);
      });
      final repoP = PatientRepository(v2);
      final repoW = WoundRepository(v2);

      final migrated = (await repoP.findByNumber('9876543210'))!; // legacy ID still opens records
      expect(migrated.name, 'Old Patient');
      expect(migrated.legacyPatientNumber, '9876543210');
      expect(migrated.patientNumber, matches(RegExp(r'^[0-9]{6}$')));
      expect(migrated.uuid, hasLength(36));
      expect((await repoP.findByNumber(migrated.patientNumber))?.id, pid);

      final w = (await repoW.activeWounds(pid)).single;
      expect(w.region, BodyRegion.leftHeel);
      expect(w.latestTier, RiskTier.urgent);

      final a = (await repoW.assessmentById(aid))!;
      expect(a.answers, {'heat_or_swelling': false, 'pus_odour_fever': true, 'diabetes_or_numbness': false});
      expect(a.questionSetVersion, '1.0.0-draft');
      expect(a.finalTier, RiskTier.urgent);

      final linked = await repoW.assessmentPhotos(aid);
      expect(linked.single.photoId, photoId);
      expect(linked.single.isPrimary && linked.single.analysedByModel, isTrue);
      expect(await repoW.photo(photoId), jpeg);

      final fk = await v2.rawQuery('PRAGMA foreign_key_check');
      expect(fk, isEmpty, reason: 'foreign keys must stay valid');
      expect(await v2.getVersion(), 2);
    });
  });

  group('assessments with up to four photos', () {
    test('DEMO: saves 4 photos in order, keeps the main photo, and marks NO photo as analysed', () async {
      final p = await newPatient();
      final id = await check(p, region: BodyRegion.leftFoot, n: 4, primary: 2, answers: urgent);
      final a = (await wounds.assessmentById(id))!;
      final list = await wounds.assessmentPhotos(id);
      expect(list.map((x) => x.position), [0, 1, 2, 3]);
      expect(list.where((x) => x.isPrimary).single.position, 2);
      expect(list.where((x) => x.analysedByModel), isEmpty, reason: 'DEMO never analyses a photo');
      expect(a.analysedPhotoId, list[2].photoId, reason: 'photo_id falls back to the main photo');
      expect(a.finalTier, RiskTier.urgent); // pus/fever overrides DEMO Tier 1
      expect(a.isDemo, isTrue);
      final result = jsonDecode((await db.query('assessments')).single['model_result']! as String);
      expect(result['analysed_photo_position'], isNull);
      expect(result['photos_analysed'], isFalse);
      expect(result['is_demo'], isTrue);
      // The wound summary (Home cards) knows its latest tier is DEMO.
      expect((await wounds.activeWounds(p.id)).single.latestIsDemo, isTrue);
    });

    test('CLINICAL model + approved questions: the main photo is the one analysed', () async {
      final p = await newPatient();
      final approved = QuestionSet.fromJson(approvedQuestionJson());
      final clinical = AssessmentService(const FakeClinicalModel(), wounds);
      final out = await clinical.run(
        patientId: p.id,
        photos: photos(4),
        primaryIndex: 2,
        questionSet: approved,
        answers: urgent,
        newRegion: BodyRegion.leftFoot,
      );
      final id = (out as Saved).assessmentId;
      final a = (await wounds.assessmentById(id))!;
      final list = await wounds.assessmentPhotos(id);
      expect(list.where((x) => x.analysedByModel).single.position, 2);
      expect(a.analysedPhotoId, list[2].photoId);
      expect(a.isDemo, isFalse);
      expect(a.finalTier, RiskTier.urgent);
      final result = jsonDecode((await db.query('assessments')).single['model_result']! as String);
      expect(result['analysed_photo_position'], 2);
      expect(result['photos_analysed'], isTrue);
      expect((await wounds.activeWounds(p.id)).single.latestIsDemo, isFalse);
    });

    test('CLINICAL model + DRAFT questions is blocked: nothing analysed or saved', () async {
      final p = await newPatient();
      expect(questions.isDoctorApproved, isFalse, reason: 'shipped set is a draft');
      final clinical = AssessmentService(const FakeClinicalModel(), wounds);
      expect(clinical.mode, AssessmentMode.clinical);
      expect(clinical.canRunWith(questions), isFalse);
      await expectLater(
        clinical.run(
          patientId: p.id,
          photos: photos(2),
          primaryIndex: 0,
          questionSet: questions,
          answers: urgent,
          newRegion: BodyRegion.chest,
        ),
        throwsA(isA<ClinicalUseBlocked>()),
      );
      for (final t in ['wounds', 'assessments', 'assessment_photos', 'photos']) {
        expect(await count(t), 0, reason: t);
      }
    });

    test('DEMO mode may use draft questions (development testing)', () async {
      expect(service.mode, AssessmentMode.demo);
      expect(service.canRunWith(questions), isTrue);
    });

    test('refuses 0 or 5 photos, and photos that failed the quality check', () async {
      final p = await newPatient();
      Future<void> run(List<CapturedPhoto> ph) => service.run(
        patientId: p.id,
        photos: ph,
        primaryIndex: 0,
        questionSet: questions,
        answers: calm,
        newRegion: BodyRegion.head,
      );
      expect(() => run([]), throwsArgumentError);
      expect(() => run(photos(5)), throwsArgumentError);
      expect(
        () => run([
          CapturedPhoto(
            jpeg: testJpeg(),
            quality: const QualityReport(issues: [QualityIssue.blurry]),
          ),
        ]),
        throwsArgumentError,
      );
      expect(await count('photos'), 0);
    });

    test('saves question-set version and answers by question ID', () async {
      final p = await newPatient();
      final a = (await wounds.assessmentById(await check(p, region: BodyRegion.chest, answers: urgent)))!;
      expect(a.questionSetVersion, questions.version);
      expect(a.answers, urgent);
    });
  });

  group('multiple wounds stay independent', () {
    test('reports, medicines and doctor notes never mix between wounds', () async {
      final p = await newPatient();
      final a1 = await check(p, region: BodyRegion.leftFoot);
      final foot = (await wounds.assessmentById(a1))!.woundId;
      final a2 = await check(p, region: BodyRegion.lowerBack, n: 2);
      final back = (await wounds.assessmentById(a2))!.woundId;
      await check(p, woundId: foot); // second report for the foot

      await care.addMedication(
        woundId: foot,
        name: 'Dressing gel',
        startDate: DateTime(2026, 12, 1),
        enteredBy: EnteredBy.healthWorker,
      );
      await care.addDoctorNote(
        woundId: back,
        visitDate: DateTime(2026, 12, 2),
        observations: 'Redness',
        enteredBy: EnteredBy.patientOrCaregiver,
      );

      expect((await wounds.activeWounds(p.id)).length, 2);
      expect((await wounds.assessmentsForWound(foot)).length, 2);
      expect((await wounds.assessmentsForWound(back)).length, 1);
      expect((await care.medicationsForWound(foot)).single.name, 'Dressing gel');
      expect(await care.medicationsForWound(back), isEmpty);
      expect(await care.doctorNotesForWound(foot), isEmpty);
      expect((await care.doctorNotesForWound(back)).single.observations, 'Redness');
    });

    test('timeline is chronological', () async {
      final p = await newPatient();
      final first = await check(p, region: BodyRegion.rightHeel);
      final w = (await wounds.assessmentById(first))!.woundId;
      await check(p, woundId: w);
      await check(p, woundId: w);
      final list = await wounds.assessmentsForWound(w);
      expect(list.first.id, first);
      for (var i = 1; i < list.length; i++) {
        expect(list[i].takenAt.isBefore(list[i - 1].takenAt), isFalse);
      }
    });
  });

  group('medication history and doctor notes', () {
    test('changing a medicine keeps the old entry', () async {
      final p = await newPatient();
      final w = (await wounds.assessmentById(await check(p, region: BodyRegion.leftCalf)))!.woundId;
      final m1 = await care.addMedication(
        woundId: w,
        name: 'Old cream',
        startDate: DateTime(2026, 11, 1),
        enteredBy: EnteredBy.patientOrCaregiver,
      );
      await care.endMedication(m1, MedicationStatus.changed, DateTime(2026, 12, 1));
      await care.addMedication(
        woundId: w,
        name: 'New cream',
        instructions: 'Twice a day',
        startDate: DateTime(2026, 12, 1),
        enteredBy: EnteredBy.healthWorker,
      );
      final list = await care.medicationsForWound(w);
      expect(list.map((m) => m.name), ['New cream', 'Old cream']);
      expect(list.last.status, MedicationStatus.changed);
      expect(list.last.endDate, DateTime(2026, 12, 1));
      expect(list.first.status, MedicationStatus.active);
      expect(
        () => care.addMedication(woundId: w, name: '  ', startDate: DateTime.now(), enteredBy: EnteredBy.healthWorker),
        throwsArgumentError,
      );
    });

    test('doctor note needs observations or advice; older notes are kept', () async {
      final p = await newPatient();
      final w = (await wounds.assessmentById(await check(p, region: BodyRegion.head)))!.woundId;
      expect(
        () => care.addDoctorNote(woundId: w, visitDate: DateTime.now(), enteredBy: EnteredBy.healthWorker),
        throwsArgumentError,
      );
      await care.addDoctorNote(
        woundId: w,
        visitDate: DateTime(2026, 11, 1),
        advice: 'Keep dry',
        enteredBy: EnteredBy.healthWorker,
      );
      await care.addDoctorNote(
        woundId: w,
        visitDate: DateTime(2026, 12, 1),
        professionalName: 'Dr. Test',
        observations: 'Smaller',
        followUpDate: DateTime(2026, 12, 15),
        enteredBy: EnteredBy.healthWorker,
      );
      final notes = await care.doctorNotesForWound(w);
      expect(notes.length, 2);
      expect(notes.first.professionalName, 'Dr. Test');
      expect(notes.last.advice, 'Keep dry');
    });
  });

  group('trash and permanent deletion', () {
    test('move, restore, and delete-forever remove every photo of the report', () async {
      final p = await newPatient();
      final id = await check(p, region: BodyRegion.chest, n: 3);
      final a = (await wounds.assessmentById(id))!;
      expect(await count('photos'), 3);

      await wounds.moveAssessmentToTrash(id);
      expect(await wounds.recentAssessments(p.id), isEmpty);
      await wounds.restoreAssessment(id);
      expect((await wounds.recentAssessments(p.id)).single.id, id);

      await wounds.moveAssessmentToTrash(id);
      await wounds.deleteAssessmentForever(id);
      expect(await count('photos'), 0);
      expect(await count('assessment_photos'), 0);
      expect(await wounds.woundById(a.woundId), isNotNull);
    });

    test('deleting a wound forever removes reports, photos, medicines and notes', () async {
      final p = await newPatient();
      final w = (await wounds.assessmentById(await check(p, region: BodyRegion.leftHeel, n: 4)))!.woundId;
      await check(p, woundId: w, n: 2);
      await care.addMedication(woundId: w, name: 'X', startDate: DateTime.now(), enteredBy: EnteredBy.healthWorker);
      await care.addDoctorNote(woundId: w, visitDate: DateTime.now(), advice: 'Y', enteredBy: EnteredBy.healthWorker);

      await wounds.moveWoundToTrash(w);
      expect((await wounds.trash(p.id)).single.wound?.id, w);
      await wounds.deleteWoundForever(w);
      for (final t in ['wounds', 'assessments', 'assessment_photos', 'photos', 'medications', 'doctor_notes']) {
        expect(await count(t), 0, reason: t);
      }
    });

    test('delete all my data removes everything and forgets the session', () async {
      final p = await newPatient();
      await check(p, region: BodyRegion.head, n: 2);
      final sessions = SessionService(db, patients);
      await sessions.activate(p);
      await patients.deleteForever(p);
      for (final t in ['patients', 'wounds', 'assessments', 'assessment_photos', 'photos', 'app_session']) {
        expect(await count(t), 0, reason: t);
      }
    });
  });

  group('session (15-day inactivity lock)', () {
    test('no session → active → locked after 15 days → unlock', () async {
      final clock = TestClock();
      final sessions = SessionService(db, patients, clock: clock.call);
      final p = await newPatient('Asha');

      expect(await sessions.resolve(), isA<NoSession>());
      await sessions.activate(p);
      clock.now = clock.now.add(const Duration(days: 14));
      expect(await sessions.resolve(), isA<ActiveSession>()); // also refreshes last-active

      clock.now = clock.now.add(const Duration(days: 15));
      final locked = await sessions.resolve();
      expect(locked, isA<LockedSession>());
      expect((locked as LockedSession).patientUuid, p.uuid);

      expect(await sessions.unlock(p.uuid, '000000' == p.patientNumber ? '111111' : '000000'), isNull);
      expect((await sessions.unlock(p.uuid, PatientId.format(p.patientNumber)))?.id, p.id);
      expect(await sessions.resolve(), isA<ActiveSession>());
    });

    test('survives an app restart (new service, same database)', () async {
      final clock = TestClock();
      final p = await newPatient();
      await SessionService(db, patients, clock: clock.call).activate(p);
      clock.now = clock.now.add(const Duration(days: 3));
      final afterRestart = await SessionService(db, patients, clock: clock.call).resolve();
      expect((afterRestart as ActiveSession).patient.id, p.id);
    });

    test('only activity moves the clock: an untouched session expires', () async {
      final clock = TestClock();
      final sessions = SessionService(db, patients, clock: clock.call);
      final p = await newPatient();
      await sessions.activate(p);
      clock.now = clock.now.add(const Duration(days: 10));
      await sessions.touch();
      clock.now = clock.now.add(const Duration(days: 14));
      expect(await sessions.resolve(), isA<ActiveSession>());
      clock.now = clock.now.add(const Duration(days: 15));
      expect(await sessions.resolve(), isA<LockedSession>());
    });

    test('switch patient clears; a deleted patient never stays remembered', () async {
      final sessions = SessionService(db, patients);
      final p = await newPatient();
      await sessions.activate(p);
      await sessions.clear();
      expect(await sessions.resolve(), isA<NoSession>());
      await sessions.activate(p);
      await db.delete('patients', where: 'id = ?', whereArgs: [p.id]);
      expect(await sessions.resolve(), isA<NoSession>());
    });

    test('a pre-v2 10-digit ID also unlocks a migrated patient', () async {
      final sessions = SessionService(db, patients);
      final p = await newPatient();
      await db.update('patients', {'legacy_patient_number': '9876543210'}, where: 'id = ?', whereArgs: [p.id]);
      expect((await sessions.unlock(p.uuid, '9876543210'))?.id, p.id);
    });
  });

  test('photo bytes are stored only inside the database (no files)', () async {
    final p = await newPatient();
    final id = await check(p, region: BodyRegion.chest, n: 2);
    final list = await wounds.assessmentPhotos(id);
    for (final ph in list) {
      expect(await wounds.photo(ph.photoId), isA<Uint8List>());
    }
  });
}
