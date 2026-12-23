import 'app_language.dart';
import 'app_strings.dart';

/// Hindi (Devanagari). DRAFT — needs review by a fluent Hindi speaker;
/// medical wording needs doctor approval.
class HindiStrings extends AppStrings {
  const HindiStrings();

  @override
  AppLanguage get language => AppLanguage.hindi;

  @override
  String get navHome => 'होम';
  @override
  String get navCamera => 'कैमरा';
  @override
  String get navProfile => 'प्रोफ़ाइल';
  @override
  String get listen => 'सुनें';
  @override
  String get stopSpeaking => 'रोकें';
  @override
  String get voiceUnavailable => 'इस फ़ोन पर इस भाषा में आवाज़ उपलब्ध नहीं है।';
  @override
  String get voiceHindiForChhattisgarhi => 'इसकी छत्तीसगढ़ी रिकॉर्डिंग अभी नहीं है। हिंदी आवाज़ लिखा हुआ पढ़ रही है।';
  @override
  String get continueLabel => 'आगे बढ़ें';
  @override
  String get cancel => 'रद्द करें';
  @override
  String get saveLabel => 'सेव करें';
  @override
  String get yes => 'हाँ';
  @override
  String get no => 'नहीं';
  @override
  String get done => 'पूरा हुआ';
  @override
  String get tryAgain => 'फिर से कोशिश करें';
  @override
  String get somethingWentWrong => 'कुछ गड़बड़ हो गई। कृपया फिर से कोशिश करें।';
  @override
  String get recordSaved => 'सेव हो गया।';
  @override
  String get disclaimer =>
      'यह ऐप निर्णय में सहायता के लिए जानकारी देता है, यह डॉक्टर का निदान नहीं है। '
      'कृपया योग्य स्वास्थ्य कर्मी की सलाह मानें।';
  @override
  String get demoBanner =>
      'डेमो — सिर्फ़ परीक्षण के लिए। AI मॉडल जुड़ा नहीं है और आपकी फ़ोटो की जाँच नहीं हुई है। '
      'यह असली जाँच नहीं है।';
  @override
  String get demoAnalysing => 'डेमो नतीजा तैयार हो रहा है… फ़ोटो की जाँच नहीं होती।';
  @override
  String get demoPhotosNotAnalysed =>
      'डेमो: किसी फ़ोटो की जाँच नहीं हुई। नतीजा सिर्फ़ आपके जवाबों और एक तय परीक्षण मान से बना है। '
      'फ़ोटो आपके स्वास्थ्य कर्मी के देखने के लिए सेव हैं।';
  @override
  String get demoDraftQuestions => 'डेमो परीक्षण — ये सवाल अभी मसौदा हैं, डॉक्टरों ने अभी मंज़ूरी नहीं दी है।';
  @override
  String get draftClinicalWarning =>
      'विकास परीक्षण — ये सवाल अभी मसौदा हैं, डॉक्टरों ने मंज़ूरी नहीं दी है। नतीजे सिर्फ़ परीक्षण के लिए हैं।';
  @override
  String get clinicalBlockedDraftQuestions =>
      'इन सवालों को अभी डॉक्टरों की मंज़ूरी नहीं मिली है, इसलिए असली जाँच नहीं हो सकती। '
      'कृपया प्रोजेक्ट टीम से संपर्क करें।';
  @override
  String get voiceSourceRecording => 'मंज़ूर की गई रिकॉर्डिंग चल रही है।';
  @override
  String get voiceSourceTts => 'फ़ोन की आवाज़ (कंप्यूटर से बनी) — इंसान की रिकॉर्डिंग नहीं।';

  @override
  String get chooseLanguage => 'अपनी भाषा चुनें';
  @override
  String get changeLanguage => 'भाषा बदलें';

  @override
  String get welcomeTitle => 'WoundCare में आपका स्वागत है';
  @override
  String get welcomeSubtitle => 'घर पर अपने घाव की जाँच करें और उसका रिकॉर्ड रखें।';
  @override
  String get newPatient => 'नया मरीज़';
  @override
  String get alreadyRegistered => 'पहले से दर्ज हूँ';
  @override
  String get welcomeVoice =>
      'अगर आप पहली बार यह ऐप चला रहे हैं, तो नया मरीज़ दबाएँ। '
      'अगर आपके पास पहले से मरीज़ आईडी नंबर है, तो पहले से दर्ज हूँ दबाएँ।';

  @override
  String get registerTitle => 'नया मरीज़';
  @override
  String get registerIntro => 'कृपया ये जानकारी भरें।';
  @override
  String get nameLabel => 'नाम';
  @override
  String get ageLabel => 'उम्र (साल)';
  @override
  String get villageLabel => 'गाँव';
  @override
  String get nameRequired => 'कृपया नाम लिखें।';
  @override
  String get ageInvalid => 'कृपया उम्र साल में लिखें।';
  @override
  String get villageRequired => 'कृपया गाँव का नाम लिखें।';
  @override
  String get lettersOnly => 'कृपया केवल अक्षर और खाली जगह लिखें। अंक और चिह्न नहीं लिख सकते।';
  @override
  String get registerVoice => 'मरीज़ का नाम, उम्र साल में और गाँव का नाम लिखें। फिर आगे बढ़ें दबाएँ।';

  @override
  String get consentTitle => 'शुरू करने से पहले';
  @override
  String get consentPoint1 => 'यह ऐप आपके घाव की फ़ोटो लेने और कुछ आसान सवालों के जवाब देने में मदद करता है।';
  @override
  String get consentPoint2 =>
      'यह आपको आगे क्या करना है, यह तय करने में सलाह देता है। यह डॉक्टर नहीं है। यह बीमारी का निदान या दवा नहीं बताता।';
  @override
  String get consentPoint3 =>
      'आपकी जानकारी और फ़ोटो सिर्फ़ इसी फ़ोन में, ताले में बंद (एन्क्रिप्टेड) रूप में रखी जाती हैं। ये कहीं भेजी नहीं जातीं।';
  @override
  String get consentPoint4 => 'आपकी मरीज़ आईडी पासवर्ड नहीं है। इसे दूसरों के साथ साझा न करें।';
  @override
  String get consentPoint5 => 'आप कभी भी अपनी फ़ोटो और रिकॉर्ड हटा सकते हैं।';
  @override
  String get consentAgree => 'मैं समझ गया/गई और सहमत हूँ';

  @override
  String get yourPatientId => 'आपकी मरीज़ आईडी';
  @override
  String get patientIdLabel => 'मरीज़ आईडी';
  @override
  String get patientIdWriteDown =>
      'यह नंबर कागज़ पर लिखकर संभालकर रखें। अपना रिकॉर्ड फिर से खोलने के लिए इसकी ज़रूरत होगी।';
  @override
  String get goToHome => 'होम पर जाएँ';

  @override
  String get enterPatientId => 'अपनी मरीज़ आईडी लिखें';
  @override
  String get patientIdHint => '6 अंकों का नंबर';
  @override
  String get findRecord => 'मेरा रिकॉर्ड खोलें';
  @override
  String get idInvalid => 'कृपया 6 अंकों की मरीज़ आईडी लिखें।';
  @override
  String get idNotFound =>
      'इस नंबर का कोई रिकॉर्ड इस फ़ोन में नहीं है। रिकॉर्ड सिर्फ़ उसी फ़ोन में रहता है जिसमें मरीज़ दर्ज हुआ था।';
  @override
  String get registerInstead => 'नए मरीज़ के रूप में दर्ज करें';
  @override
  String get returningVoice => 'जो 6 अंकों की मरीज़ आईडी आपने लिखकर रखी थी, उसे लिखें। फिर मेरा रिकॉर्ड खोलें दबाएँ।';

  @override
  String get lockTitle => 'फिर से स्वागत है';
  @override
  String get lockBody =>
      'यह ऐप 15 दिन से इस्तेमाल नहीं हुआ। आपकी गोपनीयता के लिए, कृपया अपनी 6 अंकों की मरीज़ आईडी लिखें।';
  @override
  String get lockWrongId => 'यह नंबर मेल नहीं खाता। कृपया जाँचकर फिर से कोशिश करें।';
  @override
  String get unlock => 'खोलें';
  @override
  String get switchPatient => 'दूसरा मरीज़';
  @override
  String get confirmSwitchPatient =>
      'क्या इस फ़ोन पर ये रिकॉर्ड बंद करें? ये सेव रहेंगे। फिर से खोलने के लिए मरीज़ आईडी चाहिए होगी।';

  @override
  String get homeGreeting => 'नमस्ते';
  @override
  String get homeVoice =>
      'घाव जाँचने के लिए मेरा घाव जाँचें दबाएँ। '
      'आपके घाव और रिपोर्ट इसी स्क्रीन पर दिखते हैं। अपनी जानकारी या भाषा बदलने के लिए प्रोफ़ाइल दबाएँ।';
  @override
  String get checkMyWound => 'मेरा घाव जाँचें';
  @override
  String get addNewWound => 'नया घाव जोड़ें';
  @override
  String get myWoundsTitle => 'मेरे घाव';
  @override
  String get myWoundsEmpty => 'अभी कोई घाव नहीं जोड़ा गया है। शुरू करने के लिए “मेरा घाव जाँचें” दबाएँ।';
  @override
  String get reportsTitle => 'पिछली रिपोर्ट';
  @override
  String get reportsEmpty => 'आपके घाव की रिपोर्ट यहाँ दिखेंगी।';
  @override
  String get lastChecked => 'पिछली जाँच';
  @override
  String get frontLabel => 'आगे';
  @override
  String get backLabel => 'पीछे';
  @override
  String get yourRight => 'आपका दायाँ';
  @override
  String get yourLeft => 'आपका बायाँ';

  @override
  String get whichWoundTitle => 'कौन-सा घाव?';
  @override
  String get whichWoundExisting => 'जिस घाव की जाँच करनी है, उसे चुनें:';
  @override
  String get whichWoundVoice => 'जिस घाव की जाँच करनी है, उसे दबाएँ। दूसरे घाव के लिए नया घाव जोड़ें दबाएँ।';
  @override
  String get checkThisWound => 'यह घाव जाँचें';
  @override
  String get locationTitle => 'नया घाव कहाँ है?';
  @override
  String get locationTapBody => 'शरीर पर उस जगह को दबाएँ जहाँ घाव है।';
  @override
  String get selectedLabel => 'चुना गया';
  @override
  String get locationVoice => 'शरीर की तस्वीर पर उस जगह को दबाएँ जहाँ नया घाव है। फिर आगे बढ़ें दबाएँ।';

  @override
  String get cameraTitle => 'घाव की फ़ोटो';
  @override
  String get cameraInstruction =>
      'घाव को घेरे के अंदर रखें, ताकि घेरा ज़्यादातर भर जाए। अच्छी रोशनी में फ़ोन को स्थिर पकड़ें।';
  @override
  String get cameraPrivacyTip => 'फ़ोटो में अपना चेहरा, टैटू या गहने न आने दें।';
  @override
  String get photosHelp => 'आप 4 तक फ़ोटो ले सकते हैं। सबसे साफ़ फ़ोटो को मुख्य फ़ोटो बनाएँ।';
  @override
  String get takePhoto => 'फ़ोटो लें';
  @override
  String get addPhoto => 'फ़ोटो जोड़ें';
  @override
  String get uploadFromGallery => 'गैलरी से फ़ोटो चुनें';
  @override
  String get retake => 'दोबारा लें';
  @override
  String get removePhoto => 'हटाएँ';
  @override
  String get makePrimary => 'मुख्य फ़ोटो बनाएँ';
  @override
  String get primaryLabel => 'मुख्य फ़ोटो';
  @override
  String get maxPhotosReached => 'आपके पास 4 फ़ोटो हैं — इससे ज़्यादा नहीं ले सकते।';
  @override
  String get confirmDiscardPhotos => 'क्या यह जाँच छोड़नी है? ली गई फ़ोटो सेव नहीं होंगी।';
  @override
  String get discard => 'बिना सेव किए छोड़ें';
  @override
  String get photoNeedsRetake => 'आगे बढ़ने से पहले चेतावनी वाली फ़ोटो दोबारा लें या हटाएँ।';
  @override
  String get checkingPhoto => 'फ़ोटो जाँची जा रही है…';
  @override
  String get photoOk => 'फ़ोटो साफ़ है।';
  @override
  String get photoOkNote => 'यह सिर्फ़ जाँचता है कि फ़ोटो साफ़ है। इससे यह पता नहीं चलता कि घाव सुरक्षित है या नहीं।';
  @override
  String get qualityTooDark => 'फ़ोटो बहुत अँधेरी है। अच्छी रोशनी में फिर से लें।';
  @override
  String get qualityTooBright => 'फ़ोटो में बहुत ज़्यादा रोशनी है। सीधी धूप या तेज़ रोशनी से हटकर लें।';
  @override
  String get qualityBlurry => 'फ़ोटो धुंधली है। कृपया कैमरा स्थिर पकड़ें।';
  @override
  String get qualityUnreadable => 'फ़ोटो पढ़ी नहीं जा सकी। कृपया फिर से लें।';
  @override
  String get cameraUnavailable => 'इस फ़ोन पर कैमरा शुरू नहीं हो सका।';
  @override
  String get cameraPermissionDenied => 'कैमरे की अनुमति चाहिए। कृपया फ़ोन की सेटिंग में कैमरे की अनुमति दें।';
  @override
  String photoLabel(int number) => 'फ़ोटो $number';

  @override
  String get regionHead => 'सिर';
  @override
  String get regionChest => 'छाती';
  @override
  String get regionAbdomen => 'पेट';
  @override
  String get regionRightArm => 'दाईं बाँह';
  @override
  String get regionLeftArm => 'बाईं बाँह';
  @override
  String get regionRightHand => 'दायाँ हाथ';
  @override
  String get regionLeftHand => 'बायाँ हाथ';
  @override
  String get regionRightThigh => 'दाईं जाँघ';
  @override
  String get regionLeftThigh => 'बाईं जाँघ';
  @override
  String get regionRightLeg => 'दाईं टाँग';
  @override
  String get regionLeftLeg => 'बाईं टाँग';
  @override
  String get regionRightFoot => 'दायाँ पैर';
  @override
  String get regionLeftFoot => 'बायाँ पैर';
  @override
  String get regionBackOfHead => 'सिर का पिछला हिस्सा';
  @override
  String get regionUpperBack => 'ऊपरी पीठ';
  @override
  String get regionLowerBack => 'निचली पीठ (कमर)';
  @override
  String get regionLeftElbow => 'बाईं कोहनी';
  @override
  String get regionRightElbow => 'दाईं कोहनी';
  @override
  String get regionLeftButtock => 'बायाँ कूल्हा';
  @override
  String get regionRightButtock => 'दायाँ कूल्हा';
  @override
  String get regionLeftCalf => 'बाईं पिंडली';
  @override
  String get regionRightCalf => 'दाईं पिंडली';
  @override
  String get regionLeftHeel => 'बाईं एड़ी';
  @override
  String get regionRightHeel => 'दाईं एड़ी';

  @override
  String get questionsTitle => 'कुछ सवाल';
  @override
  String get questionsIntro => 'इस घाव के बारे में हाँ या नहीं में जवाब दें।';
  @override
  String get questionsLoadError => 'सवाल लोड नहीं हो सके, इसलिए जाँच नहीं हो सकती। कृपया प्रोजेक्ट टीम से संपर्क करें।';

  @override
  String get analysing => 'घाव की फ़ोटो जाँची जा रही है…';
  @override
  String get needRetakeTitle => 'कृपया फ़ोटो दोबारा लें';
  @override
  String get needRetakeBody => 'फ़ोटो में घाव साफ़ नहीं दिखा। घाव को घेरे के अंदर रखकर फ़ोटो दोबारा लें।';

  @override
  String get resultTitle => 'नतीजा';
  @override
  String get reportTitle => 'रिपोर्ट';
  @override
  String get nextStepLabel => 'आगे क्या करें';
  @override
  String get answersLabel => 'आपके जवाब';
  @override
  String get photosLabel => 'फ़ोटो';
  @override
  String analysedPhotoNote(int number) => 'मॉडल ने सभी $number फ़ोटो जाँचीं।';
  @override
  String get tier0Title => 'ठीक हो रहा है';
  @override
  String get tier1Title => 'ठीक हो रहा है';
  @override
  String get tier2Title => 'ठीक हो रहा है';
  @override
  String get tier3Title => 'ठीक नहीं हो रहा';
  @override
  String get tier0Action => 'सामान्य देखभाल जारी रखें। कुछ भी बदले तो फिर से जाँचें।';
  @override
  String get tier1Action => 'घाव को साफ़ रखें और जाँचते रहें। अगर ठीक न हो रहा हो तो स्वास्थ्य कर्मी से मिलें।';
  @override
  String get tier2Action => 'जल्द ही क्लिनिक, आशा कार्यकर्ता या नर्स के पास जाएँ।';
  @override
  String get tier3Action => 'अभी अस्पताल जाएँ।';

  @override
  String get compareTitle => 'पहली और सबसे नई फ़ोटो';
  @override
  String get compareFirst => 'पहली';
  @override
  String get compareLatest => 'सबसे नई';
  @override
  String get compareNote =>
      'रोशनी, दूरी और कोण की वजह से फ़ोटो अलग दिख सकती हैं। सिर्फ़ फ़ोटो देखकर घाव भरने का अंदाज़ा न लगाएँ — स्वास्थ्य कर्मी की सलाह मानें।';
  @override
  String get historyEmpty => 'इस घाव की कोई रिपोर्ट नहीं है।';
  @override
  String get moveToTrash => 'हटाए गए रिकॉर्ड में भेजें';
  @override
  String get confirmTrashWound =>
      'क्या इस घाव और इसकी सारी रिपोर्ट को हटाए गए रिकॉर्ड में भेजें? आप बाद में प्रोफ़ाइल → हटाए गए रिकॉर्ड से वापस ला सकते हैं।';
  @override
  String get confirmTrashReport =>
      'क्या इस रिपोर्ट को हटाए गए रिकॉर्ड में भेजें? आप बाद में प्रोफ़ाइल → हटाए गए रिकॉर्ड से वापस ला सकते हैं।';
  @override
  String get movedToTrash => 'हटाए गए रिकॉर्ड में भेज दिया गया।';

  @override
  String get medicinesTitle => 'दवाइयाँ';
  @override
  String get doctorVisitsTitle => 'डॉक्टर से मुलाकात';
  @override
  String get addMedicine => 'दवा जोड़ें';
  @override
  String get addDoctorVisit => 'डॉक्टर मुलाकात जोड़ें';
  @override
  String get medicinesEmpty => 'इस घाव के लिए कोई दवा नहीं लिखी गई है।';
  @override
  String get doctorVisitsEmpty => 'इस घाव के लिए कोई डॉक्टर मुलाकात नहीं लिखी गई है।';
  @override
  String get medicinesNote => 'सिर्फ़ वही दवा लिखें जो डॉक्टर या स्वास्थ्य कर्मी ने दी हो। यह ऐप कभी दवा नहीं बताता।';
  @override
  String get doctorNotesNote => 'डॉक्टर या स्वास्थ्य कर्मी ने जो कहा, वह लिखें। यह ऐप खुद चिकित्सा सलाह नहीं बनाता।';
  @override
  String get medicineName => 'दवा का नाम';
  @override
  String get medicineNameRequired => 'कृपया दवा का नाम लिखें।';
  @override
  String get medicineInstructions => 'डॉक्टर के निर्देश (अगर दिए हों)';
  @override
  String get startDate => 'शुरू करने की तारीख';
  @override
  String get endDate => 'बंद करने की तारीख (अगर पता हो)';
  @override
  String get notesLabel => 'टिप्पणी (वैकल्पिक)';
  @override
  String get enteredByLabel => 'यह कौन लिख रहा है?';
  @override
  String get writtenBy => 'लिखने वाले';
  @override
  String get enteredByPatient => 'मरीज़ या परिवार';
  @override
  String get enteredByHealthWorker => 'स्वास्थ्य कर्मी';
  @override
  String get statusActive => 'अभी ले रहे हैं';
  @override
  String get statusChanged => 'बदली गई';
  @override
  String get statusStopped => 'बंद की गई';
  @override
  String get markChanged => 'दवा बदली गई';
  @override
  String get markStopped => 'दवा बंद हुई';
  @override
  String get confirmEndMedicine => 'पुरानी जानकारी इतिहास में रहेगी, आज की तारीख बंद करने की तारीख होगी। आगे बढ़ें?';
  @override
  String get visitDate => 'मुलाकात की तारीख';
  @override
  String get professionalName => 'डॉक्टर / स्वास्थ्य कर्मी का नाम (वैकल्पिक)';
  @override
  String get observations => 'डॉक्टर ने क्या देखा';
  @override
  String get advice => 'दी गई सलाह';
  @override
  String get followUpDate => 'अगली मुलाकात (अगर बताई हो)';
  @override
  String get noteNeedsText => 'डॉक्टर ने क्या देखा या क्या सलाह दी, वह लिखें।';
  @override
  String get chooseDate => 'तारीख चुनें';

  @override
  String get profileTitle => 'मेरी प्रोफ़ाइल';
  @override
  String get profileVoice =>
      'यहाँ आप अपनी जानकारी देख और बदल सकते हैं, भाषा बदल सकते हैं, आवाज़ में निर्देश सेट कर सकते हैं, हटाए गए रिकॉर्ड देख सकते हैं या दूसरा मरीज़ चुन सकते हैं।';
  @override
  String get editProfile => 'प्रोफ़ाइल बदलें';
  @override
  String get saveProfile => 'प्रोफ़ाइल सेव करें';
  @override
  String get profileSaved => 'प्रोफ़ाइल सेव हो गई।';
  @override
  String get voiceSettingsTitle => 'आवाज़ में निर्देश';
  @override
  String get trashBin => 'हटाए गए रिकॉर्ड';
  @override
  String get privacy => 'गोपनीयता';
  @override
  String get aboutApp => 'ऐप के बारे में';

  @override
  String get voiceOn => 'सुनने के बटन दिखाएँ';
  @override
  String get voiceSlow => 'धीरे बोलें';
  @override
  String get voicePlaySample => 'नमूना सुनें';

  @override
  String get trashEmpty => 'हटाए गए रिकॉर्ड में कुछ नहीं है।';
  @override
  String get restore => 'वापस लाएँ';
  @override
  String get deleteForever => 'हमेशा के लिए हटाएँ';
  @override
  String get confirmDeleteForever =>
      'क्या इसे हमेशा के लिए हटाना है? फ़ोटो और रिपोर्ट इस फ़ोन से मिट जाएँगी और वापस नहीं आ सकेंगी।';
  @override
  String get restored => 'वापस आ गया।';
  @override
  String get deletedForever => 'हमेशा के लिए हटा दिया गया।';
  @override
  String get trashWound => 'घाव';
  @override
  String get trashReport => 'रिपोर्ट';
  @override
  String get deletedOn => 'हटाया गया';

  @override
  String get deleteAllData => 'मेरा सारा डेटा हटाएँ';
  @override
  String get confirmDeleteAll =>
      'क्या आपकी प्रोफ़ाइल, सारे घाव, फ़ोटो, रिपोर्ट, दवाइयाँ और डॉक्टर नोट इस फ़ोन से हमेशा के लिए हटा दें? यह वापस नहीं हो सकता।';
  @override
  String get idIsNotPassword =>
      '15 दिन वाली मरीज़ आईडी जाँच सिर्फ़ अनजान लोगों को रोकती है। यह पासवर्ड नहीं है — अपना फ़ोन भी लॉक रखें।';

  @override
  String get aboutBody =>
      'WoundCare मरीज़ों को घर पर घाव की फ़ोटो रिकॉर्ड करने में मदद करता है और बताता है कि कब इलाज के लिए जाना चाहिए। यह केवल निर्णय में सहायता के लिए एक शोध ऐप है।';
  @override
  String get applicationLabel => 'ऐप';
  @override
  String get projectTitleLabel => 'परियोजना';
  @override
  String get designedBy => 'डिज़ाइन और विकास';
  @override
  String get modelTeamNote => 'AI मॉडल को प्रोजेक्ट की मॉडल टीम अलग से तैयार करती है।';
  @override
  String get versionLabel => 'संस्करण';
  @override
  String get modelLabel => 'जाँच मॉडल';
  @override
  String get modelDemo => 'डेमो — अभी असली AI मॉडल से नहीं जुड़ा है';
}
