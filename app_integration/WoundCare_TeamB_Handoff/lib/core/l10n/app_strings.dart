import '../../domain/body_region.dart';
import '../../domain/image_quality.dart';
import '../../domain/risk_tier.dart';
import 'app_language.dart';
import 'strings_chhattisgarhi.dart';
import 'strings_english.dart';
import 'strings_hindi.dart';
import 'strings_hinglish.dart';

/// Every piece of interface text the user sees.
///
/// HOW IT WORKS: this abstract class lists every sentence as a getter. Each
/// language is one subclass in its own file (strings_english.dart, …).
/// If a sentence is added here but missing in any language file, the app
/// will not compile — so a missing translation can never reach users.
///
/// Symptom QUESTIONS are not here: they are versioned clinical content in
/// lib/features/assessment/data/questions/ (docs/QUESTION_CONFIG.md).
///
/// REVIEW STATUS (must be cleared before any real patient use):
///  * Hindi and Hinglish — draft, needs review by a fluent speaker.
///  * Chhattisgarhi — draft, MUST be reviewed by a native speaker.
///  * Medical wording (disclaimer, tier names, next actions) — PROVISIONAL,
///    must be approved by the project doctors.
abstract class AppStrings {
  const AppStrings();

  static AppStrings of(AppLanguage language) => switch (language) {
    AppLanguage.english => const EnglishStrings(),
    AppLanguage.hindi => const HindiStrings(),
    AppLanguage.hinglish => const HinglishStrings(),
    AppLanguage.chhattisgarhi => const ChhattisgarhiStrings(),
  };

  /// Which language these strings are (used to pick dynamic content, such
  /// as question texts, in the same language as the speech).
  AppLanguage get language;

  // ---- General ----
  String get appName => 'WoundCare';
  String get navHome;
  String get navCamera;
  String get navProfile;
  String get listen;
  String get stopSpeaking;
  String get voiceUnavailable;
  String get voiceHindiForChhattisgarhi;
  String get continueLabel;
  String get cancel;
  String get saveLabel;
  String get yes;
  String get no;
  String get done;
  String get tryAgain;
  String get somethingWentWrong;
  String get recordSaved;
  String get disclaimer;
  String get demoBanner;

  String get demoAnalysing;
  String get demoPhotosNotAnalysed;
  String get demoDraftQuestions;
  String get draftClinicalWarning;
  String get clinicalBlockedDraftQuestions;
  String get voiceSourceRecording;
  String get voiceSourceTts;

  // ---- Language ----
  String get chooseLanguage;
  String get changeLanguage;

  // ---- Welcome ----
  String get welcomeTitle;
  String get welcomeSubtitle;
  String get newPatient;
  String get alreadyRegistered;
  String get welcomeVoice;

  // ---- New patient ----
  String get registerTitle;
  String get registerIntro;
  String get nameLabel;
  String get ageLabel;
  String get villageLabel;
  String get nameRequired;
  String get ageInvalid;
  String get villageRequired;
  String get lettersOnly;
  String get registerVoice;

  // ---- Consent ----
  String get consentTitle;
  String get consentPoint1;
  String get consentPoint2;
  String get consentPoint3;
  String get consentPoint4;
  String get consentPoint5;
  String get consentAgree;
  List<String> get consentPoints => [consentPoint1, consentPoint2, consentPoint3, consentPoint4, consentPoint5];
  String get consentVoice => [consentTitle, ...consentPoints, disclaimer].join(' ');

  // ---- Patient ID ----
  String get yourPatientId;
  String get patientIdLabel;
  String get patientIdWriteDown;
  String get goToHome;

  // ---- Returning patient ----
  String get enterPatientId;
  String get patientIdHint;
  String get findRecord;
  String get idInvalid;
  String get idNotFound;
  String get registerInstead;
  String get returningVoice;

  // ---- 15-day lock / switch patient ----
  String get lockTitle;
  String get lockBody;
  String get lockWrongId;
  String get unlock;
  String get switchPatient;
  String get confirmSwitchPatient;

  // ---- Home ----
  String get homeGreeting;
  String get homeVoice;
  String get checkMyWound;
  String get addNewWound;
  String get myWoundsTitle;
  String get myWoundsEmpty;
  String get reportsTitle;
  String get reportsEmpty;
  String get lastChecked;
  String get frontLabel;
  String get backLabel;
  String get yourRight;
  String get yourLeft;

  // ---- Which wound (first step of a check) ----
  String get whichWoundTitle;
  String get whichWoundExisting;
  String get whichWoundVoice;
  String get checkThisWound;
  String get locationTitle;
  String get locationTapBody;
  String get selectedLabel;
  String get locationVoice;

  // ---- Camera / Smart photo guide (up to 4 photos) ----
  String get cameraTitle;
  String get cameraInstruction;
  String get cameraPrivacyTip;
  String get photosHelp;
  String get takePhoto;
  String get addPhoto;
  String get uploadFromGallery;
  String get retake;
  String get removePhoto;
  String get makePrimary;
  String get primaryLabel;
  String get maxPhotosReached;
  String get confirmDiscardPhotos;
  String get discard;
  String get photoNeedsRetake;
  String get checkingPhoto;
  String get photoOk;
  String get photoOkNote;
  String get qualityTooDark;
  String get qualityTooBright;
  String get qualityBlurry;
  String get qualityUnreadable;
  String get cameraUnavailable;
  String get cameraPermissionDenied;
  String photoLabel(int number);
  String get cameraVoice => '$cameraInstruction $photosHelp $cameraPrivacyTip';

  String get regionHead;
  String get regionChest;
  String get regionAbdomen;
  String get regionRightArm;
  String get regionLeftArm;
  String get regionRightHand;
  String get regionLeftHand;
  String get regionRightThigh;
  String get regionLeftThigh;
  String get regionRightLeg;
  String get regionLeftLeg;
  String get regionRightFoot;
  String get regionLeftFoot;
  String get regionBackOfHead;
  String get regionUpperBack;
  String get regionLowerBack;
  String get regionLeftElbow;
  String get regionRightElbow;
  String get regionLeftButtock;
  String get regionRightButtock;
  String get regionLeftCalf;
  String get regionRightCalf;
  String get regionLeftHeel;
  String get regionRightHeel;

  // ---- Symptom questions (texts live in the question JSON) ----
  String get questionsTitle;
  String get questionsIntro;
  String get questionsLoadError;

  // ---- Analysis ----
  String get analysing;
  String get needRetakeTitle;
  String get needRetakeBody;

  // ---- Result (PROVISIONAL — doctor approval needed) ----
  String get resultTitle;
  String get reportTitle;
  String get nextStepLabel;
  String get answersLabel;
  String get photosLabel;
  String analysedPhotoNote(int number);
  String get tier0Title;
  String get tier1Title;
  String get tier2Title;
  String get tier3Title;
  String get tier0Action;
  String get tier1Action;
  String get tier2Action;
  String get tier3Action;

  // ---- Wound history ----
  String get compareTitle;
  String get compareFirst;
  String get compareLatest;
  String get compareNote;
  String get historyEmpty;
  String get moveToTrash;
  String get confirmTrashWound;
  String get confirmTrashReport;
  String get movedToTrash;

  // ---- Medicines and doctor visits (typed in by people, per wound) ----
  String get medicinesTitle;
  String get doctorVisitsTitle;
  String get addMedicine;
  String get addDoctorVisit;
  String get medicinesEmpty;
  String get doctorVisitsEmpty;
  String get medicinesNote;
  String get doctorNotesNote;
  String get medicineName;
  String get medicineNameRequired;
  String get medicineInstructions;
  String get startDate;
  String get endDate;
  String get notesLabel;
  String get enteredByLabel;
  String get writtenBy;
  String get enteredByPatient;
  String get enteredByHealthWorker;
  String get statusActive;
  String get statusChanged;
  String get statusStopped;
  String get markChanged;
  String get markStopped;
  String get confirmEndMedicine;
  String get visitDate;
  String get professionalName;
  String get observations;
  String get advice;
  String get followUpDate;
  String get noteNeedsText;
  String get chooseDate;

  // ---- Profile ----
  String get profileTitle;
  String get profileVoice;
  String get editProfile;
  String get saveProfile;
  String get profileSaved;
  String get voiceSettingsTitle;
  String get trashBin;
  String get privacy;
  String get aboutApp;

  // ---- Voice settings ----
  String get voiceOn;
  String get voiceSlow;
  String get voicePlaySample;

  // ---- Trash bin ----
  String get trashEmpty;
  String get restore;
  String get deleteForever;
  String get confirmDeleteForever;
  String get restored;
  String get deletedForever;
  String get trashWound;
  String get trashReport;
  String get deletedOn;

  // ---- Privacy ----
  String get deleteAllData;
  String get confirmDeleteAll;
  String get idIsNotPassword;

  // ---- About ----
  String get aboutBody;
  String get applicationLabel;
  String get projectTitleLabel;
  String get projectTitle => 'App to Document and Enhance Wound Recovery';
  String get designedBy;
  String get modelTeamNote;
  String get versionLabel;
  String get modelLabel;
  String get modelDemo;

  // ---- Helpers that pick a sentence for a value ----

  String region(BodyRegion r) => switch (r) {
    BodyRegion.head => regionHead,
    BodyRegion.chest => regionChest,
    BodyRegion.abdomen => regionAbdomen,
    BodyRegion.rightArm => regionRightArm,
    BodyRegion.leftArm => regionLeftArm,
    BodyRegion.rightHand => regionRightHand,
    BodyRegion.leftHand => regionLeftHand,
    BodyRegion.rightThigh => regionRightThigh,
    BodyRegion.leftThigh => regionLeftThigh,
    BodyRegion.rightLeg => regionRightLeg,
    BodyRegion.leftLeg => regionLeftLeg,
    BodyRegion.rightFoot => regionRightFoot,
    BodyRegion.leftFoot => regionLeftFoot,
    BodyRegion.backOfHead => regionBackOfHead,
    BodyRegion.upperBack => regionUpperBack,
    BodyRegion.lowerBack => regionLowerBack,
    BodyRegion.leftElbow => regionLeftElbow,
    BodyRegion.rightElbow => regionRightElbow,
    BodyRegion.leftButtock => regionLeftButtock,
    BodyRegion.rightButtock => regionRightButtock,
    BodyRegion.leftCalf => regionLeftCalf,
    BodyRegion.rightCalf => regionRightCalf,
    BodyRegion.leftHeel => regionLeftHeel,
    BodyRegion.rightHeel => regionRightHeel,
  };

  String side(BodySide s) => s == BodySide.front ? frontLabel : backLabel;

  String tierTitle(RiskTier t) => switch (t) {
    RiskTier.healthy => tier0Title,
    RiskTier.healing => tier1Title,
    RiskTier.warning => tier2Title,
    RiskTier.urgent => tier3Title,
  };

  String tierAction(RiskTier t) => switch (t) {
    RiskTier.healthy => tier0Action,
    RiskTier.healing => tier1Action,
    RiskTier.warning => tier2Action,
    RiskTier.urgent => tier3Action,
  };

  String qualityIssue(QualityIssue issue) => switch (issue) {
    QualityIssue.unreadable => qualityUnreadable,
    QualityIssue.tooDark => qualityTooDark,
    QualityIssue.tooBright => qualityTooBright,
    QualityIssue.blurry => qualityBlurry,
  };
}
