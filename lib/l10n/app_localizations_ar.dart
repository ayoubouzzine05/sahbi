// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class L10nAr extends L10n {
  L10nAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'MIMO';

  @override
  String get tabHome => 'صاحبي';

  @override
  String get tabChat => 'الهضرة';

  @override
  String get tabMusic => 'الموسيقى';

  @override
  String get tabSettings => 'الإعدادات';

  @override
  String get tapToTalk => 'ضغط باش تهضر';

  @override
  String get holdHint => 'ولا شد وهضر';

  @override
  String get stateIdle => 'واجد';

  @override
  String get stateListening => 'كنسمع…';

  @override
  String get stateThinking => 'كنفكر…';

  @override
  String get stateSpeaking => 'كنهضر…';

  @override
  String get stateError => 'وقع مشكل';

  @override
  String get phaseSearching => 'كنقلب فالأنترنيت…';

  @override
  String get phaseWeather => 'كنشوف الطقس…';

  @override
  String get phaseRetrying => 'كنعاود…';

  @override
  String get phaseWaking => 'لحظة صغيرة…';

  @override
  String get stopListening => 'حبس السمع';

  @override
  String get interruptSpeech => 'سكت';

  @override
  String get typeMessage => 'كتب لصاحبي…';

  @override
  String get send => 'صيفط';

  @override
  String get micOn => 'الميكرو خدام';

  @override
  String get offlineBanner =>
      'بلا أنترنيت: الأجوبة ديال الذكاء، البحث والصوت السحابي ما خدامينش';

  @override
  String get backendNotSetBanner =>
      'السيرفر ما مضبوطش. زيد العنوان فالإعدادات.';

  @override
  String get aiNotConfiguredBanner => 'الذكاء ديالي ما خدامش دابا';

  @override
  String get serverUnreachableBanner =>
      'ما قدرتش نتكونيكطا دابا، عاود من بعد شوية';

  @override
  String get aiDisabledBanner => 'الإرسال للذكاء الاصطناعي مطفي فالخصوصية';

  @override
  String get errNoInternet => 'ما كاينش الأنترنيت';

  @override
  String get errNotConfigured => 'الذكاء الاصطناعي ما مضبوطش';

  @override
  String get errServer => 'وقع شي مشكل، عاود من بعد شوية';

  @override
  String get errTimeout => 'طول بزاف، عاود';

  @override
  String get errRateLimited => 'بزاف ديال الطلبات، تسنى شوية';

  @override
  String get errInvalidOutput => 'الجواب جا خايب، عاود';

  @override
  String get errUnauthorized => 'مشكل فالتوثيق';

  @override
  String get errBadRequest => 'طلب ماشي صحيح';

  @override
  String get labelOffline => 'جواب محضر من قبل (بلا أنترنيت)';

  @override
  String get labelCommand => 'أمر محلي';

  @override
  String get retry => 'عاود';

  @override
  String get copy => 'نسخ';

  @override
  String get copied => 'تنسخ';

  @override
  String get replay => 'عاود سمع';

  @override
  String get sourcesConfirmed => 'مأكد من بزاف ديال المصادر';

  @override
  String get sourcesUnconfirmed => 'ماشي مأكد / المصادر ما متافقينش';

  @override
  String get sourceData => 'مصدر ديال المعطيات';

  @override
  String get internetNeeded => 'خاص الأنترنيت لهادشي';

  @override
  String get searchUnavailable =>
      'البحث فالأنترنيت ما متوفرش دابا، الجواب ماشي مأكد';

  @override
  String get translation => 'الترجمة';

  @override
  String get micRationaleTitle => 'صاحبي بغا يسمعك';

  @override
  String get micRationaleBody =>
      'كنحتاج الميكرو غير ملي تضغط باش تهضر. ما كنسجلش الصوت ما كنخبيهش. الميكرو كيبان ديما ملي يكون خدام.';

  @override
  String get micAllow => 'سماح';

  @override
  String get micNotNow => 'ماشي دابا';

  @override
  String get micDenied => 'بلا ميكرو، تقدر تكتب ليا';

  @override
  String get micPermanentlyDenied => 'الميكرو مسدود. حلو من إعدادات التطبيق.';

  @override
  String get openAppSettings => 'حل الإعدادات';

  @override
  String get noRecognizer =>
      'ما كاينش التعرف على الصوت فهاد التيليفون، كتب ليا';

  @override
  String get providerCloud => 'صوت سحابي';

  @override
  String get providerDevice => 'صوت التيليفون';

  @override
  String get providerTyped => 'كتابة';

  @override
  String get providerOff => 'مطفي';

  @override
  String get musicTitle => 'الموسيقى';

  @override
  String get addFiles => 'زيد أغاني';

  @override
  String get addFolder => 'زيد دوسي';

  @override
  String get demoTracks => 'أغاني تجريبية (CC0)';

  @override
  String get myTracks => 'الأغاني ديالي';

  @override
  String get noTracks => 'ما كاين والو. زيد أغاني من التيليفون.';

  @override
  String get nothingPlaying => 'ما كاين حتى حاجة خدامة';

  @override
  String get outputDevice => 'فين خارج الصوت';

  @override
  String get outputUnknown => 'ما معروفش';

  @override
  String get outputSpeaker => 'سبيكر التيليفون';

  @override
  String get outputBluetooth => 'بلوتوث';

  @override
  String get outputWired => 'كاسك بالخيط';

  @override
  String get outputUsb => 'USB';

  @override
  String get openOutputSwitcher => 'بدل الخروج';

  @override
  String get outputSwitcherUnavailable =>
      'ما قدرتش نحل لوحة الخروج فهاد التيليفون';

  @override
  String get outputPanelMaybe =>
      'إلا ما تحلات حتى لوحة، استعمل إعدادات البلوتوث';

  @override
  String get openBluetoothSettings => 'إعدادات البلوتوث';

  @override
  String get outputNote =>
      'صاحبي كيخرج الصوت فالخروج الحالي ديال أندرويد. التبديل بين السبيكرات كيتدار من لوحة النظام.';

  @override
  String get streamingTitle => 'سبوتيفاي و يوتيوب ميوزيك';

  @override
  String get streamingSearchHint => 'شنو بغيتي تسمع؟';

  @override
  String get openSpotify => 'حل ف سبوتيفاي';

  @override
  String get openYouTubeMusic => 'حل ف يوتيوب ميوزيك';

  @override
  String get streamingNote =>
      'كنحلو التطبيق بروابط عادية. التحكم فسبوتيفاي (App Remote) ما مضبوطش، ويوتيوب ميوزيك ما عندوش API عمومية للتحكم.';

  @override
  String get prevTrack => 'اللي قبل';

  @override
  String get nextTrack => 'اللي من بعد';

  @override
  String get stopPlayback => 'وقف';

  @override
  String get removeTrack => 'حيد';

  @override
  String get systemVolume => 'صوت الوسائط';

  @override
  String get notificationsDenied =>
      'الإشعارات مسدودة: الموسيقى خدامة ولكن بلا تحكم فالإشعار';

  @override
  String get settingsTitle => 'الإعدادات';

  @override
  String get secLanguage => 'اللغة';

  @override
  String get uiLanguage => 'لغة التطبيق';

  @override
  String get replyLanguage => 'لغة الجواب';

  @override
  String get langDarija => 'الدارجة';

  @override
  String get langArabic => 'العربية';

  @override
  String get langFrench => 'الفرنسية';

  @override
  String get langEnglish => 'الإنجليزية';

  @override
  String get darijaScript => 'كتابة الدارجة';

  @override
  String get scriptArabic => 'حروف عربية';

  @override
  String get scriptLatin => 'حروف لاتينية (3، 7، 9)';

  @override
  String get secVoice => 'الصوت';

  @override
  String get sttProvider => 'التعرف على الصوت';

  @override
  String get ttsProvider => 'صوت صاحبي';

  @override
  String get modeAuto => 'أوتوماتيك';

  @override
  String get modeCloud => 'سحابي';

  @override
  String get modeDevice => 'التيليفون';

  @override
  String get modeTyped => 'كتابة فقط';

  @override
  String get modeOff => 'مطفي';

  @override
  String get activeNow => 'خدام دابا';

  @override
  String get deviceVoice => 'صوت التيليفون';

  @override
  String get defaultVoice => 'العادي';

  @override
  String get cloudVoice => 'الصوت السحابي';

  @override
  String get speechRate => 'السرعة';

  @override
  String get pitch => 'الطبقة';

  @override
  String get testVoice => 'جرب الصوت';

  @override
  String get testVoiceText => 'السلام! أنا صاحبي، كيداير؟';

  @override
  String get darijaQualityNote =>
      'جودة التعرف على الدارجة ما تقاساتش. كتختالف حسب التيليفون والمحرك.';

  @override
  String get tapFaceToTalk => 'ضغط على الوجه باش تهضر';

  @override
  String get wakeWord => 'كلمة التنبيه «يا صاحبي»';

  @override
  String get wakeWordUnavailable =>
      'ما متوفراش فهاد النسخة (كتحتاج محرك محلي بترخيص)';

  @override
  String get secAi => 'الذكاء الاصطناعي';

  @override
  String get backendUrl => 'عنوان السيرفر';

  @override
  String get configured => 'مضبوط';

  @override
  String get notConfigured => 'ما مضبوطش';

  @override
  String get lastHealthCheck => 'آخر فحص';

  @override
  String get checkNow => 'فحص دابا';

  @override
  String get never => 'عمر';

  @override
  String get serviceLlm => 'الأجوبة';

  @override
  String get serviceSearch => 'البحث';

  @override
  String get serviceWeather => 'الطقس';

  @override
  String get serviceStt => 'التعرف السحابي';

  @override
  String get serviceTts => 'الصوت السحابي';

  @override
  String get secInternet => 'الأنترنيت';

  @override
  String get online => 'متصل';

  @override
  String get offline => 'بلا أنترنيت';

  @override
  String get networkOnly => 'كاين الريزو ولكن ما قدرتش نتكونيكطا';

  @override
  String get secMusic => 'الموسيقى';

  @override
  String get bluetoothStatus => 'البلوتوث';

  @override
  String get btConnectedOutput => 'سبيكر بلوتوث مكونيكطي';

  @override
  String get btNotOutput => 'الصوت ماشي فالبلوتوث';

  @override
  String get secMemory => 'الذاكرة';

  @override
  String get memoryOffLabel => 'مطفية';

  @override
  String get memoryOnLabel => 'شاعلة';

  @override
  String get secPrivacy => 'الخصوصية';

  @override
  String get secPersonality => 'الشخصية';

  @override
  String get humor => 'الضحك';

  @override
  String get formality => 'الأسلوب';

  @override
  String get casual => 'عادي';

  @override
  String get polite => 'مؤدب';

  @override
  String get userName => 'شنو نعيط ليك؟';

  @override
  String get idleBehavior => 'حركات ملي نكون فاضي';

  @override
  String get secRobot => 'الروبو (تجريبي)';

  @override
  String get robotExperimental => 'فعل رابط الروبو التجريبي';

  @override
  String get secAbout => 'على صاحبي';

  @override
  String get licenses => 'التراخيص';

  @override
  String get version => 'النسخة';

  @override
  String get debugUnlocked => 'شاشة الديباغ تحلات';

  @override
  String get debugTitle => 'ديباغ';

  @override
  String get privacyTitle => 'الخصوصية';

  @override
  String get sendToAi => 'صيفط الهضرة للذكاء الاصطناعي';

  @override
  String get cloudVoiceToggle => 'الصوت السحابي (STT/TTS)';

  @override
  String get micIndicator => 'مؤشر الميكرو: ديما كيبان';

  @override
  String get analyticsOff => 'ما كاين حتى تحليلات (analytics)';

  @override
  String get whatLeaves => 'شنو كيخرج من التيليفون';

  @override
  String get privChat =>
      'الهضرة: النص ديال الميساج، آخر الرسائل، والإعدادات كيمشيو للسيرفر ديالك وللمزود ديال الذكاء الاصطناعي. السيرفر ما كيخبيش الهضرة.';

  @override
  String get privSearch =>
      'البحث: الكلمات اللي كيقلب عليها الذكاء الاصطناعي كتمشي لمزود البحث (Brave). الطقس: اسم المدينة كيمشي لـ Open-Meteo.';

  @override
  String get privVoice =>
      'الصوت: فالوضع السحابي، الصوت ديالك والنص كيمشيو للسيرفر وللمزود (Azure/OpenAI) وما كيتخباوش. فوضع التيليفون، المحرك ديال أندرويد هو اللي كيعالج (يقدر يكون سحابي حسب الجهاز).';

  @override
  String get privMemory =>
      'الذاكرة: كتبقى غير فالتيليفون ومشفرة. الحوايج اللي عقلت عليهم كيتصيفطو مع الميساج غير إلا وافقتي.';

  @override
  String get privMusic =>
      'الموسيقى: الملفات ديالك كيبقاو فالتيليفون. ملي كتطلب أغنية ماشي عندك، اسم الأغنية كيمشي للسيرفر باش يقلب فيوتيوب، والفيديو كيخدم هنا بالمشغل الرسمي ديال يوتيوب. سبوتيفاي كيتحل فالتطبيق ديالو.';

  @override
  String get memoryTitle => 'الذاكرة';

  @override
  String get consentTitle => 'واش نعقل عليك؟';

  @override
  String get consentBody =>
      'الذاكرة كتبقى غير فهاد التيليفون، مشفرة. تقدر تشوف، تبدل، تمسح ولا تصدر كلشي فأي وقت. الحوايج اللي عقلت عليهم كيتصيفطو للذكاء الاصطناعي مع الميساجات باش يعرفك.';

  @override
  String get rememberFacts =>
      'عقل على الحوايج اللي نقول ليك (مثلا: «عقل بلي كنبغي أتاي»)';

  @override
  String get rememberHistory => 'خبي تاريخ الهضرة';

  @override
  String get saveConsent => 'حفظ';

  @override
  String get addFact => 'زيد معلومة';

  @override
  String get editItem => 'بدل';

  @override
  String get deleteItem => 'مسح';

  @override
  String get deleteAll => 'مسح كلشي';

  @override
  String get deleteAllConfirm => 'متأكد؟ كلشي غادي يتمسح مع مفتاح التشفير.';

  @override
  String get exportJson => 'صدر JSON';

  @override
  String get exported => 'تصدر';

  @override
  String get exportCancelled => 'تلغى التصدير';

  @override
  String get noMemories => 'ما كاين حتى حاجة';

  @override
  String get factsTab => 'المعلومات';

  @override
  String get historyTab => 'التاريخ';

  @override
  String get cancel => 'إلغاء';

  @override
  String get save => 'حفظ';

  @override
  String get memoryUnreadable =>
      'ما قدرتش نقرا الذاكرة القديمة (مفتاح ولا ملف خايب). بديت من جديد.';

  @override
  String get robotTitle => 'رابط الروبو';

  @override
  String get robotNotice =>
      'ما كاين حتى روبو حقيقي دابا. هاد الشاشة كتجرب البروتوكول مع روبو مزور. البلوتوث والواي فاي غير هياكل للمستقبل.';

  @override
  String get transportLocal => 'هاد التيليفون';

  @override
  String get transportSim => 'روبو مزور';

  @override
  String get transportBle => 'بلوتوث LE';

  @override
  String get transportWifi => 'واي فاي';

  @override
  String get connect => 'كونيكطي';

  @override
  String get disconnect => 'قطع';

  @override
  String get connected => 'مكونيكطي';

  @override
  String get disconnected => 'مقطوع';

  @override
  String get connecting => 'كيتكونيكطا…';

  @override
  String get failed => 'ما خدمش';

  @override
  String get bleNotBundled => 'ما كاينش محرك بلوتوث فهاد النسخة';

  @override
  String get wifiUrl => 'عنوان WebSocket';

  @override
  String get simulateTouch => 'قيس الروبو';

  @override
  String get ping => 'Ping';

  @override
  String get btPermissionsDenied => 'أذونات البلوتوث ما تعطاوش';

  @override
  String get providerHealth => 'حالة الخدمات';

  @override
  String get lastErrors => 'آخر الأخطاء';

  @override
  String get clear => 'مسح';

  @override
  String get noErrors => 'ما كاين حتى خطأ';

  @override
  String get chipHello => 'سلام صاحبي';

  @override
  String get newChat => 'هضرة جديدة';

  @override
  String get emptyChat => 'قول ليا شي حاجة!';

  @override
  String get listeningHint => 'هضر دابا…';

  @override
  String get liveTitle => 'شوف معايا';

  @override
  String get liveConnecting => 'كنتكونيكطا…';

  @override
  String get liveHint => 'وريني شي حاجة وسولني عليها بالصوت';

  @override
  String get liveReconnecting => 'كنعاود نتكونيكطا…';

  @override
  String get liveNotConfigured => 'الكاميرا المباشرة ما خدّاماش دابا.';

  @override
  String get liveError => 'ما قدرتش نتكونيكطا مع الكاميرا المباشرة.';

  @override
  String get liveEnded => 'سالات الجلسة.';

  @override
  String get liveTimeLimit =>
      'وقفت الجلسة بعد 10 دقايق باش نحافظو على الكوطا المجانية. عاود إلا بغيتي.';

  @override
  String get liveRetry => 'عاود';

  @override
  String get liveMute => 'سكت الميكرو';

  @override
  String get liveUnmute => 'حل الميكرو';

  @override
  String get liveSwitchCamera => 'بدل الكاميرا';

  @override
  String get liveEnd => 'سالي';

  @override
  String get liveNoCamera => 'ما لقيتش كاميرا فهاد التيليفون.';

  @override
  String get liveNeedsInternet => 'الكاميرا المباشرة خاصها الأنترنيت.';

  @override
  String get cameraRationaleTitle => 'نشوف معاك؟';

  @override
  String get cameraRationaleBody =>
      'باش نشوف آش كتوريني ونفهمك، خاصني الكاميرا والميكرو. الصور والصوت كيتصيفطو غير وقت الجلسة باش نفهمهم، والتطبيق ما كيخزن والو.';

  @override
  String get cameraDenied =>
      'بلا الكاميرا والميكرو ما نقدرش نشوف. تقدر تعطيهم من الإعدادات.';

  @override
  String get openCamera => 'الكاميرا';

  @override
  String get robotNameTitle => 'سمية الروبو';

  @override
  String get robotNameHint => 'مثلا: زيزو، Bobo… (خليها خاوية = صاحبي)';

  @override
  String get robotNameDialogTitle => 'شنو بغيتي تسميني؟';

  @override
  String robotNameSaved(String name) {
    return 'صافي، دابا سميتي $name!';
  }

  @override
  String get voiceGenderTitle => 'الصوت ديال الروبو';

  @override
  String get voiceMale => 'راجل';

  @override
  String get voiceFemale => 'مرا';

  @override
  String get voiceGenderNote =>
      'صوت السيرفر (Gemini) كيتبدل مباشرة. صوت التيليفون كيتبع الأصوات اللي فالجهاز: إلا ما كانش صوت ديال راجل كنهبطو الطون شوية.';

  @override
  String get wakeByNameTitle => 'جاوب ملي نعيط عليك بسميتك';

  @override
  String wakeByNameSubtitle(String name) {
    return 'غير ملي التطبيق محلول. قول «$name» (ولا «$name، شنو الجو اليوم؟») بلا ما تضغط. كيصرف شوية ديال البطارية، وبعض التيليفونات كيديرو بيب ملي كيعاود يسمع.';
  }

  @override
  String get wakeByNameNoMic => 'خاص الإذن ديال الميكرو باش نسمع سميتي.';

  @override
  String wakeListening(String name) {
    return 'كنتسنا تعيط عليا: $name';
  }

  @override
  String get keepScreenOn => 'خلي الشاشة شاعلة فوجه الروبو';

  @override
  String get photoModeHint =>
      'ما قدرتش نحل الفيديو المباشر دابا. وجّه الكاميرا لشي حاجة وبرّك على 📸 ونشرح ليك.';

  @override
  String get photoSnap => 'صوّر وشرح ليا';

  @override
  String get photoQuestion =>
      'شنو هادا؟ شرح ليا بالدارجة شنو كتشوف فهاد التصويرة.';

  @override
  String get photoThinking => 'كنشوف…';

  @override
  String get photoError => 'ما قدرتش نشرح التصويرة دابا. عاود من بعد.';

  @override
  String ytSearching(String query) {
    return 'كنقلب فيوتيوب على: $query…';
  }

  @override
  String get ytError => 'ما قدرتش نقرا حتى فيديو من هادو هنا. جرب أغنية أخرى.';

  @override
  String get ytNext => 'اللي من بعد';

  @override
  String get ytClose => 'سد';

  @override
  String photosCaption(String source) {
    return 'التصاور: $source. ضغط باش تكبر.';
  }

  @override
  String get photoOpenPage => 'المؤلف والرخصة';

  @override
  String get photoFailed => 'ما بغاتش التصويرة تبان';

  @override
  String photosFor(String query) {
    return 'تصاور: $query';
  }

  @override
  String get proactiveTitle => 'هضر معايا ملي نكون ساكت';

  @override
  String get proactiveSubtitle =>
      'نكت، ألغاز وأسئلة كل شوية ملي يكون التطبيق محلول. إلا دازت 10 دقايق بلا ما تجاوبني كنعس حتى تعيط عليا بسميتي. كل جملة كتاخد طلب واحد للذكاء الاصطناعي.';

  @override
  String sleepingHint(String name) {
    return 'ناعس… عيط “$name” باش نفيق';
  }

  @override
  String get sleepingHintTap => 'ناعس… ضغط باش نفيق';

  @override
  String get conversationOn => 'أنا معاك — گول “صافي سير” باش نحبسو';

  @override
  String get conversationEnd => 'سالي الهضرة';

  @override
  String get liveAutoDescribe => 'شرح لي كنوري ليك';

  @override
  String get liveAutoDescribeHint => 'وجه الكاميرا لشي حاجة وثبت شوية';

  @override
  String get ytPlay => 'شغل';

  @override
  String get ytPause => 'وقف شوية';

  @override
  String get liveTapHint => 'كليكي على شي حاجة ولا وري عليها بصبعك';

  @override
  String get pointLooking => 'كنشوف آش كتوري…';

  @override
  String get pointNotFound =>
      'ما لقيت حتى حاجة تما، جرب كليكي على الحاجة نيشان';

  @override
  String pointQuestion(String label) {
    return 'شنو هادي اللي كنوري عليها ($label)؟ هضر غير على هاد الحاجة بالدارجة.';
  }

  @override
  String get shakeTitle => 'تحريك التيليفون';

  @override
  String get shakeSubtitle =>
      'إلا حركتي التيليفون بزاف كيدوخ، وإلا عاودتي كيتقلق عليك. خدام بلا أنترنيت.';

  @override
  String get eyesOpen => 'حل عينيه (يشوف)';

  @override
  String get eyesClose => 'سد عينيه (ما يشوفش)';

  @override
  String get eyesRationaleTitle => 'نشوفك؟';

  @override
  String get eyesRationaleBody =>
      'بغيت نشوف بحال روبو حقيقي: عينيا كيتبعو الحركة، وإلا وريتيني شي حاجة نتفاعل معاها (نتخلع، نفرح، نتعجب…). كنستعمل الكاميرا اللي قدام غير وقت ما وجهي باين. شي تصويرة صغيرة كتمشي للذكاء الاصطناعي غير ملي كتوريني شي حاجة جديدة، والتطبيق ما كيخزن والو. تقدر تسد عينيا بالزر ديال العين.';

  @override
  String get eyesSettingTitle => 'عينين الروبو';

  @override
  String get eyesSettingSubtitle =>
      'الكاميرا اللي قدام وقت ما الوجه باين: العينين كيتبعو الحركة وكيتفاعل مع اللي كتوريه.';

  @override
  String get eyesDenied =>
      'باش يشوف، خاصو الكاميرا. تقدر تسمح بيها من الإعدادات ديال التيليفون.';

  @override
  String get micOnTip => 'الميكرو خدام — كليكي باش تطفيه';

  @override
  String get micOffTip => 'الميكرو مطفي — كليكي باش تشعلو';

  @override
  String get cameraOnTip => 'الكاميرا خدامة — كليكي باش تطفيها';

  @override
  String get cameraOffTip => 'الكاميرا مطفية — كليكي باش تشعلها';

  @override
  String get micOffTitle => 'الميكرو مطفي';

  @override
  String get micOffBody => 'MIMO ما كيسمعك والو دابا. نشعلو الميكرو؟';

  @override
  String get micTurnOn => 'شعل الميكرو';

  @override
  String get cameraOffTitle => 'الكاميرا مطفية';

  @override
  String get cameraOffBody => 'MIMO ما كيشوف والو دابا. نشعلو الكاميرا؟';

  @override
  String get cameraTurnOn => 'شعل الكاميرا';

  @override
  String get wakeNoticeTitle => 'MIMO كيسمع';

  @override
  String get wakeNoticeText => 'عيّط «ميمو» باش يجاوبك. الصوت ما كيتسجلش.';

  @override
  String get wakeNoticeStop => 'وقف MIMO';

  @override
  String get wakeNoticeOpen => 'حل';

  @override
  String get wakeChannelName => 'MIMO كيسمع لسميتو';

  @override
  String get settingsMicTitle => 'الميكروفون';

  @override
  String get settingsMicSubtitle =>
      'مطفي = ما كيسمع والو: لا «ميمو» لا هضرة. تقدر تكتب ليه.';

  @override
  String get settingsCameraTitle => 'الكاميرا';

  @override
  String get wakeModelTitle => '«ميمو» بلا انترنيت';

  @override
  String get wakeModelMissing =>
      'باش يسمع سميتو حتى والتطبيق صغير، خاص تحميل مرة وحدة (42 MB). من بعد كيخدم بلا انترنيت.';

  @override
  String get wakeModelDownload => 'حمّل (42 MB)';

  @override
  String wakeModelDownloading(int percent) {
    return 'كيتحمل… $percent%';
  }

  @override
  String get wakeModelReady =>
      'واجد: كيسمع «ميمو» بلا انترنيت، حتى والتطبيق صغير.';

  @override
  String get wakeModelFailed => 'ما تحملش. شوف الانترنيت وعاود.';

  @override
  String get wakeModelRetry => 'عاود';

  @override
  String get wakeStartFailed => 'ما قدرش يبدا يسمع. حل التطبيق وعاود.';

  @override
  String get wakeStoppedNotice => 'وقفتي MIMO من الإشعار: الميكرو تطفى.';

  @override
  String get quietHoursTitle => 'ساعات الهدوء';

  @override
  String quietHoursValue(String start, String end) {
    return 'من $start حتى $end: ما كيبداش الهضرة بوحدو';
  }

  @override
  String get silenceTitle => 'السكات اللي كيسالي الهضرة';

  @override
  String silenceValue(int seconds) {
    return '$seconds ثانية (ولا «صافي سير»)';
  }

  @override
  String get gamesTitle => 'لعب مع MIMO';

  @override
  String get gameRiddle => 'حجيتك';

  @override
  String get gameTrivia => 'سؤال';

  @override
  String get gameReaction => 'الزربة';

  @override
  String get gamesHint => 'ولا قول: \"نلعبو\" ولا \"حاجيتك\"';

  @override
  String get reactionWait => 'تسنا حتى يخضارو عينيا…';

  @override
  String get reactionNow => 'دابا! كليكي!';

  @override
  String get reactionEarly => 'زربتي! عاود';

  @override
  String reactionResult(int ms) {
    return '$ms ms';
  }

  @override
  String get gameClose => 'سالي اللعب';

  @override
  String get behaviorTitle => 'كيبدا الهضرة بوحدو';

  @override
  String get behaviorSubtitle =>
      'ملاحظات قصيرة، حجايات وألعاب، بالمهل (ماشي فساعات الهدوء).';

  @override
  String get calmModeTitle => 'الوضع الهادئ';

  @override
  String get calmModeSubtitle =>
      'ما يهضرش بوحدو، عينيه (الكاميرا) مسدودين، وكيتحرك قليل. كيجاوب غير إلا عيطتي عليه.';

  @override
  String get calmModeEyesHint => 'الوضع الهادئ شاعل: العينين مسدودين.';

  @override
  String get calmModeTurnOff => 'طفيه';

  @override
  String get motionTitle => 'يتحرك الروبو';

  @override
  String get motionSubtitle =>
      'خلي الروبو (إلا كان متصل وعندو موتورات) يتحرك. الفرامل والسلامة فالروبو براسو.';

  @override
  String get fastBrainTitle => 'عقل سريع';

  @override
  String get fastBrainSubtitle =>
      'أجوبة أسرع، ولكن الدارجة كتكون أقل طبيعية. مطفي = العقل الذكي (دارجة حسن، كيتعطل شي ثواني).';

  @override
  String get secMorocco => 'المغرب';

  @override
  String get prayerCity => 'المدينة (أوقات الصلاة)';

  @override
  String get prayerRemindersTitle => 'تذكير بالصلاة';

  @override
  String get prayerRemindersSubtitle => 'ميمو كيقول ليك فوقاش حان وقت كل صلاة.';

  @override
  String get ramadanModeTitle => 'وضع رمضان';

  @override
  String get ramadanModeSubtitle =>
      'فرمضان: «باقي عشر دقايق على الفطور»، «صحة فطوركم» والتهاني.';

  @override
  String get dailyMoroccoTitle => 'المثل والكلمة ديال اليوم';

  @override
  String get dailyMoroccoSubtitle =>
      'مرة فالنهار ميمو كيقول ليك كلمة دارجة قديمة، مثل، وكيهنيك فالأعياد.';

  @override
  String get hijriOffsetLabel => 'تصحيح التاريخ الهجري (أيام)';

  @override
  String get favoriteTeam => 'الفريق المفضل';

  @override
  String get teamNone => 'حتى واحد';

  @override
  String get familyTitle => 'وجوه العائلة';

  @override
  String get familyIntro =>
      'ميمو يقدر يسلم على الناس اللي زدتي بسميتهم. كيتحفظو غير أرقام كتوصف كل وجه، مشفرين فهاد التيليفون. حتى تصويرة ماكتتحفظ، وحتى حاجة ماكتمشي للأنترنيت. التعرف كيخدم ملي العينين (الكاميرا) مشعولين.';

  @override
  String get familyEmpty => 'حتى واحد مازال. زيد راسك هو الأول!';

  @override
  String get familyAdd => 'زيد شي واحد';

  @override
  String get familyName => 'السمية';

  @override
  String get familyRelation => 'شكون هو؟';

  @override
  String get familyEnrollHint =>
      'شوف فالكاميرا فبلاصة فيها الضو، قد دراع. دوّر راسك شوية ملي ميمو كياخد التصاور.';

  @override
  String get familyCapture => 'خود التصاور';

  @override
  String get familyFacesOk => 'وجوه تحفظو';

  @override
  String get familyNoCamera => 'شعل الكاميرا فالإعدادات الأول.';

  @override
  String get familyNoFace => 'مالقيتش وجه واضح. قرب، شوف للضو، وعاود.';

  @override
  String get familyAddPhotos => 'زيد تصاور';

  @override
  String get familyDeleteAll => 'مسح كاع الوجوه';

  @override
  String get familyVoiceTip =>
      'نصيحة: قدام ميمو تقدر تقول «عقل عليا، أنا أيوب» ولا «هادا خويا أمين»، وتسول «شكون أنا؟».';

  @override
  String get familyFull => 'العائلة عامرة (12 واحد).';

  @override
  String get recognizeFamilyTitle => 'يتعرف على العائلة';

  @override
  String get recognizeFamilySubtitle =>
      'كيسلم على كل واحد بسميتو. غير فالتيليفون، خاص العينين (الكاميرا) مشعولين.';

  @override
  String get diaryTitle => 'المذكرات (نهار اليوم)';

  @override
  String get diaryIntro =>
      'نوطات صغار على النهار: شحال من مرة هضرتو، اللعب، الأغاني، شكون جا. الهضرة ديالكم عمرها ماكتتحفظ. مشفرة فهاد التيليفون، 30 يوم.';

  @override
  String get diaryEmpty => 'مازال والو فالمذكرات.';

  @override
  String get diaryEnabledTitle => 'يكتب المذكرات';

  @override
  String get diaryPhotosTitle => 'تصاور ديال اللحظات الكبار';

  @override
  String get diaryPhotosSubtitle =>
      'ملي يجي شي واحد من العائلة ميمو كيحتفظ بتصويرة (4 فالنهار بزاف، غير فهاد التيليفون).';

  @override
  String get dreamsTitle => 'الأحلام';

  @override
  String get dreamsSubtitle => 'ميمو كيحلم فالليل وكيعاود ليك الحلم فالصباح.';

  @override
  String get diaryDeleteDay => 'مسح هاد النهار';

  @override
  String get diaryToday => 'اليوم';

  @override
  String get relationNone => '—';

  @override
  String get secTogether => 'مع بعض';

  @override
  String get focusTitle => 'نركزو مع بعض';

  @override
  String get focusSubtitle =>
      'قول \"نركزو\" ولا \"بومودورو\": ميمو كيسكت وانت خدام وكيقول ليك فوقاش ترتاح.';

  @override
  String get focusWorkLabel => 'الخدمة';

  @override
  String get focusBreakLabel => 'الراحة';

  @override
  String get focusChipWork => 'تركيز';

  @override
  String get focusChipBreak => 'راحة';

  @override
  String get friendsTitle => 'صحاب ميمو';

  @override
  String get friendsSubtitle =>
      'جوج ميموات ملي كيشوفو بعضياتهم بالكاميرا كيهضرو بصح بالميكرو. وفنفس الويفي كيلقاو بعضياتهم تاني. غير سمية الروبو اللي كتمشي.';

  @override
  String get friendsNone =>
      'ما كاين حتى ميمو حداك. حل التطبيق فالتليفون لاخر، فنفس الويفي.';

  @override
  String get friendsNoNetwork => 'ما كاينش الويفي: ما نقدروش نلقاو الصحاب.';

  @override
  String get friendsTalk => 'هضر معاه';

  @override
  String get offlineModeTitle => 'بلا أنترنيت';

  @override
  String get offlineModeSubtitle =>
      'ميمو ما كيستعمل والو من الأنترنيت: الساعة، المينوتير، التركيز، الصلاة، اللعب، الوجوه والصحاب مازال خدامين.';

  @override
  String get offlineModeBanner => 'وضع بلا أنترنيت: غير اللي خدام فالتليفون.';

  @override
  String minutesShort(int minutes) {
    return '$minutes د';
  }

  @override
  String friendChip(String name) {
    return '$name هنا';
  }

  @override
  String get meetChip => 'كنهضر مع ميمو آخر';

  @override
  String get friendsNothingReceived =>
      'ما وصل حتى ميساج من تليفون آخر. يمكن الروتور كيبلوكي: جرب الپارطاج ديال واحد من التليفونات، ولا غير حط جوج ميموات قدام بعضياتهم (الكاميرا).';

  @override
  String friendsNetInfo(String info, int sent, int received) {
    return 'الويفي: $info · صيفط $sent · وصل $received';
  }
}
