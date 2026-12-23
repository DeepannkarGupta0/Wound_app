import 'app_language.dart';
import 'app_strings.dart';

class EnglishStrings extends AppStrings {
  const EnglishStrings();

  @override
  AppLanguage get language => AppLanguage.english;

  @override
  String get navHome => 'Home';
  @override
  String get navCamera => 'Camera';
  @override
  String get navProfile => 'Profile';
  @override
  String get listen => 'Listen';
  @override
  String get stopSpeaking => 'Stop';
  @override
  String get voiceUnavailable => 'Voice is not available on this phone for this language.';
  @override
  String get voiceHindiForChhattisgarhi =>
      'There is no Chhattisgarhi recording for this yet. A Hindi voice is reading the text.';
  @override
  String get continueLabel => 'Continue';
  @override
  String get cancel => 'Cancel';
  @override
  String get saveLabel => 'Save';
  @override
  String get yes => 'Yes';
  @override
  String get no => 'No';
  @override
  String get done => 'Done';
  @override
  String get tryAgain => 'Try again';
  @override
  String get somethingWentWrong => 'Something went wrong. Please try again.';
  @override
  String get recordSaved => 'Saved.';
  @override
  String get disclaimer =>
      'This application provides decision-support information and is not a '
      'medical diagnosis. Please follow advice from a qualified healthcare professional.';
  @override
  String get demoBanner =>
      'DEMO — for testing only. The AI model is not connected and your photos were NOT analysed. '
      'This is not a real assessment.';
  @override
  String get demoAnalysing => 'Preparing a DEMO result… The photos are not analysed.';
  @override
  String get demoPhotosNotAnalysed =>
      'DEMO: no photo was analysed. The result comes only from your answers and a fixed test value. '
      'The photos are saved for your health worker to see.';
  @override
  String get demoDraftQuestions => 'DEMO testing — these questions are drafts, not yet approved by doctors.';
  @override
  String get draftClinicalWarning =>
      'Development testing — these questions are drafts, not yet approved by doctors. Results are for testing only.';
  @override
  String get clinicalBlockedDraftQuestions =>
      'These questions have not been approved by the doctors yet, so a real wound check cannot be done. '
      'Please contact the project team.';
  @override
  String get voiceSourceRecording => 'Playing an approved recording.';
  @override
  String get voiceSourceTts => 'Phone voice (computer-generated) — not a human recording.';

  @override
  String get chooseLanguage => 'Choose your language';
  @override
  String get changeLanguage => 'Change language';

  @override
  String get welcomeTitle => 'Welcome to WoundCare';
  @override
  String get welcomeSubtitle => 'Check and record your wound at home.';
  @override
  String get newPatient => 'New patient';
  @override
  String get alreadyRegistered => 'Already registered';
  @override
  String get welcomeVoice =>
      'If you are using this app for the first time, tap New patient. '
      'If you already have a Patient ID number, tap Already registered.';

  @override
  String get registerTitle => 'New patient';
  @override
  String get registerIntro => 'Please fill in these details.';
  @override
  String get nameLabel => 'Name';
  @override
  String get ageLabel => 'Age (years)';
  @override
  String get villageLabel => 'Village';
  @override
  String get nameRequired => 'Please enter the name.';
  @override
  String get ageInvalid => 'Please enter the age in years.';
  @override
  String get villageRequired => 'Please enter the village name.';
  @override
  String get lettersOnly => 'Please use letters and spaces only. Numbers and symbols are not allowed.';
  @override
  String get registerVoice => 'Write the patient\'s name, age in years and village name. Then tap Continue.';

  @override
  String get consentTitle => 'Before we start';
  @override
  String get consentPoint1 => 'This app helps you take photos of your wound and answer a few simple questions.';
  @override
  String get consentPoint2 =>
      'It gives advice to help you decide what to do. It is not a doctor. It does not give a diagnosis or medicine.';
  @override
  String get consentPoint3 =>
      'Your details and photos are saved only on this phone, in a locked (encrypted) form. They are not sent anywhere.';
  @override
  String get consentPoint4 => 'Your Patient ID is not a password. Do not share it with others.';
  @override
  String get consentPoint5 => 'You can delete your photos and records at any time.';
  @override
  String get consentAgree => 'I understand and agree';

  @override
  String get yourPatientId => 'Your Patient ID';
  @override
  String get patientIdLabel => 'Patient ID';
  @override
  String get patientIdWriteDown =>
      'Write this number on paper and keep it safe. You will need it to open your records again.';
  @override
  String get goToHome => 'Go to home';

  @override
  String get enterPatientId => 'Enter your Patient ID';
  @override
  String get patientIdHint => '6-digit number';
  @override
  String get findRecord => 'Open my records';
  @override
  String get idInvalid => 'Please type the 6-digit Patient ID.';
  @override
  String get idNotFound =>
      'No record with this number is saved on this phone. Records are kept only on the phone where the patient registered.';
  @override
  String get registerInstead => 'Register as a new patient';
  @override
  String get returningVoice => 'Type the 6-digit Patient ID that you wrote down, then tap Open my records.';

  @override
  String get lockTitle => 'Welcome back';
  @override
  String get lockBody =>
      'This app was not used for 15 days. To protect your privacy, please type your 6-digit Patient ID.';
  @override
  String get lockWrongId => 'This number does not match. Please check it and try again.';
  @override
  String get unlock => 'Open';
  @override
  String get switchPatient => 'Switch patient';
  @override
  String get confirmSwitchPatient =>
      'Close these records on this phone? They stay saved. You will need the Patient ID to open them again.';

  @override
  String get homeGreeting => 'Namaste';
  @override
  String get homeVoice =>
      'To check a wound, tap Check my wound. '
      'Your wounds and reports are shown on this screen. Tap Profile to change your details or language.';
  @override
  String get checkMyWound => 'Check my wound';
  @override
  String get addNewWound => 'Add a new wound';
  @override
  String get myWoundsTitle => 'My wounds';
  @override
  String get myWoundsEmpty => 'No wounds added yet. Tap “Check my wound” to start.';
  @override
  String get reportsTitle => 'Previous reports';
  @override
  String get reportsEmpty => 'Your wound reports will appear here.';
  @override
  String get lastChecked => 'Last checked';
  @override
  String get frontLabel => 'Front';
  @override
  String get backLabel => 'Back';
  @override
  String get yourRight => 'Your right';
  @override
  String get yourLeft => 'Your left';

  @override
  String get whichWoundTitle => 'Which wound?';
  @override
  String get whichWoundExisting => 'Choose the wound you want to check:';
  @override
  String get whichWoundVoice => 'Tap the wound you want to check. For a different wound, tap Add a new wound.';
  @override
  String get checkThisWound => 'Check this wound';
  @override
  String get locationTitle => 'Where is the new wound?';
  @override
  String get locationTapBody => 'Tap the place on the body where the wound is.';
  @override
  String get selectedLabel => 'Selected';
  @override
  String get locationVoice => 'Tap the place on the body picture where the new wound is. Then tap Continue.';

  @override
  String get cameraTitle => 'Wound photos';
  @override
  String get cameraInstruction =>
      'Keep the wound inside the frame, filling most of it. Hold the phone steady in good light.';
  @override
  String get cameraPrivacyTip => 'Do not include your face, tattoos or jewellery in the photo.';
  @override
  String get photosHelp => 'You can take up to 4 photos. Mark the clearest one as the main photo.';
  @override
  String get takePhoto => 'Take photo';
  @override
  String get addPhoto => 'Add photo';
  @override
  String get uploadFromGallery => 'Upload from gallery';
  @override
  String get retake => 'Retake';
  @override
  String get removePhoto => 'Remove';
  @override
  String get makePrimary => 'Make main photo';
  @override
  String get primaryLabel => 'Main photo';
  @override
  String get maxPhotosReached => 'You have 4 photos — the most allowed.';
  @override
  String get confirmDiscardPhotos => 'Leave this check? The photos you took will not be saved.';
  @override
  String get discard => 'Leave without saving';
  @override
  String get photoNeedsRetake => 'Retake or remove the photos marked with a warning before continuing.';
  @override
  String get checkingPhoto => 'Checking the photo…';
  @override
  String get photoOk => 'The photo is clear.';
  @override
  String get photoOkNote => 'This only checks that the photo is clear. It does not tell you whether the wound is safe.';
  @override
  String get qualityTooDark => 'The photo is too dark. Try again in better light.';
  @override
  String get qualityTooBright => 'The photo is too bright. Move away from direct sunlight or strong light.';
  @override
  String get qualityBlurry => 'The photo is blurry. Please hold the camera steady.';
  @override
  String get qualityUnreadable => 'The photo could not be read. Please take it again.';
  @override
  String get cameraUnavailable => 'The camera could not be started on this device.';
  @override
  String get cameraPermissionDenied => 'Camera permission is needed. Please allow camera access in the phone settings.';
  @override
  String photoLabel(int number) => 'Photo $number';

  @override
  String get regionHead => 'Head';
  @override
  String get regionChest => 'Chest';
  @override
  String get regionAbdomen => 'Stomach';
  @override
  String get regionRightArm => 'Right arm';
  @override
  String get regionLeftArm => 'Left arm';
  @override
  String get regionRightHand => 'Right hand';
  @override
  String get regionLeftHand => 'Left hand';
  @override
  String get regionRightThigh => 'Right thigh';
  @override
  String get regionLeftThigh => 'Left thigh';
  @override
  String get regionRightLeg => 'Right leg';
  @override
  String get regionLeftLeg => 'Left leg';
  @override
  String get regionRightFoot => 'Right foot';
  @override
  String get regionLeftFoot => 'Left foot';
  @override
  String get regionBackOfHead => 'Back of head';
  @override
  String get regionUpperBack => 'Upper back';
  @override
  String get regionLowerBack => 'Lower back';
  @override
  String get regionLeftElbow => 'Left elbow';
  @override
  String get regionRightElbow => 'Right elbow';
  @override
  String get regionLeftButtock => 'Left buttock';
  @override
  String get regionRightButtock => 'Right buttock';
  @override
  String get regionLeftCalf => 'Back of left leg';
  @override
  String get regionRightCalf => 'Back of right leg';
  @override
  String get regionLeftHeel => 'Left heel';
  @override
  String get regionRightHeel => 'Right heel';

  @override
  String get questionsTitle => 'A few questions';
  @override
  String get questionsIntro => 'Answer Yes or No about this wound.';
  @override
  String get questionsLoadError =>
      'The questions could not be loaded, so a check cannot be done. Please contact the project team.';

  @override
  String get analysing => 'Checking the wound photo…';
  @override
  String get needRetakeTitle => 'Please take the photo again';
  @override
  String get needRetakeBody =>
      'The wound could not be seen clearly in the photo. Keep the wound inside the frame and take the photo again.';

  @override
  String get resultTitle => 'Result';
  @override
  String get reportTitle => 'Report';
  @override
  String get nextStepLabel => 'What to do next';
  @override
  String get answersLabel => 'Your answers';
  @override
  String get photosLabel => 'Photos';
  @override
  String analysedPhotoNote(int number) => 'All $number photos were checked by the model.';
  @override
  String get tier0Title => 'Recovering';
  @override
  String get tier1Title => 'Recovering';
  @override
  String get tier2Title => 'Recovering';
  @override
  String get tier3Title => 'Not Recovering';
  @override
  String get tier0Action => 'Continue routine care. Check again if anything changes.';
  @override
  String get tier1Action =>
      'Keep the wound clean and keep checking it. See a health worker if it is not getting better.';
  @override
  String get tier2Action => 'Visit a clinic, ASHA worker or nurse soon.';
  @override
  String get tier3Action => 'Go to a hospital now.';

  @override
  String get compareTitle => 'First and latest photo';
  @override
  String get compareFirst => 'First';
  @override
  String get compareLatest => 'Latest';
  @override
  String get compareNote =>
      'Photos can look different because of light, distance and angle. Do not judge healing from photos alone — follow your health worker\'s advice.';
  @override
  String get historyEmpty => 'No reports for this wound.';
  @override
  String get moveToTrash => 'Move to trash bin';
  @override
  String get confirmTrashWound =>
      'Move this wound and all its reports to the trash bin? You can restore it later from Profile → Trash bin.';
  @override
  String get confirmTrashReport =>
      'Move this report to the trash bin? You can restore it later from Profile → Trash bin.';
  @override
  String get movedToTrash => 'Moved to the trash bin.';

  @override
  String get medicinesTitle => 'Medicines';
  @override
  String get doctorVisitsTitle => 'Doctor visits';
  @override
  String get addMedicine => 'Add medicine';
  @override
  String get addDoctorVisit => 'Add doctor visit';
  @override
  String get medicinesEmpty => 'No medicines written for this wound.';
  @override
  String get doctorVisitsEmpty => 'No doctor visits written for this wound.';
  @override
  String get medicinesNote =>
      'Write only medicines that a doctor or health worker gave. This app never suggests medicines.';
  @override
  String get doctorNotesNote => 'Write what the doctor or health worker said. This app does not create medical advice.';
  @override
  String get medicineName => 'Medicine name';
  @override
  String get medicineNameRequired => 'Please write the medicine name.';
  @override
  String get medicineInstructions => 'Doctor\'s instructions (if given)';
  @override
  String get startDate => 'Start date';
  @override
  String get endDate => 'End date (if known)';
  @override
  String get notesLabel => 'Notes (optional)';
  @override
  String get enteredByLabel => 'Who is writing this?';
  @override
  String get writtenBy => 'Written by';
  @override
  String get enteredByPatient => 'Patient or family';
  @override
  String get enteredByHealthWorker => 'Health worker';
  @override
  String get statusActive => 'Taking now';
  @override
  String get statusChanged => 'Changed';
  @override
  String get statusStopped => 'Stopped';
  @override
  String get markChanged => 'Medicine changed';
  @override
  String get markStopped => 'Medicine stopped';
  @override
  String get confirmEndMedicine => 'The old entry stays in the history with today as its end date. Continue?';
  @override
  String get visitDate => 'Visit date';
  @override
  String get professionalName => 'Doctor / health worker name (optional)';
  @override
  String get observations => 'What the doctor saw';
  @override
  String get advice => 'Advice given';
  @override
  String get followUpDate => 'Next visit (if given)';
  @override
  String get noteNeedsText => 'Write what the doctor saw or the advice given.';
  @override
  String get chooseDate => 'Choose date';

  @override
  String get profileTitle => 'My profile';
  @override
  String get profileVoice =>
      'Here you can see and change your details, change the language, set up voice guidance, open the trash bin, or switch patient.';
  @override
  String get editProfile => 'Edit profile';
  @override
  String get saveProfile => 'Save profile';
  @override
  String get profileSaved => 'Profile saved.';
  @override
  String get voiceSettingsTitle => 'Voice guidance';
  @override
  String get trashBin => 'Trash bin';
  @override
  String get privacy => 'Privacy';
  @override
  String get aboutApp => 'About this app';

  @override
  String get voiceOn => 'Show listen buttons';
  @override
  String get voiceSlow => 'Speak slowly';
  @override
  String get voicePlaySample => 'Play a sample';

  @override
  String get trashEmpty => 'The trash bin is empty.';
  @override
  String get restore => 'Restore';
  @override
  String get deleteForever => 'Delete forever';
  @override
  String get confirmDeleteForever =>
      'Delete this forever? The photos and reports will be removed from this phone and cannot be brought back.';
  @override
  String get restored => 'Restored.';
  @override
  String get deletedForever => 'Deleted forever.';
  @override
  String get trashWound => 'Wound';
  @override
  String get trashReport => 'Report';
  @override
  String get deletedOn => 'Deleted on';

  @override
  String get deleteAllData => 'Delete all my data';
  @override
  String get confirmDeleteAll =>
      'Delete your profile, all wounds, photos, reports, medicines and doctor notes from this phone forever? This cannot be undone.';
  @override
  String get idIsNotPassword =>
      'The 15-day Patient ID check keeps casual users out. It is not a password — keep your phone locked too.';

  @override
  String get aboutBody =>
      'WoundCare helps patients record wound photos at home and suggests when to seek care. It is a research application for decision support only.';
  @override
  String get applicationLabel => 'Application';
  @override
  String get projectTitleLabel => 'Project';
  @override
  String get designedBy => 'Designed & developed by';
  @override
  String get modelTeamNote => 'The AI model is prepared separately by the project\'s model team.';
  @override
  String get versionLabel => 'Version';
  @override
  String get modelLabel => 'Assessment model';
  @override
  String get modelDemo => 'DEMO — not connected to the real AI model yet';
}
