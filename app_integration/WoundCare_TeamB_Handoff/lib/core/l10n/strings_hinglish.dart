import 'app_language.dart';
import 'app_strings.dart';

/// Hinglish = Hindi written in Roman (English) letters.
/// DRAFT — needs review; medical wording needs doctor approval.
/// (Voice for Hinglish speaks the Hindi version — see VoiceService.)
class HinglishStrings extends AppStrings {
  const HinglishStrings();

  @override
  AppLanguage get language => AppLanguage.hinglish;

  @override
  String get navHome => 'Home';
  @override
  String get navCamera => 'Camera';
  @override
  String get navProfile => 'Profile';
  @override
  String get listen => 'Suniye';
  @override
  String get stopSpeaking => 'Rokein';
  @override
  String get voiceUnavailable => 'Is phone par is bhasha mein awaaz uplabdh nahi hai.';
  @override
  String get voiceHindiForChhattisgarhi =>
      'Iski Chhattisgarhi recording abhi nahi hai. Hindi awaaz likha hua padh rahi hai.';
  @override
  String get continueLabel => 'Aage badhein';
  @override
  String get cancel => 'Radd karein';
  @override
  String get saveLabel => 'Save karein';
  @override
  String get yes => 'Haan';
  @override
  String get no => 'Nahi';
  @override
  String get done => 'Poora hua';
  @override
  String get tryAgain => 'Phir se koshish karein';
  @override
  String get somethingWentWrong => 'Kuch gadbad ho gayi. Kripya phir se koshish karein.';
  @override
  String get recordSaved => 'Save ho gaya.';
  @override
  String get disclaimer =>
      'Yeh app nirnay mein sahayata ke liye jaankari deta hai, yeh doctor ka nidaan nahi hai. '
      'Kripya yogya swasthya karmi ki salah maanein.';
  @override
  String get demoBanner =>
      'DEMO — sirf pareekshan ke liye. AI model juda nahi hai aur aapki photo ki jaanch NAHI hui hai. '
      'Yeh asli jaanch nahi hai.';
  @override
  String get demoAnalysing => 'DEMO nateeja taiyaar ho raha hai… Photo ki jaanch nahi hoti.';
  @override
  String get demoPhotosNotAnalysed =>
      'DEMO: kisi photo ki jaanch nahi hui. Nateeja sirf aapke jawaabon aur ek tay test maan se bana hai. '
      'Photo aapke swasthya karmi ke dekhne ke liye save hain.';
  @override
  String get demoDraftQuestions =>
      'DEMO pareekshan — yeh sawaal abhi draft hain, doctoron ne abhi manzoori nahi di hai.';
  @override
  String get draftClinicalWarning =>
      'Development pareekshan — yeh sawaal abhi draft hain, doctoron ne manzoori nahi di hai. Nateeje sirf pareekshan ke liye hain.';
  @override
  String get clinicalBlockedDraftQuestions =>
      'In sawaalon ko abhi doctoron ki manzoori nahi mili hai, isliye asli jaanch nahi ho sakti. '
      'Kripya project team se sampark karein.';
  @override
  String get voiceSourceRecording => 'Manzoor ki gayi recording chal rahi hai.';
  @override
  String get voiceSourceTts => 'Phone ki awaaz (computer se bani) — insaan ki recording nahi.';

  @override
  String get chooseLanguage => 'Apni bhasha chunein';
  @override
  String get changeLanguage => 'Bhasha badlein';

  @override
  String get welcomeTitle => 'WoundCare mein aapka swagat hai';
  @override
  String get welcomeSubtitle => 'Ghar par apne ghaav ki jaanch karein aur uska record rakhein.';
  @override
  String get newPatient => 'Naya mareez';
  @override
  String get alreadyRegistered => 'Pehle se darj hoon';
  @override
  String get welcomeVoice =>
      'Agar aap pehli baar yeh app chala rahe hain, to Naya mareez dabaayein. '
      'Agar aapke paas pehle se Mareez ID number hai, to Pehle se darj hoon dabaayein.';

  @override
  String get registerTitle => 'Naya mareez';
  @override
  String get registerIntro => 'Kripya yeh jaankari bharein.';
  @override
  String get nameLabel => 'Naam';
  @override
  String get ageLabel => 'Umar (saal)';
  @override
  String get villageLabel => 'Gaon';
  @override
  String get nameRequired => 'Kripya naam likhein.';
  @override
  String get ageInvalid => 'Kripya umar saal mein likhein.';
  @override
  String get villageRequired => 'Kripya gaon ka naam likhein.';
  @override
  String get lettersOnly => 'Kripya sirf akshar aur space likhein. Number aur nishaan nahi likh sakte.';
  @override
  String get registerVoice => 'Mareez ka naam, umar saal mein aur gaon ka naam likhein. Phir Aage badhein dabaayein.';

  @override
  String get consentTitle => 'Shuru karne se pehle';
  @override
  String get consentPoint1 =>
      'Yeh app aapke ghaav ki photo lene aur kuch aasaan sawaalon ke jawaab dene mein madad karta hai.';
  @override
  String get consentPoint2 =>
      'Yeh aapko aage kya karna hai, yeh tay karne mein salah deta hai. Yeh doctor nahi hai. Yeh bimari ka nidaan ya dawa nahi batata.';
  @override
  String get consentPoint3 =>
      'Aapki jaankari aur photo sirf isi phone mein, taale mein band (encrypted) roop mein rakhi jaati hain. Yeh kahin bheji nahi jaatin.';
  @override
  String get consentPoint4 => 'Aapki Mareez ID password nahi hai. Ise doosron ke saath share na karein.';
  @override
  String get consentPoint5 => 'Aap kabhi bhi apni photo aur record hata sakte hain.';
  @override
  String get consentAgree => 'Main samajh gaya/gayi aur sahmat hoon';

  @override
  String get yourPatientId => 'Aapki Mareez ID';
  @override
  String get patientIdLabel => 'Mareez ID';
  @override
  String get patientIdWriteDown =>
      'Yeh number kaagaz par likhkar sambhaal kar rakhein. Apna record phir se kholne ke liye iski zaroorat hogi.';
  @override
  String get goToHome => 'Home par jaayein';

  @override
  String get enterPatientId => 'Apni Mareez ID likhein';
  @override
  String get patientIdHint => '6 ankon ka number';
  @override
  String get findRecord => 'Mera record kholein';
  @override
  String get idInvalid => 'Kripya 6 ankon ki Mareez ID likhein.';
  @override
  String get idNotFound =>
      'Is number ka koi record is phone mein nahi hai. Record sirf usi phone mein rehta hai jismein mareez darj hua tha.';
  @override
  String get registerInstead => 'Naye mareez ke roop mein darj karein';
  @override
  String get returningVoice =>
      'Jo 6 ankon ki Mareez ID aapne likhkar rakhi thi, use likhein. Phir Mera record kholein dabaayein.';

  @override
  String get lockTitle => 'Phir se swagat hai';
  @override
  String get lockBody =>
      'Yeh app 15 din se istemaal nahi hua. Aapki gopniyata ke liye, kripya apni 6 ankon ki Mareez ID likhein.';
  @override
  String get lockWrongId => 'Yeh number mel nahi khaata. Kripya jaanchkar phir se koshish karein.';
  @override
  String get unlock => 'Kholein';
  @override
  String get switchPatient => 'Doosra mareez';
  @override
  String get confirmSwitchPatient =>
      'Kya is phone par yeh record band karein? Yeh save rahenge. Phir se kholne ke liye Mareez ID chahiye hogi.';

  @override
  String get homeGreeting => 'Namaste';
  @override
  String get homeVoice =>
      'Ghaav jaanchne ke liye Mera ghaav jaanchein dabaayein. '
      'Aapke ghaav aur report isi screen par dikhte hain. Apni jaankari ya bhasha badalne ke liye Profile dabaayein.';
  @override
  String get checkMyWound => 'Mera ghaav jaanchein';
  @override
  String get addNewWound => 'Naya ghaav jodein';
  @override
  String get myWoundsTitle => 'Mere ghaav';
  @override
  String get myWoundsEmpty =>
      'Abhi koi ghaav nahi joda gaya hai. Shuru karne ke liye “Mera ghaav jaanchein” dabaayein.';
  @override
  String get reportsTitle => 'Pichhli report';
  @override
  String get reportsEmpty => 'Aapke ghaav ki report yahan dikhengi.';
  @override
  String get lastChecked => 'Pichhli jaanch';
  @override
  String get frontLabel => 'Aage';
  @override
  String get backLabel => 'Peeche';
  @override
  String get yourRight => 'Aapka daayan';
  @override
  String get yourLeft => 'Aapka baayan';

  @override
  String get whichWoundTitle => 'Kaun-sa ghaav?';
  @override
  String get whichWoundExisting => 'Jis ghaav ki jaanch karni hai, use chunein:';
  @override
  String get whichWoundVoice =>
      'Jis ghaav ki jaanch karni hai, use dabaayein. Doosre ghaav ke liye Naya ghaav jodein dabaayein.';
  @override
  String get checkThisWound => 'Yeh ghaav jaanchein';
  @override
  String get locationTitle => 'Naya ghaav kahan hai?';
  @override
  String get locationTapBody => 'Shareer par us jagah ko dabaayein jahan ghaav hai.';
  @override
  String get selectedLabel => 'Chuna gaya';
  @override
  String get locationVoice =>
      'Shareer ki tasveer par us jagah ko dabaayein jahan naya ghaav hai. Phir Aage badhein dabaayein.';

  @override
  String get cameraTitle => 'Ghaav ki photo';
  @override
  String get cameraInstruction =>
      'Ghaav ko ghere ke andar rakhein, taaki ghera zyaadatar bhar jaaye. Achhi roshni mein phone ko sthir pakdein.';
  @override
  String get cameraPrivacyTip => 'Photo mein apna chehra, tattoo ya gehne na aane dein.';
  @override
  String get photosHelp => 'Aap 4 tak photo le sakte hain. Sabse saaf photo ko mukhya photo banaayein.';
  @override
  String get takePhoto => 'Photo lein';
  @override
  String get addPhoto => 'Photo jodein';
  @override
  String get uploadFromGallery => 'Gallery se photo chunein';
  @override
  String get retake => 'Dobaara lein';
  @override
  String get removePhoto => 'Hataayein';
  @override
  String get makePrimary => 'Mukhya photo banaayein';
  @override
  String get primaryLabel => 'Mukhya photo';
  @override
  String get maxPhotosReached => 'Aapke paas 4 photo hain — isse zyaada nahi le sakte.';
  @override
  String get confirmDiscardPhotos => 'Kya yeh jaanch chhodni hai? Li gayi photo save nahi hongi.';
  @override
  String get discard => 'Bina save kiye chhodein';
  @override
  String get photoNeedsRetake => 'Aage badhne se pehle chetavani wali photo dobaara lein ya hataayein.';
  @override
  String get checkingPhoto => 'Photo jaanchi ja rahi hai…';
  @override
  String get photoOk => 'Photo saaf hai.';
  @override
  String get photoOkNote =>
      'Yeh sirf jaanchta hai ki photo saaf hai. Isse yeh pata nahi chalta ki ghaav surakshit hai ya nahi.';
  @override
  String get qualityTooDark => 'Photo bahut andheri hai. Achhi roshni mein phir se lein.';
  @override
  String get qualityTooBright => 'Photo mein bahut zyaada roshni hai. Seedhi dhoop ya tez roshni se hatkar lein.';
  @override
  String get qualityBlurry => 'Photo dhundhli hai. Kripya camera sthir pakdein.';
  @override
  String get qualityUnreadable => 'Photo padhi nahi ja saki. Kripya phir se lein.';
  @override
  String get cameraUnavailable => 'Is phone par camera shuru nahi ho saka.';
  @override
  String get cameraPermissionDenied =>
      'Camera ki anumati chahiye. Kripya phone ki setting mein camera ki anumati dein.';
  @override
  String photoLabel(int number) => 'Photo $number';

  @override
  String get regionHead => 'Sir';
  @override
  String get regionChest => 'Chhaati';
  @override
  String get regionAbdomen => 'Pet';
  @override
  String get regionRightArm => 'Daayi baanh';
  @override
  String get regionLeftArm => 'Baayi baanh';
  @override
  String get regionRightHand => 'Daayan haath';
  @override
  String get regionLeftHand => 'Baayan haath';
  @override
  String get regionRightThigh => 'Daayi jaangh';
  @override
  String get regionLeftThigh => 'Baayi jaangh';
  @override
  String get regionRightLeg => 'Daayi taang';
  @override
  String get regionLeftLeg => 'Baayi taang';
  @override
  String get regionRightFoot => 'Daayan pair';
  @override
  String get regionLeftFoot => 'Baayan pair';
  @override
  String get regionBackOfHead => 'Sir ka pichhla hissa';
  @override
  String get regionUpperBack => 'Upari peeth';
  @override
  String get regionLowerBack => 'Nichli peeth (kamar)';
  @override
  String get regionLeftElbow => 'Baayi kohni';
  @override
  String get regionRightElbow => 'Daayi kohni';
  @override
  String get regionLeftButtock => 'Baayan koolha';
  @override
  String get regionRightButtock => 'Daayan koolha';
  @override
  String get regionLeftCalf => 'Baayi pindli';
  @override
  String get regionRightCalf => 'Daayi pindli';
  @override
  String get regionLeftHeel => 'Baayi edi';
  @override
  String get regionRightHeel => 'Daayi edi';

  @override
  String get questionsTitle => 'Kuch sawaal';
  @override
  String get questionsIntro => 'Is ghaav ke baare mein Haan ya Nahi mein jawaab dein.';
  @override
  String get questionsLoadError =>
      'Sawaal load nahi ho sake, isliye jaanch nahi ho sakti. Kripya project team se sampark karein.';

  @override
  String get analysing => 'Ghaav ki photo jaanchi ja rahi hai…';
  @override
  String get needRetakeTitle => 'Kripya photo dobaara lein';
  @override
  String get needRetakeBody => 'Photo mein ghaav saaf nahi dikha. Ghaav ko ghere ke andar rakhkar photo dobaara lein.';

  @override
  String get resultTitle => 'Nateeja';
  @override
  String get reportTitle => 'Report';
  @override
  String get nextStepLabel => 'Aage kya karein';
  @override
  String get answersLabel => 'Aapke jawaab';
  @override
  String get photosLabel => 'Photo';
  @override
  String analysedPhotoNote(int number) => 'Model ne saari $number photo jaanchi.';
  @override
  String get tier0Title => 'Theek ho raha hai';
  @override
  String get tier1Title => 'Theek ho raha hai';
  @override
  String get tier2Title => 'Theek ho raha hai';
  @override
  String get tier3Title => 'Theek nahi ho raha';
  @override
  String get tier0Action => 'Saamanya dekhbhaal jaari rakhein. Kuch bhi badle to phir se jaanchein.';
  @override
  String get tier1Action =>
      'Ghaav ko saaf rakhein aur jaanchte rahein. Agar theek na ho raha ho to swasthya karmi se milein.';
  @override
  String get tier2Action => 'Jald hi clinic, ASHA karyakarta ya nurse ke paas jaayein.';
  @override
  String get tier3Action => 'Abhi aspataal jaayein.';

  @override
  String get compareTitle => 'Pehli aur sabse nayi photo';
  @override
  String get compareFirst => 'Pehli';
  @override
  String get compareLatest => 'Sabse nayi';
  @override
  String get compareNote =>
      'Roshni, doori aur kon ki wajah se photo alag dikh sakti hain. Sirf photo dekhkar ghaav bharne ka andaaza na lagaayein — swasthya karmi ki salah maanein.';
  @override
  String get historyEmpty => 'Is ghaav ki koi report nahi hai.';
  @override
  String get moveToTrash => 'Hataaye gaye record mein bhejein';
  @override
  String get confirmTrashWound =>
      'Kya is ghaav aur iski saari report ko hataaye gaye record mein bhejein? Aap baad mein Profile → Hataaye gaye record se wapas la sakte hain.';
  @override
  String get confirmTrashReport =>
      'Kya is report ko hataaye gaye record mein bhejein? Aap baad mein Profile → Hataaye gaye record se wapas la sakte hain.';
  @override
  String get movedToTrash => 'Hataaye gaye record mein bhej diya gaya.';

  @override
  String get medicinesTitle => 'Dawaiyaan';
  @override
  String get doctorVisitsTitle => 'Doctor se mulaakaat';
  @override
  String get addMedicine => 'Dawa jodein';
  @override
  String get addDoctorVisit => 'Doctor mulaakaat jodein';
  @override
  String get medicinesEmpty => 'Is ghaav ke liye koi dawa nahi likhi gayi hai.';
  @override
  String get doctorVisitsEmpty => 'Is ghaav ke liye koi doctor mulaakaat nahi likhi gayi hai.';
  @override
  String get medicinesNote =>
      'Sirf wahi dawa likhein jo doctor ya swasthya karmi ne di ho. Yeh app kabhi dawa nahi batata.';
  @override
  String get doctorNotesNote =>
      'Doctor ya swasthya karmi ne jo kaha, woh likhein. Yeh app khud medical salah nahi banata.';
  @override
  String get medicineName => 'Dawa ka naam';
  @override
  String get medicineNameRequired => 'Kripya dawa ka naam likhein.';
  @override
  String get medicineInstructions => 'Doctor ke nirdesh (agar diye hon)';
  @override
  String get startDate => 'Shuru karne ki taareekh';
  @override
  String get endDate => 'Band karne ki taareekh (agar pata ho)';
  @override
  String get notesLabel => 'Tippani (vaikalpik)';
  @override
  String get enteredByLabel => 'Yeh kaun likh raha hai?';
  @override
  String get writtenBy => 'Likhne wale';
  @override
  String get enteredByPatient => 'Mareez ya parivaar';
  @override
  String get enteredByHealthWorker => 'Swasthya karmi';
  @override
  String get statusActive => 'Abhi le rahe hain';
  @override
  String get statusChanged => 'Badli gayi';
  @override
  String get statusStopped => 'Band ki gayi';
  @override
  String get markChanged => 'Dawa badli gayi';
  @override
  String get markStopped => 'Dawa band hui';
  @override
  String get confirmEndMedicine =>
      'Purani jaankari itihaas mein rahegi, aaj ki taareekh band karne ki taareekh hogi. Aage badhein?';
  @override
  String get visitDate => 'Mulaakaat ki taareekh';
  @override
  String get professionalName => 'Doctor / swasthya karmi ka naam (vaikalpik)';
  @override
  String get observations => 'Doctor ne kya dekha';
  @override
  String get advice => 'Di gayi salah';
  @override
  String get followUpDate => 'Agli mulaakaat (agar batayi ho)';
  @override
  String get noteNeedsText => 'Doctor ne kya dekha ya kya salah di, woh likhein.';
  @override
  String get chooseDate => 'Taareekh chunein';

  @override
  String get profileTitle => 'Meri profile';
  @override
  String get profileVoice =>
      'Yahan aap apni jaankari dekh aur badal sakte hain, bhasha badal sakte hain, awaaz mein nirdesh set kar sakte hain, hataaye gaye record dekh sakte hain ya doosra mareez chun sakte hain.';
  @override
  String get editProfile => 'Profile badlein';
  @override
  String get saveProfile => 'Profile save karein';
  @override
  String get profileSaved => 'Profile save ho gayi.';
  @override
  String get voiceSettingsTitle => 'Awaaz mein nirdesh';
  @override
  String get trashBin => 'Hataaye gaye record';
  @override
  String get privacy => 'Gopniyata';
  @override
  String get aboutApp => 'App ke baare mein';

  @override
  String get voiceOn => 'Sunne ke button dikhaayein';
  @override
  String get voiceSlow => 'Dheere bolein';
  @override
  String get voicePlaySample => 'Namoona sunein';

  @override
  String get trashEmpty => 'Hataaye gaye record mein kuch nahi hai.';
  @override
  String get restore => 'Wapas laayein';
  @override
  String get deleteForever => 'Hamesha ke liye hataayein';
  @override
  String get confirmDeleteForever =>
      'Kya ise hamesha ke liye hataana hai? Photo aur report is phone se mit jaayengi aur wapas nahi aa sakengi.';
  @override
  String get restored => 'Wapas aa gaya.';
  @override
  String get deletedForever => 'Hamesha ke liye hata diya gaya.';
  @override
  String get trashWound => 'Ghaav';
  @override
  String get trashReport => 'Report';
  @override
  String get deletedOn => 'Hataaya gaya';

  @override
  String get deleteAllData => 'Mera saara data hataayein';
  @override
  String get confirmDeleteAll =>
      'Kya aapki profile, saare ghaav, photo, report, dawaiyaan aur doctor note is phone se hamesha ke liye hata dein? Yeh wapas nahi ho sakta.';
  @override
  String get idIsNotPassword =>
      '15 din wali Mareez ID jaanch sirf anjaan logon ko rokti hai. Yeh password nahi hai — apna phone bhi lock rakhein.';

  @override
  String get aboutBody =>
      'WoundCare mareezon ko ghar par ghaav ki photo record karne mein madad karta hai aur batata hai ki kab ilaaj ke liye jaana chahiye. Yeh sirf nirnay mein sahayata ke liye ek shodh app hai.';
  @override
  String get applicationLabel => 'App';
  @override
  String get projectTitleLabel => 'Pariyojana';
  @override
  String get designedBy => 'Design aur vikas';
  @override
  String get modelTeamNote => 'AI model ko project ki model team alag se taiyaar karti hai.';
  @override
  String get versionLabel => 'Sanskaran';
  @override
  String get modelLabel => 'Jaanch model';
  @override
  String get modelDemo => 'DEMO — abhi asli AI model se nahi juda hai';
}
