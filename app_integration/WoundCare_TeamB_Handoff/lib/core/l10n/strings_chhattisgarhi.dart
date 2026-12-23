import 'app_language.dart';
import 'app_strings.dart';

/// Chhattisgarhi (Devanagari).
/// ⚠ DRAFT — MUST be reviewed and corrected by a native Chhattisgarhi
/// speaker before real use. Medical wording needs doctor approval.
/// "मितानिन" is the local name for the ASHA worker in Chhattisgarh.
class ChhattisgarhiStrings extends AppStrings {
  const ChhattisgarhiStrings();

  @override
  AppLanguage get language => AppLanguage.chhattisgarhi;

  @override
  String get navHome => 'होम';
  @override
  String get navCamera => 'कैमरा';
  @override
  String get navProfile => 'प्रोफ़ाइल';
  @override
  String get listen => 'सुनव';
  @override
  String get stopSpeaking => 'रोकव';
  @override
  String get voiceUnavailable => 'ए फोन म ए भाखा म आवाज़ नइ हे।';
  @override
  String get voiceHindiForChhattisgarhi => 'एकर छत्तीसगढ़ी रिकॉर्डिंग अभी नइ हे। हिंदी आवाज़ लिखे ल पढ़त हे।';
  @override
  String get continueLabel => 'आघू बढ़व';
  @override
  String get cancel => 'रहन दव';
  @override
  String get saveLabel => 'सेव करव';
  @override
  String get yes => 'हाँ';
  @override
  String get no => 'नहीं';
  @override
  String get done => 'हो गे';
  @override
  String get tryAgain => 'फेर कोसिस करव';
  @override
  String get somethingWentWrong => 'कुछु गड़बड़ हो गे। किरपा करके फेर कोसिस करव।';
  @override
  String get recordSaved => 'सेव हो गे।';
  @override
  String get disclaimer =>
      'ए ऐप फैसला म मदद बर जानकारी देथे, ए डाक्टर के निदान नो हे। '
      'किरपा करके योग्य स्वास्थ्य कर्मी के सलाह मानव।';
  @override
  String get demoBanner =>
      'डेमो — सिरिफ परीक्षण बर। AI मॉडल जुड़े नइ हे अउ तुंहर फोटो के जाँच नइ होए हे। '
      'ए असली जाँच नो हे।';
  @override
  String get demoAnalysing => 'डेमो नतीजा तियार होवत हे… फोटो के जाँच नइ होवय।';
  @override
  String get demoPhotosNotAnalysed =>
      'डेमो: कोनो फोटो के जाँच नइ होइस। नतीजा सिरिफ तुंहर जवाब अउ एक तय परीक्षण मान ले बने हे। '
      'फोटो तुंहर स्वास्थ्य कर्मी के देखे बर सेव हे।';
  @override
  String get demoDraftQuestions => 'डेमो परीक्षण — ए सवाल अभी मसौदा हें, डाक्टर मन अभी मंजूरी नइ दे हें।';
  @override
  String get draftClinicalWarning =>
      'विकास परीक्षण — ए सवाल अभी मसौदा हें, डाक्टर मन के मंजूरी नइ हे। नतीजा सिरिफ परीक्षण बर हे।';
  @override
  String get clinicalBlockedDraftQuestions =>
      'ए सवाल मन ल अभी डाक्टर मन के मंजूरी नइ मिले हे, एकर सेती असली जाँच नइ हो सकय। '
      'किरपा करके प्रोजेक्ट टीम ले बात करव।';
  @override
  String get voiceSourceRecording => 'मंजूर करे गे रिकॉर्डिंग चलत हे।';
  @override
  String get voiceSourceTts => 'फोन के आवाज़ (कंप्यूटर ले बने) — मनखे के रिकॉर्डिंग नो हे।';

  @override
  String get chooseLanguage => 'अपन भाखा चुनव';
  @override
  String get changeLanguage => 'भाखा बदलव';

  @override
  String get welcomeTitle => 'WoundCare म तुंहर स्वागत हे';
  @override
  String get welcomeSubtitle => 'घर म अपन घाव ल जाँचव अउ ओकर रिकॉर्ड रखव।';
  @override
  String get newPatient => 'नवा मरीज';
  @override
  String get alreadyRegistered => 'पहिली ले दर्ज हँव';
  @override
  String get welcomeVoice =>
      'कहूँ तुमन पहिली बार ए ऐप चलावत हव, त नवा मरीज दबावव। '
      'कहूँ तुंहर करा पहिली ले मरीज आईडी नंबर हे, त पहिली ले दर्ज हँव दबावव।';

  @override
  String get registerTitle => 'नवा मरीज';
  @override
  String get registerIntro => 'किरपा करके ए जानकारी भरव।';
  @override
  String get nameLabel => 'नाँव';
  @override
  String get ageLabel => 'उमर (बछर)';
  @override
  String get villageLabel => 'गाँव';
  @override
  String get nameRequired => 'किरपा करके नाँव लिखव।';
  @override
  String get ageInvalid => 'किरपा करके उमर बछर म लिखव।';
  @override
  String get villageRequired => 'किरपा करके गाँव के नाँव लिखव।';
  @override
  String get lettersOnly => 'किरपा करके सिरिफ अक्षर अउ खाली जगह लिखव। अंक अउ चिनहा नइ लिखे सकव।';
  @override
  String get registerVoice => 'मरीज के नाँव, उमर बछर म अउ गाँव के नाँव लिखव। फेर आघू बढ़व दबावव।';

  @override
  String get consentTitle => 'सुरू करे के पहिली';
  @override
  String get consentPoint1 => 'ए ऐप तुंहर घाव के फोटो खींचे अउ कुछ सरल सवाल के जवाब दे म मदद करथे।';
  @override
  String get consentPoint2 =>
      'ए तुमन ल आघू का करना हे, ए तय करे बर सलाह देथे। ए डाक्टर नो हे। ए बीमारी के निदान या दवई नइ बतावय।';
  @override
  String get consentPoint3 =>
      'तुंहर जानकारी अउ फोटो सिरिफ इही फोन म, ताला म बंद (एन्क्रिप्टेड) रूप म रखे जाथे। एला कहूँ नइ भेजे जाय।';
  @override
  String get consentPoint4 => 'तुंहर मरीज आईडी पासवर्ड नो हे। एला दूसर मन ल झन बतावव।';
  @override
  String get consentPoint5 => 'तुमन कभू भी अपन फोटो अउ रिकॉर्ड ल हटा सकथव।';
  @override
  String get consentAgree => 'मँय समझ गेंव अउ सहमत हँव';

  @override
  String get yourPatientId => 'तुंहर मरीज आईडी';
  @override
  String get patientIdLabel => 'मरीज आईडी';
  @override
  String get patientIdWriteDown => 'ए नंबर ल कागज म लिख के सम्हाल के रखव। अपन रिकॉर्ड ल फेर खोले बर एकर जरूरत पड़ही।';
  @override
  String get goToHome => 'होम म जावव';

  @override
  String get enterPatientId => 'अपन मरीज आईडी लिखव';
  @override
  String get patientIdHint => '6 अंक के नंबर';
  @override
  String get findRecord => 'मोर रिकॉर्ड खोलव';
  @override
  String get idInvalid => 'किरपा करके 6 अंक के मरीज आईडी लिखव।';
  @override
  String get idNotFound =>
      'ए नंबर के कोनो रिकॉर्ड ए फोन म नइ हे। रिकॉर्ड सिरिफ ओही फोन म रहिथे जेमा मरीज दर्ज होय रिहिस।';
  @override
  String get registerInstead => 'नवा मरीज के रूप म दर्ज करव';
  @override
  String get returningVoice => 'जउन 6 अंक के मरीज आईडी तुमन लिख के रखे रेहेव, ओला लिखव। फेर मोर रिकॉर्ड खोलव दबावव।';

  @override
  String get lockTitle => 'फेर ले स्वागत हे';
  @override
  String get lockBody => 'ए ऐप 15 दिन ले नइ चलिस। तुंहर गोपनीयता बर, किरपा करके अपन 6 अंक के मरीज आईडी लिखव।';
  @override
  String get lockWrongId => 'ए नंबर नइ मिलत हे। किरपा करके जाँच के फेर कोसिस करव।';
  @override
  String get unlock => 'खोलव';
  @override
  String get switchPatient => 'दूसर मरीज';
  @override
  String get confirmSwitchPatient => 'का ए फोन म ए रिकॉर्ड ल बंद करना हे? ए सेव रहिही। फेर खोले बर मरीज आईडी लगही।';

  @override
  String get homeGreeting => 'जय जोहार';
  @override
  String get homeVoice =>
      'घाव जाँचे बर मोर घाव ल जाँचव दबावव। '
      'तुंहर घाव अउ रिपोर्ट इही स्क्रीन म दिखथे। अपन जानकारी या भाखा बदले बर प्रोफ़ाइल दबावव।';
  @override
  String get checkMyWound => 'मोर घाव ल जाँचव';
  @override
  String get addNewWound => 'नवा घाव जोड़व';
  @override
  String get myWoundsTitle => 'मोर घाव';
  @override
  String get myWoundsEmpty => 'अभी कोनो घाव नइ जोड़े गे हे। सुरू करे बर “मोर घाव ल जाँचव” दबावव।';
  @override
  String get reportsTitle => 'पाछू के रिपोर्ट';
  @override
  String get reportsEmpty => 'तुंहर घाव के रिपोर्ट इहाँ दिखही।';
  @override
  String get lastChecked => 'पाछू के जाँच';
  @override
  String get frontLabel => 'आघू';
  @override
  String get backLabel => 'पाछू';
  @override
  String get yourRight => 'तुंहर जेवनी';
  @override
  String get yourLeft => 'तुंहर डेरी';

  @override
  String get whichWoundTitle => 'कोन घाव?';
  @override
  String get whichWoundExisting => 'जउन घाव ल जाँचना हे, ओला चुनव:';
  @override
  String get whichWoundVoice => 'जउन घाव ल जाँचना हे, ओला दबावव। दूसर घाव बर नवा घाव जोड़व दबावव।';
  @override
  String get checkThisWound => 'ए घाव ल जाँचव';
  @override
  String get locationTitle => 'नवा घाव कहाँ हे?';
  @override
  String get locationTapBody => 'देह म ओ जगा ल दबावव जिहाँ घाव हे।';
  @override
  String get selectedLabel => 'चुने गे';
  @override
  String get locationVoice => 'देह के फोटो म ओ जगा ल दबावव जिहाँ नवा घाव हे। फेर आघू बढ़व दबावव।';

  @override
  String get cameraTitle => 'घाव के फोटो';
  @override
  String get cameraInstruction => 'घाव ल घेरा के भीतर रखव, ताकि घेरा जादा भर जाय। बढ़िया उजियार म फोन ल थिर धरव।';
  @override
  String get cameraPrivacyTip => 'फोटो म अपन चेहरा, गोदना या गहना झन आवन दव।';
  @override
  String get photosHelp => 'तुमन 4 तक फोटो खींच सकथव। सबले साफ फोटो ल मुख्य फोटो बनावव।';
  @override
  String get takePhoto => 'फोटो खींचव';
  @override
  String get addPhoto => 'फोटो जोड़व';
  @override
  String get uploadFromGallery => 'गैलरी ले फोटो चुनव';
  @override
  String get retake => 'फेर खींचव';
  @override
  String get removePhoto => 'हटावव';
  @override
  String get makePrimary => 'मुख्य फोटो बनावव';
  @override
  String get primaryLabel => 'मुख्य फोटो';
  @override
  String get maxPhotosReached => 'तुंहर करा 4 फोटो हे — एकर ले जादा नइ खींच सकव।';
  @override
  String get confirmDiscardPhotos => 'का ए जाँच ल छोड़ना हे? खींचे गे फोटो सेव नइ होही।';
  @override
  String get discard => 'बिना सेव करे छोड़व';
  @override
  String get photoNeedsRetake => 'आघू बढ़े के पहिली चेतावनी वाला फोटो ल फेर खींचव या हटावव।';
  @override
  String get checkingPhoto => 'फोटो ल जाँचत हे…';
  @override
  String get photoOk => 'फोटो साफ हे।';
  @override
  String get photoOkNote => 'ए सिरिफ जाँचथे कि फोटो साफ हे। एकर ले ए पता नइ चलय कि घाव सुरक्षित हे कि नहीं।';
  @override
  String get qualityTooDark => 'फोटो बहुत अँधियार हे। बढ़िया उजियार म फेर खींचव।';
  @override
  String get qualityTooBright => 'फोटो म बहुत जादा उजियार हे। सीधा घाम या तेज उजियार ले हट के खींचव।';
  @override
  String get qualityBlurry => 'फोटो धुंधला हे। किरपा करके कैमरा ल थिर धरव।';
  @override
  String get qualityUnreadable => 'फोटो पढ़े नइ जा सकिस। किरपा करके फेर खींचव।';
  @override
  String get cameraUnavailable => 'ए फोन म कैमरा चालू नइ हो सकिस।';
  @override
  String get cameraPermissionDenied => 'कैमरा के अनुमति चाही। किरपा करके फोन के सेटिंग म कैमरा के अनुमति दव।';
  @override
  String photoLabel(int number) => 'फोटो $number';

  @override
  String get regionHead => 'मुड़';
  @override
  String get regionChest => 'छाती';
  @override
  String get regionAbdomen => 'पेट';
  @override
  String get regionRightArm => 'जेवनी बाँह';
  @override
  String get regionLeftArm => 'डेरी बाँह';
  @override
  String get regionRightHand => 'जेवनी हाथ';
  @override
  String get regionLeftHand => 'डेरी हाथ';
  @override
  String get regionRightThigh => 'जेवनी जाँघ';
  @override
  String get regionLeftThigh => 'डेरी जाँघ';
  @override
  String get regionRightLeg => 'जेवनी गोड़';
  @override
  String get regionLeftLeg => 'डेरी गोड़';
  @override
  String get regionRightFoot => 'जेवनी पाँव';
  @override
  String get regionLeftFoot => 'डेरी पाँव';
  @override
  String get regionBackOfHead => 'मुड़ के पाछू';
  @override
  String get regionUpperBack => 'ऊपर के पीठ';
  @override
  String get regionLowerBack => 'कनिहा (खाल्हे के पीठ)';
  @override
  String get regionLeftElbow => 'डेरी कोहनी';
  @override
  String get regionRightElbow => 'जेवनी कोहनी';
  @override
  String get regionLeftButtock => 'डेरी कूल्हा';
  @override
  String get regionRightButtock => 'जेवनी कूल्हा';
  @override
  String get regionLeftCalf => 'डेरी पिंडरी';
  @override
  String get regionRightCalf => 'जेवनी पिंडरी';
  @override
  String get regionLeftHeel => 'डेरी एड़ी';
  @override
  String get regionRightHeel => 'जेवनी एड़ी';

  @override
  String get questionsTitle => 'कुछ सवाल';
  @override
  String get questionsIntro => 'ए घाव के बारे म हाँ या नहीं म जवाब दव।';
  @override
  String get questionsLoadError => 'सवाल लोड नइ हो सकिस, एकर सेती जाँच नइ हो सकय। किरपा करके प्रोजेक्ट टीम ले बात करव।';

  @override
  String get analysing => 'घाव के फोटो ल जाँचत हे…';
  @override
  String get needRetakeTitle => 'किरपा करके फोटो फेर खींचव';
  @override
  String get needRetakeBody => 'फोटो म घाव साफ नइ दिखिस। घाव ल घेरा के भीतर रख के फोटो फेर खींचव।';

  @override
  String get resultTitle => 'नतीजा';
  @override
  String get reportTitle => 'रिपोर्ट';
  @override
  String get nextStepLabel => 'आघू का करना हे';
  @override
  String get answersLabel => 'तुंहर जवाब';
  @override
  String get photosLabel => 'फोटो';
  @override
  String analysedPhotoNote(int number) => 'मॉडल ह सब $number फोटो ल जाँचिस।';
  @override
  String get tier0Title => 'ठीक होवत हे';
  @override
  String get tier1Title => 'ठीक होवत हे';
  @override
  String get tier2Title => 'ठीक होवत हे';
  @override
  String get tier3Title => 'ठीक नइ होवत';
  @override
  String get tier0Action => 'रोज के देखभाल करत रहव। कुछु बदलय त फेर जाँचव।';
  @override
  String get tier1Action => 'घाव ल साफ रखव अउ जाँचत रहव। बने नइ होवत हे त स्वास्थ्य कर्मी ले मिलव।';
  @override
  String get tier2Action => 'जल्दी क्लिनिक, मितानिन (आशा) या नर्स करा जावव।';
  @override
  String get tier3Action => 'अभी अस्पताल जावव।';

  @override
  String get compareTitle => 'पहिली अउ सबले नवा फोटो';
  @override
  String get compareFirst => 'पहिली';
  @override
  String get compareLatest => 'सबले नवा';
  @override
  String get compareNote =>
      'उजियार, दूरी अउ कोन के सेती फोटो अलग दिख सकथे। सिरिफ फोटो देख के घाव भरे के अंदाजा झन लगावव — स्वास्थ्य कर्मी के सलाह मानव।';
  @override
  String get historyEmpty => 'ए घाव के कोनो रिपोर्ट नइ हे।';
  @override
  String get moveToTrash => 'हटाए गे रिकॉर्ड म भेजव';
  @override
  String get confirmTrashWound =>
      'का ए घाव अउ एकर जम्मो रिपोर्ट ल हटाए गे रिकॉर्ड म भेजना हे? बाद म प्रोफ़ाइल → हटाए गे रिकॉर्ड ले वापस ला सकथव।';
  @override
  String get confirmTrashReport =>
      'का ए रिपोर्ट ल हटाए गे रिकॉर्ड म भेजना हे? बाद म प्रोफ़ाइल → हटाए गे रिकॉर्ड ले वापस ला सकथव।';
  @override
  String get movedToTrash => 'हटाए गे रिकॉर्ड म भेज दे गे।';

  @override
  String get medicinesTitle => 'दवई';
  @override
  String get doctorVisitsTitle => 'डाक्टर ले भेंट';
  @override
  String get addMedicine => 'दवई जोड़व';
  @override
  String get addDoctorVisit => 'डाक्टर भेंट जोड़व';
  @override
  String get medicinesEmpty => 'ए घाव बर कोनो दवई नइ लिखे गे हे।';
  @override
  String get doctorVisitsEmpty => 'ए घाव बर कोनो डाक्टर भेंट नइ लिखे गे हे।';
  @override
  String get medicinesNote => 'सिरिफ ओही दवई लिखव जउन डाक्टर या स्वास्थ्य कर्मी दे हे। ए ऐप कभू दवई नइ बतावय।';
  @override
  String get doctorNotesNote => 'डाक्टर या स्वास्थ्य कर्मी जउन कहिस, ओला लिखव। ए ऐप खुद इलाज के सलाह नइ बनावय।';
  @override
  String get medicineName => 'दवई के नाँव';
  @override
  String get medicineNameRequired => 'किरपा करके दवई के नाँव लिखव।';
  @override
  String get medicineInstructions => 'डाक्टर के निर्देश (कहूँ दे हे त)';
  @override
  String get startDate => 'सुरू करे के तारीख';
  @override
  String get endDate => 'बंद करे के तारीख (कहूँ पता हे त)';
  @override
  String get notesLabel => 'टिप्पणी (मन होय त)';
  @override
  String get enteredByLabel => 'एला कोन लिखत हे?';
  @override
  String get writtenBy => 'लिखइया';
  @override
  String get enteredByPatient => 'मरीज या परिवार';
  @override
  String get enteredByHealthWorker => 'स्वास्थ्य कर्मी';
  @override
  String get statusActive => 'अभी खावत हन';
  @override
  String get statusChanged => 'बदले गे';
  @override
  String get statusStopped => 'बंद करे गे';
  @override
  String get markChanged => 'दवई बदलिस';
  @override
  String get markStopped => 'दवई बंद होइस';
  @override
  String get confirmEndMedicine => 'जुन्ना जानकारी इतिहास म रहिही, आज के तारीख बंद करे के तारीख होही। आघू बढ़व?';
  @override
  String get visitDate => 'भेंट के तारीख';
  @override
  String get professionalName => 'डाक्टर / स्वास्थ्य कर्मी के नाँव (मन होय त)';
  @override
  String get observations => 'डाक्टर का देखिस';
  @override
  String get advice => 'दे गे सलाह';
  @override
  String get followUpDate => 'अगला भेंट (कहूँ बताय हे त)';
  @override
  String get noteNeedsText => 'डाक्टर का देखिस या का सलाह दिस, ओला लिखव।';
  @override
  String get chooseDate => 'तारीख चुनव';

  @override
  String get profileTitle => 'मोर प्रोफ़ाइल';
  @override
  String get profileVoice =>
      'इहाँ तुमन अपन जानकारी देख अउ बदल सकथव, भाखा बदल सकथव, आवाज़ के निर्देश सेट कर सकथव, हटाए गे रिकॉर्ड देख सकथव या दूसर मरीज चुन सकथव।';
  @override
  String get editProfile => 'प्रोफ़ाइल बदलव';
  @override
  String get saveProfile => 'प्रोफ़ाइल सेव करव';
  @override
  String get profileSaved => 'प्रोफ़ाइल सेव हो गे।';
  @override
  String get voiceSettingsTitle => 'आवाज़ म निर्देश';
  @override
  String get trashBin => 'हटाए गे रिकॉर्ड';
  @override
  String get privacy => 'गोपनीयता';
  @override
  String get aboutApp => 'ऐप के बारे म';

  @override
  String get voiceOn => 'सुने के बटन देखावव';
  @override
  String get voiceSlow => 'धीरे बोलव';
  @override
  String get voicePlaySample => 'नमूना सुनव';

  @override
  String get trashEmpty => 'हटाए गे रिकॉर्ड म कुछु नइ हे।';
  @override
  String get restore => 'वापस लावव';
  @override
  String get deleteForever => 'हमेसा बर हटावव';
  @override
  String get confirmDeleteForever => 'का एला हमेसा बर हटाना हे? फोटो अउ रिपोर्ट ए फोन ले मिट जाही अउ वापस नइ आ सकय।';
  @override
  String get restored => 'वापस आ गे।';
  @override
  String get deletedForever => 'हमेसा बर हटा दे गे।';
  @override
  String get trashWound => 'घाव';
  @override
  String get trashReport => 'रिपोर्ट';
  @override
  String get deletedOn => 'हटाए गे';

  @override
  String get deleteAllData => 'मोर जम्मो डेटा हटावव';
  @override
  String get confirmDeleteAll =>
      'का तुंहर प्रोफ़ाइल, जम्मो घाव, फोटो, रिपोर्ट, दवई अउ डाक्टर नोट ल ए फोन ले हमेसा बर हटा देना हे? ए वापस नइ हो सकय।';
  @override
  String get idIsNotPassword =>
      '15 दिन वाला मरीज आईडी जाँच सिरिफ अनजान मन ल रोकथे। ए पासवर्ड नो हे — अपन फोन ल घलो लॉक रखव।';

  @override
  String get aboutBody =>
      'WoundCare मरीज मन ल घर म घाव के फोटो रिकॉर्ड करे म मदद करथे अउ बताथे कि कब इलाज बर जाना चाही। ए सिरिफ फैसला म मदद बर एक शोध ऐप हे।';
  @override
  String get applicationLabel => 'ऐप';
  @override
  String get projectTitleLabel => 'परियोजना';
  @override
  String get designedBy => 'डिज़ाइन अउ विकास';
  @override
  String get modelTeamNote => 'AI मॉडल ल प्रोजेक्ट के मॉडल टीम अलग ले तियार करथे।';
  @override
  String get versionLabel => 'संस्करण';
  @override
  String get modelLabel => 'जाँच मॉडल';
  @override
  String get modelDemo => 'डेमो — अभी असली AI मॉडल ले नइ जुड़े हे';
}
