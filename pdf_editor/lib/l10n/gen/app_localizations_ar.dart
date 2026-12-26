// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'المحرّر العربي للـ PDF';

  @override
  String get navLibrary => 'المكتبة';

  @override
  String get navTools => 'الأدوات';

  @override
  String get navSignatures => 'التوقيعات';

  @override
  String get navFonts => 'الخطوط';

  @override
  String get navSettings => 'الإعدادات';

  @override
  String get openPdf => 'فتح ملف PDF';

  @override
  String get libraryEmptyTitle => 'مكتبتك فارغة';

  @override
  String get libraryEmptyBody =>
      'افتح ملف PDF أو Word أو Excel أو PowerPoint للبدء. ستظهر الملفات التي تفتحها هنا مع غلافها.';

  @override
  String get searchFiles => 'ابحث في الملفات';

  @override
  String get sortRecent => 'الأحدث';

  @override
  String get sortName => 'الاسم';

  @override
  String get actionOpen => 'فتح';

  @override
  String get actionEdit => 'تحرير وتعليقات';

  @override
  String get actionFillForm => 'تعبئة النموذج';

  @override
  String get actionChangeCover => 'تغيير الغلاف';

  @override
  String get actionResetCover => 'استعادة الغلاف الأصلي';

  @override
  String get actionShare => 'مشاركة';

  @override
  String get actionPrint => 'طباعة';

  @override
  String get actionSaveToDevice => 'حفظ نسخة على الجهاز';

  @override
  String get actionRename => 'إعادة تسمية';

  @override
  String get actionRemove => 'إزالة من المكتبة';

  @override
  String get actionDeleteFile => 'حذف الملف';

  @override
  String get actionCancel => 'إلغاء';

  @override
  String get actionSave => 'حفظ';

  @override
  String get actionDone => 'تم';

  @override
  String get actionDelete => 'حذف';

  @override
  String get actionAdd => 'إضافة';

  @override
  String get actionApply => 'تطبيق';

  @override
  String get actionClear => 'مسح';

  @override
  String get actionUndo => 'تراجع';

  @override
  String get actionRedo => 'إعادة';

  @override
  String get actionPickFile => 'اختر ملف PDF';

  @override
  String get actionPickFiles => 'اختر ملفات PDF';

  @override
  String get actionPickImages => 'اختر الصور';

  @override
  String get actionOk => 'حسناً';

  @override
  String get actionClose => 'إغلاق';

  @override
  String get actionTools => 'أدوات PDF';

  @override
  String pages(int count) {
    return '$count صفحة';
  }

  @override
  String pageOf(int current, int total) {
    return 'صفحة $current من $total';
  }

  @override
  String get passwordRequired => 'كلمة المرور مطلوبة';

  @override
  String get passwordPrompt => 'هذا الملف محمي. أدخل كلمة المرور.';

  @override
  String get password => 'كلمة المرور';

  @override
  String get wrongPassword => 'كلمة المرور غير صحيحة';

  @override
  String get errorOpenFile => 'تعذّر فتح الملف';

  @override
  String errorGeneric(String message) {
    return 'حدث خطأ: $message';
  }

  @override
  String savedTo(String name) {
    return 'تم الحفظ: $name';
  }

  @override
  String get saving => 'جارٍ الحفظ…';

  @override
  String get processing => 'جارٍ المعالجة…';

  @override
  String get fileName => 'اسم الملف';

  @override
  String get confirmDeleteTitle => 'تأكيد الحذف؟';

  @override
  String get confirmDeleteBody => 'لا يمكن التراجع عن هذا الإجراء.';

  @override
  String get coverUpdated => 'تم تحديث الغلاف';

  @override
  String get openResult => 'فتح';

  @override
  String get toolMerge => 'دمج ملفات PDF';

  @override
  String get toolMergeDesc => 'جمع عدة ملفات في ملف واحد';

  @override
  String get toolSplit => 'تقسيم / استخراج صفحات';

  @override
  String get toolSplitDesc => 'تقسيم حسب نطاقات أو استخراج صفحات محددة';

  @override
  String get toolOrganize => 'تنظيم الصفحات';

  @override
  String get toolOrganizeDesc => 'تدوير وحذف وإعادة ترتيب الصفحات';

  @override
  String get toolCompress => 'ضغط ملف PDF';

  @override
  String get toolCompressDesc => 'تقليل حجم الملف';

  @override
  String get toolUnlock => 'فك قفل PDF';

  @override
  String get toolUnlockDesc => 'إزالة كلمة المرور (يجب أن تعرفها)';

  @override
  String get toolProtect => 'حماية PDF';

  @override
  String get toolProtectDesc => 'إضافة كلمة مرور للملف';

  @override
  String get toolPageNumbers => 'ترقيم الصفحات';

  @override
  String get toolPageNumbersDesc =>
      'إضافة أرقام مع التحكم بالمكان والحجم والخط';

  @override
  String get toolWatermark => 'علامة مائية';

  @override
  String get toolWatermarkDesc => 'نص أو صورة مع التحكم بالشفافية';

  @override
  String get toolImagesToPdf => 'تحويل الصور إلى PDF';

  @override
  String get toolImagesToPdfDesc => 'إنشاء ملف PDF من الصور';

  @override
  String get toolPdfToImages => 'تصدير PDF إلى صور';

  @override
  String get toolPdfToImagesDesc => 'تصدير الصفحات كصور JPG أو PNG';

  @override
  String get toolCategoryOrganize => 'التنظيم';

  @override
  String get toolCategoryOptimize => 'التحسين والحماية';

  @override
  String get toolCategoryEdit => 'التحرير والختم';

  @override
  String get toolCategoryConvert => 'التحويل';

  @override
  String get toolCategoryComingSoon => 'قريباً';

  @override
  String get toolOcr => 'استخراج النص من الصور (OCR)';

  @override
  String get toolCv => 'السيرة الذاتية وخطاب التقديم';

  @override
  String get toolOffice => 'وورد / إكسل / باوربوينت';

  @override
  String get toolCloud => 'السحابة والنسخ الاحتياطي';

  @override
  String get comingSoon => 'ستتوفر في إصدار قادم';

  @override
  String selectedFiles(int count) {
    return 'تم اختيار $count ملفات';
  }

  @override
  String get mergeNeedTwo => 'اختر ملفين على الأقل';

  @override
  String get outputName => 'اسم الملف الناتج';

  @override
  String get run => 'ابدأ';

  @override
  String get splitMode => 'الطريقة';

  @override
  String get splitModeExtract => 'استخراج الصفحات في ملف واحد';

  @override
  String get splitModeRanges => 'ملف لكل نطاق';

  @override
  String get splitModeEvery => 'تقسيم كل N صفحات';

  @override
  String get pageRanges => 'الصفحات (مثال: 1-3، 5، 8-10)';

  @override
  String get everyN => 'عدد الصفحات لكل ملف';

  @override
  String get invalidRanges => 'نطاق الصفحات غير صالح';

  @override
  String filesCreated(int count) {
    return 'تم إنشاء $count ملفات';
  }

  @override
  String get rotateLeft => 'تدوير لليسار';

  @override
  String get rotateRight => 'تدوير لليمين';

  @override
  String get selectAll => 'تحديد الكل';

  @override
  String get organizeHint => 'اضغط مطولاً واسحب لإعادة الترتيب. اضغط للتحديد.';

  @override
  String get cannotDeleteAll => 'يجب أن يحتوي الملف على صفحة واحدة على الأقل';

  @override
  String get compressLevel => 'مستوى الضغط';

  @override
  String get compressLossless => 'بدون فقدان (يحافظ على النص القابل للتحديد)';

  @override
  String get compressStrong => 'قوي (يحوّل الصفحات إلى صور)';

  @override
  String get imageQuality => 'جودة الصور';

  @override
  String get resolution => 'الدقة';

  @override
  String sizeBeforeAfter(String before, String after) {
    return '$before ← $after';
  }

  @override
  String get unlockDone => 'تمت إزالة كلمة المرور';

  @override
  String get notEncrypted => 'هذا الملف غير محمي بكلمة مرور';

  @override
  String get newPassword => 'كلمة المرور الجديدة';

  @override
  String get confirmPassword => 'تأكيد كلمة المرور';

  @override
  String get passwordsDontMatch => 'كلمتا المرور غير متطابقتين';

  @override
  String get position => 'المكان';

  @override
  String get posTopLeft => 'أعلى اليسار';

  @override
  String get posTopCenter => 'أعلى الوسط';

  @override
  String get posTopRight => 'أعلى اليمين';

  @override
  String get posBottomLeft => 'أسفل اليسار';

  @override
  String get posBottomCenter => 'أسفل الوسط';

  @override
  String get posBottomRight => 'أسفل اليمين';

  @override
  String get posCenter => 'الوسط';

  @override
  String get posTiled => 'متكرر';

  @override
  String get fontSize => 'حجم الخط';

  @override
  String get font => 'الخط';

  @override
  String get color => 'اللون';

  @override
  String get opacity => 'الشفافية';

  @override
  String get rotation => 'الدوران';

  @override
  String get margin => 'الهامش';

  @override
  String get startNumber => 'يبدأ من';

  @override
  String get numberFormat => 'شكل الترقيم';

  @override
  String get arabicDigits => 'أرقام هندية (١٢٣)';

  @override
  String get skipFirstPage =>
      'إخفاء الرأس والتذييل والرقم في الصفحة الأولى (غلاف)';

  @override
  String get watermarkText => 'نص العلامة المائية';

  @override
  String get watermarkType => 'النوع';

  @override
  String get typeText => 'نص';

  @override
  String get typeImage => 'صورة';

  @override
  String get chooseImage => 'اختر صورة';

  @override
  String get scale => 'الحجم';

  @override
  String get pageSize => 'حجم الصفحة';

  @override
  String get pageSizeFit => 'بحجم الصورة';

  @override
  String get imageFormat => 'صيغة الصورة';

  @override
  String imagesExported(int count) {
    return 'تم تصدير $count صورة';
  }

  @override
  String get shareAll => 'مشاركة الكل';

  @override
  String get allPages => 'كل الصفحات';

  @override
  String get toolText => 'نص';

  @override
  String get toolSelect => 'تحديد';

  @override
  String get toolPan => 'تحريك وتكبير';

  @override
  String get toolHighlight => 'تظليل';

  @override
  String get toolUnderline => 'تسطير';

  @override
  String get toolStrike => 'يتوسطه خط';

  @override
  String get toolNote => 'ملاحظة';

  @override
  String get toolInk => 'رسم حر';

  @override
  String get toolImage => 'صورة';

  @override
  String get toolSignature => 'توقيع';

  @override
  String get toolEraser => 'ممحاة';

  @override
  String get editText => 'تحرير النص';

  @override
  String get typeHere => 'اكتب هنا…';

  @override
  String get noteHint => 'اكتب ملاحظة…';

  @override
  String get textDirection => 'الاتجاه';

  @override
  String get dirAuto => 'تلقائي';

  @override
  String get dirRtl => 'من اليمين لليسار';

  @override
  String get dirLtr => 'من اليسار لليمين';

  @override
  String get alignStart => 'محاذاة للبداية';

  @override
  String get alignCenter => 'توسيط';

  @override
  String get alignEnd => 'محاذاة للنهاية';

  @override
  String get bold => 'عريض';

  @override
  String get strokeWidth => 'السُمك';

  @override
  String get unsavedChanges => 'تجاهل التغييرات غير المحفوظة؟';

  @override
  String get discard => 'تجاهل';

  @override
  String get saveAsNew => 'حفظ كملف جديد';

  @override
  String get overwrite => 'استبدال الملف الأصلي';

  @override
  String get editorSaved => 'تم حفظ التعديلات داخل ملف PDF';

  @override
  String get noSignatures => 'لا توجد توقيعات محفوظة بعد';

  @override
  String get newSignature => 'توقيع جديد';

  @override
  String get drawSignature => 'رسم';

  @override
  String get typeSignature => 'كتابة';

  @override
  String get signatureName => 'اسمك';

  @override
  String get signHere => 'وقّع هنا';

  @override
  String get signatureSaved => 'تم حفظ التوقيع';

  @override
  String get chooseSignature => 'اختر توقيعاً';

  @override
  String get formNoFields => 'لا يحتوي هذا الملف على حقول نماذج قابلة للتعبئة';

  @override
  String get formFlatten => 'تثبيت القيم (تحويلها لنص دائم)';

  @override
  String get formSaved => 'تم حفظ النموذج';

  @override
  String formFieldsCount(int count) {
    return '$count حقلاً';
  }

  @override
  String get fontsBuiltIn => 'الخطوط المدمجة';

  @override
  String get fontsUser => 'خطوطي';

  @override
  String get fontsImport => 'استيراد ملف خط (.ttf / .otf)';

  @override
  String get fontsDownloadUrl => 'تنزيل من رابط مباشر';

  @override
  String get fontsBrowse => 'تصفّح مواقع خطوط موثوقة';

  @override
  String get fontsUrlHint => 'https://…/font.ttf';

  @override
  String fontsImported(String name) {
    return 'تمت إضافة الخط: $name';
  }

  @override
  String get fontsInvalid => 'هذا ليس ملف خط TTF/OTF صالحاً';

  @override
  String get fontsPreview => 'بسم الله الرحمن الرحيم — Hello 123';

  @override
  String get fontsLicenseNote =>
      'تأكد من امتلاكك حق استخدام وتضمين أي خط تستورده.';

  @override
  String get fontsOtfNote =>
      'خطوط OTF تعمل عبر المحرك الأصلي؛ يُنصح بـ TTF لأفضل توافق.';

  @override
  String get settingsLanguage => 'اللغة';

  @override
  String get settingsLanguageSystem => 'لغة النظام';

  @override
  String get settingsTheme => 'المظهر';

  @override
  String get themeSystem => 'حسب النظام';

  @override
  String get themeLight => 'فاتح';

  @override
  String get themeDark => 'داكن';

  @override
  String get settingsDefaultFont => 'الخط الافتراضي للنصوص';

  @override
  String get settingsArabicEngine => 'محرك النص العربي';

  @override
  String get engineNative => 'أصلي (HarfBuzz) – أفضل جودة';

  @override
  String get engineCompat => 'توافقي (مشكّل مدمج)';

  @override
  String get settingsAbout => 'حول التطبيق';

  @override
  String get aboutDeveloper => 'المطوّر';

  @override
  String get developerName => 'مرشد الصالحي';

  @override
  String aboutVersion(String version) {
    return 'الإصدار $version';
  }

  @override
  String get aboutDescription =>
      'أداة PDF احترافية تعمل دون إنترنت ومصمّمة للعربية: حروف متصلة سليمة، واتجاه صحيح من اليمين لليسار، وخطوط مضمّنة في كل ملف تصدّره.';

  @override
  String get aboutPrivacy =>
      'الخصوصية: لا يُرفع أي ملف إلى أي خادم. لا حسابات ولا إعلانات ولا تتبّع.';

  @override
  String get aboutLicenses => 'تراخيص المكونات مفتوحة المصدر';

  @override
  String get printing => 'جارٍ التحضير للطباعة…';

  @override
  String get eyedropper => 'القطّارة';

  @override
  String get eyedropperHint => 'اسحب لاختيار لون';

  @override
  String get eyedropperFromPage => 'التقاط لون من الصفحة';

  @override
  String get eyedropperFromImage => 'التقاط لون من صورة';

  @override
  String get useColor => 'استخدام اللون';

  @override
  String get colorSpectrum => 'الطيف';

  @override
  String get colorSwatches => 'العيّنات';

  @override
  String get recentColors => 'الألوان الأخيرة';

  @override
  String get savedColors => 'الألوان المحفوظة';

  @override
  String get saveColor => 'حفظ';

  @override
  String get savedColorsEmpty =>
      'احفظ الألوان التي تستخدمها كثيراً. اضغط مطولاً على لون محفوظ لحذفه.';

  @override
  String get customColor => 'لون مخصص';

  @override
  String get toolCategoryCreate => 'إنشاء';

  @override
  String get toolCreateDocument => 'إنشاء مستند';

  @override
  String get toolCreateDocumentDesc =>
      'اكتب مستنداً بمقاس A4 بالعربية أو الإنجليزية وصدّره PDF';

  @override
  String get newDocument => 'مستند جديد';

  @override
  String get untitledDocument => 'مستند بلا عنوان';

  @override
  String get documentsEmpty =>
      'لا توجد مستندات بعد. أنشئ مستنداً لكتابة خطاب أو تقرير أو سيرة ذاتية وتصديره PDF.';

  @override
  String get deleteDocumentConfirm => 'حذف هذا المستند؟';

  @override
  String get duplicate => 'تكرار';

  @override
  String get exportPdf => 'تصدير PDF';

  @override
  String get preview => 'معاينة';

  @override
  String get saveToLibrary => 'حفظ في المكتبة';

  @override
  String get rendering => 'جارٍ إنشاء PDF…';

  @override
  String get pageSetup => 'إعداد الصفحة';

  @override
  String get pageSizeA4 => 'A4 · ‏210 × 297 مم';

  @override
  String get marginTopBottom => 'الهامش العلوي/السفلي';

  @override
  String get marginSides => 'الهوامش الجانبية';

  @override
  String get lineSpacing => 'تباعد الأسطر';

  @override
  String get defaultDirection => 'اتجاه النص الافتراضي';

  @override
  String get docTitleHint => 'العنوان';

  @override
  String get docBodyHint => 'ابدأ الكتابة…';

  @override
  String get paragraph => 'فقرة';

  @override
  String get heading1 => 'عنوان 1';

  @override
  String get heading2 => 'عنوان 2';

  @override
  String get heading3 => 'عنوان 3';

  @override
  String get quote => 'اقتباس';

  @override
  String get bulletList => 'قائمة نقطية';

  @override
  String get numberedList => 'قائمة مرقّمة';

  @override
  String get blockStyle => 'نمط الفقرة';

  @override
  String get italic => 'مائل';

  @override
  String get textColor => 'لون النص';

  @override
  String get highlightColor => 'لون التظليل';

  @override
  String get chooseColor => 'اختيار لون…';

  @override
  String get removeHighlight => 'إزالة التظليل';

  @override
  String get clearFormatting => 'مسح التنسيق';

  @override
  String get alignJustify => 'ضبط';

  @override
  String get insert => 'إدراج';

  @override
  String get divider => 'خط فاصل';

  @override
  String get pageBreak => 'فاصل صفحة';

  @override
  String get moveUp => 'نقل لأعلى';

  @override
  String get moveDown => 'نقل لأسفل';

  @override
  String get deleteBlock => 'حذف الكتلة';

  @override
  String get smaller => 'أصغر';

  @override
  String get larger => 'أكبر';

  @override
  String get printLayout => 'تخطيط الطباعة (A4)';

  @override
  String get layers => 'الطبقات';

  @override
  String get addLayer => 'إضافة طبقة';

  @override
  String get layerDefaultName => 'طبقة';

  @override
  String get renameLayer => 'إعادة تسمية الطبقة';

  @override
  String get mergeDown => 'دمج مع الطبقة السفلى';

  @override
  String get deleteLayer => 'حذف الطبقة';

  @override
  String get deleteLayerConfirm => 'هل تريد حذف هذه الطبقة وكل ما عليها؟';

  @override
  String get showLayer => 'إظهار';

  @override
  String get hideLayer => 'إخفاء';

  @override
  String get lockLayer => 'قفل';

  @override
  String get unlockLayer => 'إلغاء القفل';

  @override
  String get layerLocked => 'الطبقة النشطة مقفلة أو مخفية';

  @override
  String get moveToLayer => 'نقل إلى طبقة';

  @override
  String get activeLayer => 'الطبقة النشطة';

  @override
  String get layersHint =>
      'تبقى التعديلات منفصلة عن ملف PDF حتى تحفظ. اسحب لإعادة ترتيب الطبقات.';

  @override
  String get editsRestored => 'تمت استعادة تعديلاتك السابقة';

  @override
  String get discardEdits => 'تجاهل كل التعديلات';

  @override
  String get discardEditsConfirm =>
      'هل تريد حذف كل الطبقات والتعديلات لهذا الملف؟ لن يتغير ملف PDF نفسه.';

  @override
  String get keepEditable => 'تبقى التعديلات محفوظة وقابلة للتحرير';

  @override
  String get toolMarker => 'قلم ماركر';

  @override
  String get toolShape => 'أشكال';

  @override
  String get shapeRect => 'مستطيل';

  @override
  String get shapeEllipse => 'شكل بيضاوي';

  @override
  String get shapeLine => 'خط';

  @override
  String get shapeArrow => 'سهم';

  @override
  String get fill => 'التعبئة';

  @override
  String get noFill => 'بلا تعبئة';

  @override
  String get lineColor => 'لون الخط';

  @override
  String get dashed => 'متقطع';

  @override
  String get eraserObject => 'العنصر كاملاً';

  @override
  String get eraserPartial => 'جزئي';

  @override
  String get eraserSize => 'الحجم';

  @override
  String get bringToFront => 'إحضار إلى الأمام';

  @override
  String get sendToBack => 'إرسال إلى الخلف';

  @override
  String get editImage => 'تعديل الصورة';

  @override
  String get crop => 'قص';

  @override
  String get perspective => 'المنظور';

  @override
  String get filter => 'الفلتر';

  @override
  String get filterOriginal => 'الأصلية';

  @override
  String get filterGray => 'تدرج رمادي';

  @override
  String get filterDocument => 'مستند';

  @override
  String get aspectFree => 'حر';

  @override
  String get reset => 'إعادة ضبط';

  @override
  String get perspectiveHint => 'اسحب الزوايا الأربع إلى حواف المستند';

  @override
  String get cropHint => 'اسحب الزوايا أو الحواف للقص';

  @override
  String get insertBlankPage => 'إدراج صفحة فارغة';

  @override
  String get addPagesFromFile => 'إضافة صفحات من ملف';

  @override
  String get cropPage => 'قص الصفحة';

  @override
  String get removeCrop => 'إزالة القص';

  @override
  String get applyToSelected => 'تطبيق على كل الصفحات المحددة';

  @override
  String get organizeHint2 =>
      'اضغط للتحديد. اضغط مطولاً واسحب للنقل؛ الصفحات المحددة تنتقل معاً.';

  @override
  String selectedCount(int count) {
    return '$count محددة';
  }

  @override
  String get blankPage => 'صفحة فارغة';

  @override
  String get clearSelection => 'إلغاء التحديد';

  @override
  String get moreActions => 'المزيد';

  @override
  String itemsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصر',
      few: '$count عناصر',
      two: 'عنصران',
      one: 'عنصر واحد',
      zero: 'فارغة',
    );
    return '$_temp0';
  }

  @override
  String get pageOrientation => 'اتجاه الورقة';

  @override
  String get portrait => 'طولي';

  @override
  String get landscape => 'عرضي';

  @override
  String get margins => 'الهوامش';

  @override
  String get marginNarrow => 'ضيقة';

  @override
  String get marginNormal => 'عادية';

  @override
  String get marginWide => 'واسعة';

  @override
  String get marginCustom => 'مخصّصة';

  @override
  String a4Details(String mm, String pt) {
    return 'A4 · ‏$mm مم · $pt نقطة';
  }

  @override
  String exportImages300(String dpi) {
    return 'تصدير كصور PNG بدقة $dpi';
  }

  @override
  String imagesExportedSize(int count, String size) {
    return '$count صورة · ‏$size بكسل لكل صورة';
  }

  @override
  String get switchToRtl => 'تحويل الفقرة إلى العربية (من اليمين لليسار)';

  @override
  String get switchToLtr => 'تحويل الفقرة إلى الإنجليزية (من اليسار لليمين)';

  @override
  String get addFonts => 'إضافة خطوط…';

  @override
  String get insertSignature => 'توقيع يدوي';

  @override
  String printPreviewInfo(String pages, String size) {
    return '$pages · $size';
  }

  @override
  String get appearance => 'المظهر';

  @override
  String get blendMode => 'نمط الدمج';

  @override
  String get blendNormal => 'عادي';

  @override
  String get blendMultiply => 'ضرب';

  @override
  String get blendScreen => 'شاشة';

  @override
  String get blendOverlay => 'تراكب';

  @override
  String get blendDarken => 'تعتيم';

  @override
  String get blendLighten => 'تفتيح';

  @override
  String get blendColorDodge => 'مراوغة الألوان';

  @override
  String get blendColorBurn => 'حرق الألوان';

  @override
  String get blendHardLight => 'ضوء ساطع';

  @override
  String get blendSoftLight => 'ضوء خافت';

  @override
  String get blendDifference => 'فرق';

  @override
  String get blendExclusion => 'استبعاد';

  @override
  String get stepForward => 'تقديم خطوة';

  @override
  String get stepBackward => 'إرجاع خطوة';

  @override
  String get textStyle => 'تنسيق النص';

  @override
  String get letterSpacing => 'تباعد الحروف';

  @override
  String get letterSpacingHint =>
      'التباعد الكبير بين الحروف قد يفصل الحروف العربية المتصلة.';

  @override
  String get shadow => 'الظل';

  @override
  String get shadowOffset => 'إزاحة الظل';

  @override
  String get brushPressure => 'فرشاة حسب الضغط';

  @override
  String get brushPressureHint =>
      'تتغير السماكة حسب ضغط القلم، أو سرعة الرسم بالإصبع.';

  @override
  String get stylusOnly => 'القلم فقط (الإصبع للتحريك)';

  @override
  String get straightenLines => 'تقويم الخطوط';

  @override
  String get toolMarkup => 'تعليم النص';

  @override
  String get toolStamp => 'ختم';

  @override
  String get addStamp => 'إضافة ختم';

  @override
  String get stampPresets => 'أختام جاهزة';

  @override
  String get stampCustom => 'نص مخصص';

  @override
  String get stampDate => 'إضافة تاريخ اليوم';

  @override
  String get layerItems => 'عناصر هذه الطبقة في هذه الصفحة';

  @override
  String get noLayerItems => 'لا توجد عناصر في هذه الصفحة.';

  @override
  String get itemsMoreTools => 'أدوات أخرى';

  @override
  String get adjust => 'ضبط';

  @override
  String get brightness => 'الإضاءة';

  @override
  String get contrast => 'التباين';

  @override
  String get saturation => 'تشبع الألوان';

  @override
  String get aspectCustom => 'مخصص';

  @override
  String get aspectCustomTitle => 'نسبة مخصصة';

  @override
  String get ratioWidth => 'العرض';

  @override
  String get ratioHeight => 'الارتفاع';

  @override
  String get blankCanvas => 'صفحة بيضاء';

  @override
  String get blankCanvasHint =>
      'ابدأ التصميم من الصفر على صفحة فارغة بأي مقاس.';

  @override
  String get canvasSize => 'المقاس';

  @override
  String get canvasSquare => 'مربع';

  @override
  String get canvasStory => 'قصة 9:16';

  @override
  String get canvasSlide => 'شريحة 16:9';

  @override
  String get canvasCustom => 'مقاس مخصص';

  @override
  String get canvasUnit => 'الوحدة';

  @override
  String get unitMm => 'مم';

  @override
  String get unitPx => 'بكسل';

  @override
  String get unitPt => 'نقطة';

  @override
  String get backgroundColor => 'الخلفية';

  @override
  String get pagesCount => 'عدد الصفحات';

  @override
  String get createCanvas => 'إنشاء والبدء بالتصميم';

  @override
  String get canvasFileName => 'لوحة';

  @override
  String get addBlankPageEnd => 'إضافة صفحة بيضاء في النهاية';

  @override
  String get pageAdded => 'تمت إضافة الصفحة';

  @override
  String get perspectivePage => 'تقويم الصفحة (المنظور)';

  @override
  String get exportOptions => 'تصدير…';

  @override
  String get exportTitle => 'خيارات التصدير';

  @override
  String get exportPdfPrint => 'PDF للطباعة';

  @override
  String get exportPdfPrintDesc =>
      'جودة كاملة مع الحفاظ على النصوص والرسوم المتجهة.';

  @override
  String get exportPdfWeb => 'PDF للويب';

  @override
  String get exportPdfWebDesc => 'أصغر حجم: تتحول الصفحات إلى صور مضغوطة.';

  @override
  String get exportPng => 'صور PNG';

  @override
  String get exportPngDesc => 'بلا فقد، نص حاد.';

  @override
  String get exportJpg => 'صور JPG';

  @override
  String get exportJpgDesc => 'ملفات أصغر للمشاركة.';

  @override
  String get webQuality => 'الجودة';

  @override
  String get exportPages => 'الصفحات';

  @override
  String get pagesAll => 'الكل';

  @override
  String get pagesCurrent => 'الصفحة الحالية';

  @override
  String get pagesRange => 'نطاق';

  @override
  String get pagesRangeHint => 'مثال: 1-3, 5';

  @override
  String get invalidPageRange => 'نطاق صفحات غير صالح';

  @override
  String get exportAction => 'تصدير';

  @override
  String exportedFile(String size) {
    return 'تم التصدير: $size';
  }

  @override
  String get actionCopy => 'نسخ';

  @override
  String get copied => 'تم النسخ';

  @override
  String get colorBlack => 'أسود';

  @override
  String get colorWhite => 'أبيض';

  @override
  String get toolOcrDesc => 'تعرّف أوفلاين على النص العربي والإنجليزي';

  @override
  String get ocrChoosePage => 'رقم الصفحة';

  @override
  String get ocrRunning => 'جارٍ التعرّف على النص على الجهاز…';

  @override
  String get ocrNoText => 'لم يُعثر على نص. جرّب قصّ الصورة أو تقويمها.';

  @override
  String get ocrDocTitle => 'نص ممسوح';

  @override
  String get ocrLayerName => 'النص الممسوح';

  @override
  String get ocrOfflineNote =>
      'يعمل على جهازك — بعد تحميل بيانات اللغة مرة واحدة لا يحتاج إنترنت. بلا سحابة ولا كتابة بالذكاء الاصطناعي.';

  @override
  String get ocrSource => 'الصورة الممسوحة';

  @override
  String get ocrFromGallery => 'المعرض';

  @override
  String get ocrFromCamera => 'الكاميرا';

  @override
  String get ocrFromPdf => 'صفحة PDF';

  @override
  String get ocrCropImage => 'قص';

  @override
  String get ocrStraighten => 'تقويم (4 زوايا)';

  @override
  String get ocrLanguage => 'لغة النص';

  @override
  String get ocrLangArabic => 'العربية';

  @override
  String get ocrLangEnglish => 'الإنجليزية';

  @override
  String get ocrLangBoth => 'كلتاهما';

  @override
  String get ocrSingleBlock => 'كتلة نص واحدة';

  @override
  String get ocrSingleBlockDesc => 'لفقرة مقصوصة أو عمود واحد';

  @override
  String get ocrExtract => 'استخراج النص';

  @override
  String get ocrResult => 'النص الخام (قابل للتعديل)';

  @override
  String ocrConfidence(String value) {
    return 'الدقة $value';
  }

  @override
  String get ocrReviewHint =>
      'التعرّف الآلي ليس مثالياً: راجع النص وصحّحه بيدك.';

  @override
  String get ocrToDocument => 'إلى مستند A4';

  @override
  String get ocrToPdfPage => 'إلى صفحة PDF';

  @override
  String get toolRedact => 'تنقيح';

  @override
  String get redactHint => 'اسحب فوق النص أو الصور لإخفائها نهائياً';

  @override
  String get redactConfirmTitle => 'تطبيق التنقيح؟';

  @override
  String redactConfirmBody(String pages) {
    return 'ستُدمج الصفحات $pages كصور حتى يُحذف المحتوى المخفي نهائياً ولا يمكن تحديده أو نسخه. لن يكون نص تلك الصفحات قابلاً للتحديد بعد ذلك.';
  }

  @override
  String get redactApply => 'تطبيق';

  @override
  String get toolTemplates => 'قوالب التصميم';

  @override
  String get toolTemplatesDesc => 'فاتورة، تقرير، عقد، خطاب، بطاقة، بوستر';

  @override
  String get tplIntro =>
      'اختر قالباً: يُفتح في استوديو الطبقات حيث يمكن نقل كل نص وشعار ولون وشكل وتعديله وتصديره PDF. النص النموذجي للإرشاد فقط — استبدله بنصك.';

  @override
  String get tplInvoice => 'فاتورة';

  @override
  String get tplInvoiceDesc => 'جدول بنود ومجاميع وبيانات الدفع';

  @override
  String get tplQuote => 'عرض سعر';

  @override
  String get tplQuoteDesc => 'عرض مسعّر بمدة صلاحية وشروط';

  @override
  String get tplReport => 'تقرير';

  @override
  String get tplReportDesc => 'صفحة غلاف وأقسام منظّمة';

  @override
  String get tplContract => 'عقد';

  @override
  String get tplContractDesc => 'الأطراف والبنود وخانات التوقيع';

  @override
  String get tplLetter => 'خطاب رسمي';

  @override
  String get tplLetterDesc => 'ترويسة وموضوع ونص وتوقيع';

  @override
  String get tplBusinessCard => 'بطاقة عمل';

  @override
  String get tplBusinessCardDesc => '85 × 55 مم، وجه وظهر';

  @override
  String get tplPoster => 'منشور / بوستر';

  @override
  String get tplPosterDesc => 'بوستر A3 لفعالية أو إعلان';

  @override
  String get tplLayerBackground => 'الخلفية والأشكال';

  @override
  String get tplLayerContent => 'النصوص والشعار';

  @override
  String get tplHeadingFont => 'خط العناوين';

  @override
  String get tplBodyFont => 'خط النص';

  @override
  String get tplOpenInStudio => 'فتح في الاستوديو';

  @override
  String get tplContentLanguage => 'لغة المحتوى';

  @override
  String get tplArabicRtl => 'عربي (RTL)';

  @override
  String get tplEnglishLtr => 'إنجليزي (LTR)';

  @override
  String get tplAccent => 'اللون الرئيسي';

  @override
  String get rename => 'إعادة تسمية';

  @override
  String get toolCvDesc => 'صانع سيرة ذاتية متوافقة مع ATS تكتبها بيدك';

  @override
  String get cvDefaultName => 'سيرة ذاتية';

  @override
  String get cvNew => 'سيرة جديدة';

  @override
  String get cvEmpty =>
      'لا توجد سير ذاتية بعد. أنشئ واحدة: اختر التصميم والمجال ثم اكتب بياناتك بنفسك. كل شيء يبقى على جهازك.';

  @override
  String get cvDeleteConfirm => 'حذف هذه السيرة الذاتية؟';

  @override
  String get cvTemplate => 'التصميم';

  @override
  String get cvSector => 'المجال';

  @override
  String get cvStartWithSample => 'البدء بمحتوى إرشادي';

  @override
  String get cvSampleNote =>
      'نص نموذجي بسيط يوضّح ما يُكتب في كل قسم — استبدله أو امسحه. لا توجد كتابة بالذكاء الاصطناعي.';

  @override
  String get cvCreate => 'إنشاء';

  @override
  String get cvTplChronological => 'زمني عكسي';

  @override
  String get cvTplChronologicalDesc => 'أحدث وظيفة أولاً — الأكثر شيوعاً';

  @override
  String get cvTplFunctional => 'وظيفي (مهاري)';

  @override
  String get cvTplFunctionalDesc =>
      'المهارات والإنجازات أولاً والوظائف باختصار';

  @override
  String get cvTplHybrid => 'مشترك (هجين)';

  @override
  String get cvTplHybridDesc => 'ملخص المهارات ثم الخبرات بالتفصيل';

  @override
  String get cvTplAcademic => 'أكاديمي / Biodata';

  @override
  String get cvTplAcademicDesc =>
      'البيانات الشخصية والتعليم أولاً بترويسة في المنتصف';

  @override
  String get cvSectorTech => 'تقنية';

  @override
  String get cvSectorEngineering => 'هندسة';

  @override
  String get cvSectorManagement => 'إدارة';

  @override
  String get cvSectorFinance => 'مالية';

  @override
  String get cvSectorHealth => 'صحة';

  @override
  String get cvSectorEducation => 'تعليم';

  @override
  String get cvSectorSales => 'مبيعات';

  @override
  String get cvSectorFreelance => 'عمل حر';

  @override
  String get cvSecObjective => 'الملخص / الهدف الوظيفي';

  @override
  String get cvSecPersonal => 'البيانات الشخصية';

  @override
  String get cvSecExperience => 'الخبرات';

  @override
  String get cvSecEducation => 'التعليم';

  @override
  String get cvSecProjects => 'المشاريع';

  @override
  String get cvSecSkills => 'المهارات';

  @override
  String get cvSecCertificates => 'الشهادات';

  @override
  String get cvSecLanguages => 'اللغات';

  @override
  String get cvSecAchievements => 'الإنجازات';

  @override
  String get cvSecHobbies => 'الهوايات والاهتمامات';

  @override
  String get cvTabContent => 'المحتوى';

  @override
  String get cvTabDesign => 'التصميم';

  @override
  String get cvTabLetter => 'خطاب التقديم';

  @override
  String get cvTabPreview => 'معاينة';

  @override
  String get cvTabCv => 'السيرة';

  @override
  String get cvExportCv => 'تصدير / طباعة السيرة';

  @override
  String get cvExportLetter => 'تصدير / طباعة خطاب التقديم';

  @override
  String get cvExportHint => 'PDF بمقاس A4 أو JPEG/PNG أو طباعة أو مشاركة';

  @override
  String get cvExportPrint => 'تصدير وطباعة ومشاركة';

  @override
  String get cvClearContent => 'مسح كل المحتوى';

  @override
  String get cvClearContentConfirm =>
      'ستُفرَّغ كل حقول السيرة وخطاب التقديم (يبقى التصميم والصورة والتوقيع).';

  @override
  String get cvClear => 'مسح';

  @override
  String get cvLoadSample => 'تحميل المحتوى الإرشادي لهذا المجال';

  @override
  String get cvLoadSampleConfirm => 'سيُستبدل نصك بالمحتوى النموذجي الإرشادي.';

  @override
  String get cvManualNote => 'أنت تكتب كل شيء. النص النموذجي للإرشاد فقط.';

  @override
  String get cvPersonalInfo => 'الاسم وبيانات التواصل';

  @override
  String get cvPhoto => 'صورة شخصية';

  @override
  String get cvRemovePhoto => 'إزالة الصورة';

  @override
  String get cvSignature => 'التوقيع';

  @override
  String get cvChangeSignature => 'تغيير التوقيع';

  @override
  String get cvFullName => 'الاسم الكامل';

  @override
  String get cvJobTitle => 'المسمى الوظيفي';

  @override
  String get cvEmail => 'البريد الإلكتروني';

  @override
  String get cvPhone => 'الهاتف';

  @override
  String get cvLocation => 'المدينة، الدولة';

  @override
  String get cvLinks => 'روابط (لينكدإن، موقع…)';

  @override
  String get cvOnePerLine => 'عنصر واحد في كل سطر';

  @override
  String get cvLabelValueHint => 'العنوان: القيمة — سطر لكل بند';

  @override
  String get cvSkillsHint => 'مهارة في كل سطر أو مجموعة: أ، ب، ج';

  @override
  String get cvLanguagesHint => 'اللغة — المستوى، سطر لكل لغة';

  @override
  String get cvHideSection => 'إخفاء القسم';

  @override
  String get cvShowSection => 'إظهار القسم';

  @override
  String get cvPeriod => 'الفترة';

  @override
  String get cvPlace => 'المكان';

  @override
  String get cvDetails => 'التفاصيل / المهام';

  @override
  String get cvAddEntry => 'إضافة';

  @override
  String get cvRole => 'المسمى الوظيفي';

  @override
  String get cvCompany => 'الشركة / جهة العمل';

  @override
  String get cvDegree => 'الدرجة / التخصص';

  @override
  String get cvInstitution => 'الجامعة / المدرسة';

  @override
  String get cvProjectName => 'اسم المشروع';

  @override
  String get cvProjectRole => 'الدور / الأدوات';

  @override
  String get cvCertificate => 'الشهادة / الدورة';

  @override
  String get cvIssuer => 'الجهة المانحة';

  @override
  String get cvMargins => 'الهوامش';

  @override
  String get cvOnePage => 'صفحة واحدة';

  @override
  String get cvOnePageDesc => 'يقلّص الأحجام والمسافات تلقائياً';

  @override
  String get cvShowPhoto => 'إظهار الصورة';

  @override
  String get cvShowSignature => 'إضافة التوقيع';

  @override
  String get cvLetterSameStyle =>
      'يستخدم نفس خطوط وألوان وترويسة السيرة الذاتية';

  @override
  String get cvLetterDate => 'التاريخ';

  @override
  String get cvLetterRecipient => 'المرسل إليه';

  @override
  String get cvLetterSubject => 'الموضوع';

  @override
  String get cvLetterGreeting => 'التحية';

  @override
  String get cvLetterBody => 'نص الخطاب';

  @override
  String get cvLetterBodyHint => 'اترك سطراً فارغاً بين الفقرات';

  @override
  String get cvLetterClosing => 'الختام';

  @override
  String get cvAtsNote => 'متوافق مع ATS: عمود واحد ونص حقيقي قابل للتحديد';

  @override
  String get replaceImage => 'استبدال الصورة';

  @override
  String get imageInsert => 'إدراج';

  @override
  String get imageLift => 'تحرير صورة الصفحة';

  @override
  String get imageInsertHint => 'انقر على الصفحة لإضافة صورة';

  @override
  String get imageLiftHint =>
      'اسحب مربعاً حول صورة في الصفحة لنقلها أو قصّها أو ضبطها أو استبدالها أو حذفها';

  @override
  String get imageLifted =>
      'أصبحت الصورة قابلة للتحرير. يخفي مربع تغطية الأصل تحتها.';

  @override
  String get aboutNoAi =>
      'صُمّم لمن يبدع بيده: بلا ذكاء اصطناعي توليدي، بلا حساب، بلا خدمة سحابية إلزامية. كل شيء يعمل دون إنترنت، والنسخ الاحتياطي السحابي اختياري.';

  @override
  String get aboutOcrEngine =>
      'التعرّف على النص: محرك Tesseract OCR (رخصة Apache 2.0) على الجهاز؛ بيانات اللغة من tessdata_fast تُحمَّل مرة واحدة';

  @override
  String get cvTabLetterShort => 'الخطاب';

  @override
  String get tplResearchCover => 'غلاف بحث جامعي';

  @override
  String get tplResearchCoverDesc => 'الجامعة والعنوان والطالب والمشرف';

  @override
  String get tplWorksheet => 'ورقة عمل / اختبار';

  @override
  String get tplWorksheetDesc => 'ترويسة ودرجة واختيار من متعدد وصح وخطأ';

  @override
  String get tplTimetable => 'جدول حصص أسبوعي';

  @override
  String get tplTimetableDesc => '5 أيام × 7 حصص مع استراحة، أفقي';

  @override
  String get tplCertificate => 'شهادة شكر وتقدير';

  @override
  String get tplCertificateDesc => 'اسم قابل للتعديل وخانة توقيع وختم';

  @override
  String get tplGroupBusiness => 'الأعمال والاستخدام الشخصي';

  @override
  String get tplGroupEducation => 'للمعلمين والمعلمات والطلاب';

  @override
  String get tplCertificateHint =>
      'تلميح: أضف توقيعك وختمك المحفوظين من أداتي التوقيع والختم ثم اسحبهما إلى الخط ودائرة الختم.';

  @override
  String get compressUpload => 'رفع الواجبات (بلاك بورد، مودل…)';

  @override
  String get compressUploadDesc =>
      'يناسب حدّ الحجم مع وضوح القراءة، ويُبقي النص قابلاً للتحديد متى أمكن';

  @override
  String get compressUploadTarget => 'الحد الأقصى لحجم الملف';

  @override
  String get compressUploadSuffix => 'للرفع';

  @override
  String get compressUploadKeptText => 'تم الحفاظ على النص والجودة (بدون فقد).';

  @override
  String compressUploadRaster(int dpi) {
    return 'حُوّلت الصفحات إلى صور بدقة $dpi نقطة/بوصة لتناسب الحد؛ النص واضح للقراءة لكنه لم يعد قابلاً للتحديد.';
  }

  @override
  String compressUploadFits(String mb) {
    return 'جاهز للرفع (أقل من $mb ميغابايت)';
  }

  @override
  String compressUploadTooBig(String mb) {
    return 'ما زال أكبر من $mb ميغابايت — قسّم الملف أو اختر حداً أكبر';
  }

  @override
  String get ocrPacksTitle => 'بيانات لغات التعرّف على النص (OCR)';

  @override
  String get ocrPacksFirstUse => 'تحميل بيانات اللغة مرة واحدة';

  @override
  String get ocrPacksExplain =>
      'لتقليل حجم التطبيق، تُحمَّل بيانات لغة التعرّف على النص مرة واحدة عند أول استخدام وتُحفظ على جهازك، وبعدها يعمل التعرّف أوفلاين بالكامل. يُحمَّل ملف اللغة فقط — صورك ونصوصك لا تغادر جهازك أبداً.';

  @override
  String get ocrPacksSettingsDesc =>
      'تحميل أو استيراد أو حذف بيانات العربية والإنجليزية';

  @override
  String get ocrPackInstalled => 'مثبّتة';

  @override
  String get ocrPackDownload => 'تحميل';

  @override
  String get ocrPackDownloading => 'جارٍ تحميل';

  @override
  String get ocrPackImport => 'استيراد ملف';

  @override
  String get ocrPackImportInvalid =>
      'اختر ملفاً باسم ara.traineddata أو eng.traineddata.';

  @override
  String ocrPackError(String error) {
    return 'تعذّر التحميل ($error). تحقّق من الاتصال وحاول مجدداً، أو استورد الملف.';
  }

  @override
  String get toolOfficeImport => 'فتح ملفات وورد / إكسل / باوربوينت';

  @override
  String get toolOfficeImportDesc =>
      'تحويل ملفات DOCX وXLSX وPPTX إلى PDF قابل للتحرير على جهازك';

  @override
  String get toolTextExport => 'نص PDF إلى وورد / TXT / HTML';

  @override
  String get toolTextExportDesc => 'تصدير نص ملف PDF إلى ملف قابل للتحرير';

  @override
  String get officePick => 'اختر ملف وورد أو إكسل أو باوربوينت';

  @override
  String get officeFormats => 'DOCX • XLSX • PPTX';

  @override
  String get officeReading => 'جارٍ قراءة الملف…';

  @override
  String get officeLegacy =>
      'صيغ أوفيس القديمة (DOC وXLS وPPT) غير مدعومة. افتح الملف في تطبيق أوفيس أو تطبيقات جوجل واحفظه بصيغة DOCX أو XLSX أو PPTX ثم أعد المحاولة.';

  @override
  String get officeInvalid =>
      'تعذّرت قراءة هذا الملف. قد يكون تالفاً أو محمياً بكلمة مرور.';

  @override
  String officeError(String error) {
    return 'تعذّر فتح الملف: $error';
  }

  @override
  String get officePreview => 'معاينة';

  @override
  String get officeOpenDoc => 'فتح في محرّر المستندات';

  @override
  String get officeOpenStudio => 'فتح في الاستوديو';

  @override
  String get officeLocalNote =>
      'يُحوَّل الملف على جهازك ولا يُرفع إلى أي مكان. ملفات وورد تصبح مستند A4 قابلاً للتحرير، والجداول والشرائح تصبح صفحات استوديو قابلة للتعديل. التنسيقات المعقّدة تُنقل بشكل تقريبي.';

  @override
  String officeDocSummary(int blocks, int images) {
    return '$blocks فقرة • $images صورة';
  }

  @override
  String officeSheetSummary(int rows, int cols) {
    return '$rows صف × $cols عمود';
  }

  @override
  String officeSlideSummary(int count) {
    return '$count شريحة';
  }

  @override
  String get officeSlideNote =>
      'تبقى مربعات النص والأشكال والصور والجداول قابلة للتحريك في الاستوديو.';

  @override
  String officeTruncated(int rows, int cols) {
    return 'جدول كبير: تم استيراد أول $rows صف و$cols عمود فقط.';
  }

  @override
  String get officeLayerGrid => 'الخلفية';

  @override
  String get officeLayerContent => 'المحتوى';

  @override
  String get exportFormatDocx => 'مستند وورد';

  @override
  String get exportFormatTxt => 'نص عادي';

  @override
  String get exportFormatHtml => 'صفحة ويب';

  @override
  String get exportTextFormat => 'الصيغة';

  @override
  String get exportTextReading => 'جارٍ استخراج النص…';

  @override
  String get exportTextEmpty => 'لا يوجد نص في ملف PDF هذا';

  @override
  String get exportTextEmptyHint =>
      'غالباً هو مستند ممسوح ضوئياً. استخدم أداة «استخراج النص من الصور (OCR)» أولاً ثم صدّر.';

  @override
  String get exportTextNote =>
      'يصدّر طبقة النص في ملف PDF على جهازك (تُعاد الحروف العربية إلى أشكالها العادية). لا يُحتفظ بالتخطيط أو الصور أو الخطوط.';

  @override
  String get cloudTitle => 'السحابة والنسخ الاحتياطي (اختياري)';

  @override
  String get cloudSettingsDesc =>
      'Google Drive وDropbox… عبر منتقي الملفات في أندرويد. دون أي حساب.';

  @override
  String get cloudIntro =>
      'ميزة اختيارية. التطبيق يعمل بالكامل دون إنترنت ودون أي حساب. عند تثبيت تطبيقات Google Drive أو Dropbox أو OneDrive تظهر في منتقي الملفات في أندرويد: أنت تختار ما تستورده وأين تحفظ، ولا يرسل التطبيق أي شيء من تلقاء نفسه.';

  @override
  String get cloudFiles => 'الملفات';

  @override
  String get cloudImport => 'استيراد ملفات PDF من السحابة';

  @override
  String get cloudImportDesc =>
      'اختر ملفاً أو أكثر من Drive أو Dropbox أو الجهاز';

  @override
  String cloudImported(int count) {
    return 'أُضيف $count ملف إلى المكتبة';
  }

  @override
  String get cloudSave => 'حفظ ملف PDF في السحابة';

  @override
  String get cloudSaveDesc =>
      'اختر ملفاً من المكتبة ثم مجلداً في Drive أو Dropbox';

  @override
  String get cloudLibraryEmpty => 'المكتبة فارغة';

  @override
  String get cloudBackupSection => 'النسخ الاحتياطي والمزامنة بين الأجهزة';

  @override
  String get cloudBackup => 'إنشاء نسخة احتياطية كاملة';

  @override
  String get cloudBackupDesc =>
      'المكتبة والمستندات والسير الذاتية ومشاريع التحرير والتواقيع والخطوط والإعدادات في ملف ZIP واحد';

  @override
  String get cloudBackupWorking => 'جارٍ إنشاء النسخة الاحتياطية…';

  @override
  String cloudBackupSummary(int files, String size) {
    return '$files ملف • $size';
  }

  @override
  String get cloudSaveBackup => 'حفظ في Drive / Dropbox / الجهاز';

  @override
  String get cloudSaveBackupDesc => 'اختر الوجهة من منتقي الملفات';

  @override
  String get cloudRestore => 'استعادة نسخة احتياطية';

  @override
  String get cloudRestoreDesc =>
      'يستبدل بيانات هذا الجهاز بمحتوى ملف النسخة الاحتياطية';

  @override
  String cloudRestoreInvalid(String error) {
    return 'هذا ليس ملف نسخة احتياطية صالحاً لهذا التطبيق ($error)';
  }

  @override
  String get cloudRestoreConfirmTitle => 'استبدال البيانات الحالية؟';

  @override
  String cloudRestoreConfirm(String date, int files, String size) {
    return 'نسخة بتاريخ $date: ‏$files ملف، $size.\n\nسيُستبدل كل ما في التطبيق حالياً على هذا الجهاز بمحتوى النسخة.';
  }

  @override
  String get cloudRestoreReady => 'الاستعادة جاهزة';

  @override
  String get cloudRestoreReadyDesc =>
      'ستُطبَّق النسخة الاحتياطية عند التشغيل التالي للتطبيق. أغلق التطبيق ثم افتحه من جديد.';

  @override
  String get cloudLater => 'لاحقاً';

  @override
  String get cloudCloseApp => 'إغلاق التطبيق الآن';

  @override
  String get cloudSyncTip =>
      'لنقل عملك بين الهاتف والتابلت: أنشئ نسخة احتياطية هنا واحفظها في Drive أو Dropbox، ثم على الجهاز الآخر اختر «استعادة نسخة احتياطية» واختر الملف نفسه.';

  @override
  String get toolCloudDesc => 'استيراد وحفظ ونسخ احتياطي عبر Drive أو Dropbox';

  @override
  String get legalTerms => 'شروط الاستخدام وإخلاء المسؤولية';

  @override
  String get legalPrivacy => 'سياسة الخصوصية';

  @override
  String get consentTitle => 'قبل أن تبدأ';

  @override
  String get consentLocal =>
      'هذا التطبيق أداة محلية: تتم معالجة ملفاتك وتبقى جميعها على جهازك. لا حساب ولا إعلانات ولا تتبّع، ولا يُرفع أي شيء إلى أي خادم.';

  @override
  String get consentResponsibility =>
      'تتحمّل وحدك كامل المسؤولية عن محتوى الملفات التي تعدّلها أو تنشئها أو توقّعها أو تشاركها، وعن امتلاكك الحق في استخدامها.';

  @override
  String get consentProhibited =>
      'يُحظر استخدام التطبيق في التزوير (المستندات أو الشهادات أو الأختام أو التواقيع) أو انتهاك حقوق الغير أو أي غرض غير مشروع.';

  @override
  String get consentPasswords =>
      'أداة فك القفل تعمل فقط بكلمة المرور الصحيحة للملف، ولا يكسر التطبيق كلمات المرور.';

  @override
  String get consentFooter =>
      'بالضغط على الزر فإنك توافق على شروط الاستخدام وسياسة الخصوصية. تُحفظ موافقتك على هذا الجهاز فقط.';

  @override
  String get consentAccept => 'أوافق والمتابعة';

  @override
  String get unlockLegalNote =>
      'يعمل فك القفل فقط عند إدخال كلمة المرور الصحيحة للملف. استخدمه فقط مع الملفات التي تملكها أو المصرّح لك بفتحها؛ لا يكسر التطبيق كلمات المرور ولا يتجاوزها.';

  @override
  String get officeChoose => 'اختر ملفاً';

  @override
  String get editTextDirectly => 'تحرير النص مباشرة';

  @override
  String get openFile => 'فتح ملف';

  @override
  String get filterAll => 'الكل';

  @override
  String get formatsTitle => 'الصيغ المدعومة';

  @override
  String get formatsBody =>
      'تُفتح هنا ملفات PDF ووورد (DOCX) وإكسل (XLSX) وباوربوينت (PPTX). زر «تحرير النص مباشرة» يفتح نص أي منها في المحرر، ثم احفظه أو صدّره بصيغة PDF أو DOCX أو TXT أو HTML أو XLSX أو PPTX. الصيغ القديمة (DOC وXLS وPPT) يجب حفظها أولاً بصيغة DOCX أو XLSX أو PPTX من تطبيقات أوفيس أو جوجل.';

  @override
  String get exportAs => 'تصدير';

  @override
  String get exportFmtPdf => 'PDF (معاينة وطباعة وحفظ في المكتبة)';

  @override
  String get exportFmtPdfDesc => 'تخطيط A4 مطابق مع الخطوط والصور';

  @override
  String get exportFmtDocxDesc =>
      'قابل للتحرير في وورد ومستندات جوجل: العناوين والتنسيق والقوائم والصور';

  @override
  String get exportFmtTxtDesc => 'نص فقط بدون تنسيق';

  @override
  String get exportFmtHtmlDesc => 'صفحة ويب بالتنسيق والصور';

  @override
  String get exportFmtXlsx => 'جدول إكسل';

  @override
  String get exportFmtXlsxDesc =>
      'كل فقرة صف، وافصل الخلايا بعلامة | أو Tab. فاصل الصفحة يبدأ ورقة جديدة.';

  @override
  String get exportFmtPptx => 'شرائح باوربوينت';

  @override
  String get exportFmtPptxDesc =>
      'كل عنوان يبدأ شريحة، والنص تحته يصبح نقاطها مع أول صورة';

  @override
  String get textWrap => 'موضع النص';

  @override
  String get textAboveImage => 'النص فوق الصورة';

  @override
  String get textBelowImage => 'النص تحت الصورة';

  @override
  String get textRightOfImage => 'النص يمين الصورة';

  @override
  String get textLeftOfImage => 'النص يسار الصورة';

  @override
  String get imageDragHint =>
      'حدّد الصورة ثم اسحبها: يميناً أو يساراً لتغيير جانبها، وأعلى أو أسفل لنقلها بين الفقرات.';

  @override
  String get removeWhiteBg => 'جعل الخلفية البيضاء شفافة';

  @override
  String get removeWhiteBgDesc => 'يزيل لون الورقة ويُبقي الحبر فقط';

  @override
  String get bgSensitivity => 'درجة الحساسية';

  @override
  String get importSignatureTab => 'صورة';

  @override
  String get importSignatureImage => 'استيراد من الاستوديو';

  @override
  String get importSignatureHint =>
      'اختر صورة توقيعك على ورقة بيضاء، ويمكنك جعل الخلفية البيضاء شفافة.';

  @override
  String get stampImage => 'صورة ختم من الاستوديو';

  @override
  String get stampDayName => 'إضافة اسم اليوم';

  @override
  String get stampTime => 'إضافة الوقت (الساعة)';

  @override
  String get toolImageCompress => 'ضغط حجم الصور';

  @override
  String get toolImageCompressDesc =>
      'قلّل حجم الصور (JPG و PNG و WebP) لتناسب حدود رفع المواقع';

  @override
  String get imgCompressPick => 'اختر صورة';

  @override
  String get imgCompressOther => 'اختيار صورة أخرى';

  @override
  String get imgCompressNotImage => 'هذا الملف ليس صورة مدعومة';

  @override
  String get imgCompressBefore => 'قبل';

  @override
  String get imgCompressAfter => 'بعد';

  @override
  String imgCompressSaved(String percent) {
    return 'أصغر بنسبة $percent٪';
  }

  @override
  String get imgCompressNoGain => 'ليست أصغر من الأصل';

  @override
  String get imgCompressTooSmall =>
      'تعذّر الوصول لهذا الحجم، وهذه أصغر نتيجة ممكنة.';

  @override
  String get imgCompressFormat => 'صيغة الحفظ';

  @override
  String get imgCompressPngNote =>
      'صيغة PNG بلا فقد: يُقلَّل الحجم بلوحة 256 لوناً وتصغير الأبعاد.';

  @override
  String get imgCompressTarget => 'الحد الأقصى للحجم';

  @override
  String get imgCompressManual => 'يدوي';

  @override
  String get imgCompressQuality => 'الجودة';

  @override
  String get imgCompressDimensions => 'الأبعاد';

  @override
  String get cvSectionOptions => 'اسم القسم والخط';

  @override
  String get cvSectionTitle => 'اسم القسم';

  @override
  String get cvSectionTitleReset => 'الاسم الافتراضي';

  @override
  String get cvSectionOwnFont => 'خط خاص بهذا القسم';

  @override
  String get cvAddSection => 'إضافة قسم جديد';

  @override
  String get cvSectionLayout => 'طريقة العرض';

  @override
  String get cvKindBullets => 'قائمة';

  @override
  String get cvKindText => 'فقرة';

  @override
  String get cvKindFields => 'حقول';

  @override
  String get cvCustomSection => 'قسم مخصص';

  @override
  String get cvDeleteSection => 'حذف هذا القسم؟';

  @override
  String get cvFieldLabel => 'الحقل';

  @override
  String get cvFieldValue => 'القيمة';

  @override
  String get cvCustomField => 'حقل مخصص';

  @override
  String get cvSaveTemplate => 'حفظ كملف قالب';

  @override
  String get cvTemplateWithContent => 'قالب مع النصوص';

  @override
  String get cvTemplatePrivacy => 'لا تُضمَّن الصورة الشخصية ولا التوقيع';

  @override
  String get cvTemplateLayoutOnly => 'التصميم والأقسام فقط (حقول فارغة)';

  @override
  String get cvImportTemplate => 'استيراد قالب سيرة ذاتية';

  @override
  String get cvImportTemplateHint =>
      'ملف قالب محفوظ من هذا التطبيق بصيغة JSON، ويُحفظ كسيرة ذاتية جديدة يمكنك تعديلها في أي وقت.';

  @override
  String cvTemplateImported(String name) {
    return 'تم الاستيراد: $name';
  }

  @override
  String get cvTemplateInvalid =>
      'هذا الملف ليس قالب سيرة ذاتية من هذا التطبيق';

  @override
  String get importFromDevice => 'من الجهاز';

  @override
  String get importFromLink => 'من رابط';

  @override
  String get importFromLinkNote => 'يُنزَّل هذا الملف فقط وعند طلبك فقط';

  @override
  String get linkInvalid => 'أدخل رابطاً صحيحاً يبدأ بـ https';

  @override
  String get linkTooLarge => 'الملف كبير جداً';

  @override
  String get linkNetwork => 'تعذّر الاتصال، تحقّق من الإنترنت.';

  @override
  String linkFailed(String code) {
    return 'فشل التنزيل ($code)';
  }

  @override
  String get linkDownloading => 'جارٍ التنزيل…';

  @override
  String get tplMine => 'قوالبي';

  @override
  String get tplMineEmpty =>
      'استورد تصميمك الخاص (PDF أو Word أو صورة أو رابط) وأعد استخدامه في الاستوديو في أي وقت.';

  @override
  String get tplImport => 'استيراد قالب تصميم';

  @override
  String get tplImportHint =>
      'ملف PDF أو Word ‏(docx) أو صورة (JPG أو PNG أو WebP). يُحفظ في «قوالبي»، وكل استخدام يفتح نسخة قابلة للتعديل.';

  @override
  String tplImported(String name) {
    return 'حُفظ في قوالبي: $name';
  }

  @override
  String get tplImportUnsupported =>
      'ملف غير مدعوم. استخدم PDF أو docx أو صورة.';

  @override
  String get tplImportEncrypted =>
      'ملف PDF هذا محمي بكلمة مرور، افتح قفله أولاً.';

  @override
  String get tplImportEmpty => 'الملف لا يحتوي على صفحات أو محتوى';

  @override
  String get tplDeleteConfirm => 'حذف هذا القالب؟';

  @override
  String get errorNoSpace =>
      'مساحة التخزين في الجهاز غير كافية. أفرغ بعض المساحة ثم حاول مرة أخرى.';

  @override
  String get errorOffline =>
      'لا يوجد اتصال بالإنترنت. هذه الخطوة وحدها تحتاج إلى الإنترنت، وباقي التطبيق يعمل دونه.';

  @override
  String get errorPassword => 'كلمة المرور غير صحيحة أو الملف محمي.';

  @override
  String get errorDamaged => 'الملف تالف أو ليس ملف PDF صالحاً.';

  @override
  String get pageTabPaper => 'الورق';

  @override
  String get pageTabMargins => 'الهوامش';

  @override
  String get pageTabText => 'النص';

  @override
  String get pageTabDesign => 'التصميم';

  @override
  String get pageTabHeaderFooter => 'الرأس والتذييل';

  @override
  String get paperGroupIsoA => 'ISO A';

  @override
  String get paperGroupIsoB => 'ISO B';

  @override
  String get paperGroupIsoC => 'ISO C والأظرف';

  @override
  String get paperGroupAnsi => 'الأمريكية (ANSI)';

  @override
  String get paperGroupPhoto => 'الصور والبطاقات';

  @override
  String get paperGroupArch => 'الهندسية (ARCH)';

  @override
  String get paperGroupCustom => 'حجم مخصّص';

  @override
  String get paperCustom => 'مخصّص';

  @override
  String get paperWidth => 'العرض';

  @override
  String get paperHeight => 'الارتفاع';

  @override
  String get paperUnit => 'الوحدة';

  @override
  String paperCustomRange(String min, String max) {
    return 'من $min إلى $max — يُحفظ آخر حجم مخصّص على جهازك.';
  }

  @override
  String get paperApply => 'تطبيق';

  @override
  String pageDetails(String name, String size, String pt) {
    return '$name · $size · $pt نقطة';
  }

  @override
  String get marginsFitted => 'صُغّرت الهوامش لتناسب الورقة الصغيرة.';

  @override
  String get pageColor => 'لون الصفحة';

  @override
  String get pageColorWhite => 'أبيض';

  @override
  String get pageBorder => 'حدود الصفحة';

  @override
  String get borderNone => 'بدون';

  @override
  String get borderSingle => 'خط';

  @override
  String get borderDouble => 'مزدوج';

  @override
  String get borderDashed => 'متقطّع';

  @override
  String get borderWidth => 'السُّمك';

  @override
  String get borderInset => 'البُعد عن الحافة';

  @override
  String get borderColor => 'لون الحدود';

  @override
  String get watermarkNoneHint => 'اتركه فارغاً لإلغاء العلامة المائية.';

  @override
  String get watermarkAngle => 'الزاوية';

  @override
  String get headerText => 'نص الرأس';

  @override
  String get footerText => 'نص التذييل';

  @override
  String get insertPageNumber => '+ رقم الصفحة';

  @override
  String get insertPageCount => '+ عدد الصفحات';

  @override
  String decorTokensHint(String a, String b) {
    return '$a = رقم الصفحة، $b = عدد الصفحات.';
  }

  @override
  String get decorColor => 'لون الرأس والتذييل';

  @override
  String get bandTop => 'أعلى';

  @override
  String get bandBottom => 'أسفل';

  @override
  String docPagesLive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count صفحة',
      few: '$count صفحات',
      two: 'صفحتان',
      one: 'صفحة واحدة',
    );
    return '$_temp0';
  }

  @override
  String get docPagesCounting => 'جارٍ حساب الصفحات…';

  @override
  String get docPagesTooltip =>
      'عدد صفحات المستند بعد التوزيع التلقائي — اضغط للمعاينة';

  @override
  String get caseLower => 'أحرف صغيرة';

  @override
  String get caseSentence => 'حالة الجملة';

  @override
  String get caseTitle => 'أول حرف كبير';

  @override
  String get caseToggle => 'عكس الحالة';

  @override
  String get caseUpper => 'أحرف كبيرة';

  @override
  String get changeCase => 'حالة الأحرف الإنجليزية';

  @override
  String get columnAfter => 'عمود بعد';

  @override
  String get columnBefore => 'عمود قبل';

  @override
  String get cut => 'قص';

  @override
  String get paste => 'لصق';

  @override
  String get deleteColumn => 'حذف عمود';

  @override
  String get deleteRow => 'حذف صف';

  @override
  String get docDirectionLtr => 'المستند: يسار←يمين';

  @override
  String get docDirectionRtl => 'المستند: يمين←يسار';

  @override
  String get docSaved => 'تم حفظ المستند';

  @override
  String get documentFont => 'خط المستند';

  @override
  String get editLink => 'تعديل الرابط';

  @override
  String get fillColor => 'لون التعبئة';

  @override
  String get findArabicHint =>
      'يتجاهل البحث التشكيل وأشكال الألف والياء والتاء المربوطة';

  @override
  String get findHint => 'بحث في المستند';

  @override
  String get findNext => 'التالي';

  @override
  String get findPrevious => 'السابق';

  @override
  String get findNoMatches => 'لا نتائج';

  @override
  String get findReplace => 'بحث واستبدال';

  @override
  String get footnoteText => 'نص الحاشية السفلية';

  @override
  String get formatPainter => 'نسخ التنسيق';

  @override
  String get formatPainterApply => 'تطبيق التنسيق المنسوخ';

  @override
  String get formatPainterHint =>
      'حُفظ التنسيق. حدّد نصاً (أو ضع المؤشر على كلمة) ثم اضغط زر الفرشاة مرة أخرى لتطبيقه.';

  @override
  String get gridlines => 'خطوط الشبكة';

  @override
  String get headerShade => 'تظليل الرأس';

  @override
  String get headingColor => 'لون العناوين';

  @override
  String get headingColorReset => 'العناوين بالأسود';

  @override
  String get highlightYellow => 'تمييز أصفر';

  @override
  String get insertFootnote => 'حاشية سفلية';

  @override
  String get insertLink => 'رابط تشعبي';

  @override
  String get insertShape => 'شكل';

  @override
  String get insertSymbol => 'رموز خاصة';

  @override
  String get insertTable => 'جدول';

  @override
  String get insertTextBox => 'مربع نص';

  @override
  String get insertToc => 'جدول المحتويات';

  @override
  String get linkAddress => 'العنوان (موقع، بريد أو هاتف)';

  @override
  String get linkOpenFailed => 'تعذّر فتح الرابط';

  @override
  String get linkText => 'النص الظاهر';

  @override
  String get matchCase => 'مطابقة حالة الأحرف';

  @override
  String get navigationEmpty =>
      'لا توجد عناوين بعد. استخدم أنماط العناوين (عنوان 1–3) لتظهر هنا.';

  @override
  String get navigationPane => 'جزء التنقل';

  @override
  String get noBorder => 'بلا حدود';

  @override
  String get noShading => 'بلا تظليل';

  @override
  String get openLink => 'فتح الرابط';

  @override
  String get paragraphBorder => 'حدود';

  @override
  String get paragraphSpacing => 'تباعد الفقرات';

  @override
  String get paragraphSpacingPreset => 'تباعد المستند';

  @override
  String get readMode => 'وضع القراءة';

  @override
  String get removeLink => 'إزالة الرابط';

  @override
  String get replaceAll => 'استبدال الكل';

  @override
  String get replaceHint => 'استبدال بـ';

  @override
  String get replaceOne => 'استبدال';

  @override
  String get rowAbove => 'صف أعلى';

  @override
  String get rowBelow => 'صف أسفل';

  @override
  String get selectTextFirst => 'حدّد نصاً أولاً';

  @override
  String get shading => 'تظليل';

  @override
  String get shapeDiamond => 'معيّن';

  @override
  String get shapeRectangle => 'مستطيل';

  @override
  String get shapeRounded => 'مستطيل مستدير';

  @override
  String get shapeStar => 'نجمة';

  @override
  String get shapeTriangle => 'مثلث';

  @override
  String get shorter => 'أقصر';

  @override
  String get taller => 'أطول';

  @override
  String get thinner => 'خط أرفع';

  @override
  String get thicker => 'خط أعرض';

  @override
  String get spaceAfter => 'بعد الفقرة';

  @override
  String get spaceBefore => 'قبل الفقرة';

  @override
  String get spacingAuto => 'تلقائي';

  @override
  String get spacingCompact => 'مضغوط';

  @override
  String get spacingNormal => 'عادي';

  @override
  String get spacingRelaxed => 'مريح';

  @override
  String get statChars => 'الحروف (مع المسافات)';

  @override
  String get statCharsNoSpaces => 'الحروف (بدون مسافات)';

  @override
  String get statFootnotes => 'الحواشي السفلية';

  @override
  String get statPages => 'الصفحات';

  @override
  String get statParagraphs => 'الفقرات';

  @override
  String get statSelection => 'كلمات النص المحدد';

  @override
  String get statTables => 'الجداول';

  @override
  String get statWords => 'الكلمات';

  @override
  String get styleNormal => 'عادي';

  @override
  String get styleTitle => 'عنوان رئيسي';

  @override
  String get subscript => 'منخفض';

  @override
  String get superscript => 'مرتفع';

  @override
  String get symbolsArabic => 'عربية';

  @override
  String get symbolsArrows => 'أسهم';

  @override
  String get symbolsCommon => 'شائعة';

  @override
  String get symbolsCurrency => 'عملات';

  @override
  String get symbolsMarks => 'علامات';

  @override
  String get symbolsMath => 'رياضيات';

  @override
  String get tabFile => 'ملف';

  @override
  String get tabHome => 'الشريط الرئيسي';

  @override
  String get tabInsert => 'إدراج';

  @override
  String get tabDesign => 'تصميم';

  @override
  String get tabLayout => 'تخطيط';

  @override
  String get tabReferences => 'مراجع';

  @override
  String get tabView => 'عرض';

  @override
  String get tabPicture => 'الصورة';

  @override
  String get tabShape => 'الشكل';

  @override
  String get tabTable => 'الجدول';

  @override
  String get tabTextBox => 'مربع النص';

  @override
  String get tabToc => 'المحتويات';

  @override
  String get tableColumns => 'الأعمدة';

  @override
  String get tableRows => 'الصفوف';

  @override
  String get tableHeaderRow => 'صف رأس';

  @override
  String get tapInTextFirst => 'ضع المؤشر داخل فقرة أولاً';

  @override
  String get tocEmpty => 'ستظهر هنا العناوين (عنوان 1–3) مع أرقام صفحاتها.';

  @override
  String get tocTitle => 'المحتويات';

  @override
  String get tocTitleLabel => 'عنوان الجدول';

  @override
  String get tocUpdated => 'تم تحديث جدول المحتويات';

  @override
  String get updateToc => 'تحديث المحتويات';

  @override
  String get webLayout => 'تخطيط الجوال';

  @override
  String get wholeWord => 'كلمة كاملة';

  @override
  String get wordCount => 'عدّاد الكلمات';

  @override
  String get wrapInline => 'ضمن السطر';

  @override
  String get zoomIn => 'تكبير';

  @override
  String get zoomOut => 'تصغير';

  @override
  String findPosition(String a, String b) {
    return '$a من $b';
  }

  @override
  String points(int n) {
    return '$n نقطة';
  }

  @override
  String spacingDefault(String value) {
    return 'افتراضي المستند ($value)';
  }

  @override
  String replacedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'استُبدل $count موضعاً',
      few: 'استُبدلت $count مواضع',
      two: 'استُبدل موضعان',
      one: 'استُبدل موضع واحد',
      zero: 'لم يُستبدل شيء',
    );
    return '$_temp0';
  }

  @override
  String get toolSpreadsheets => 'الجداول';

  @override
  String get toolSpreadsheetsDesc =>
      'Excel مبسّط: صيغ، تنسيقات، فرز وتصفية، وتصدير XLSX و PDF';

  @override
  String get newSpreadsheet => 'جدول جديد';

  @override
  String get openXlsx => 'فتح ملف Excel';

  @override
  String get untitledSheet => 'جدول بلا عنوان';

  @override
  String sheetDefaultName(int n) {
    return 'ورقة$n';
  }

  @override
  String get sheetNamePrefix => 'ورقة';

  @override
  String get sheetsEmpty =>
      'لا توجد جداول بعد. أنشئ جدولًا جديدًا أو افتح ملف Excel ‏(.xlsx) لتعديله.';

  @override
  String sheetSummary(int sheets, int cells) {
    String _temp0 = intl.Intl.pluralLogic(
      sheets,
      locale: localeName,
      other: '$sheets ورقة',
      few: '$sheets أوراق',
      two: 'ورقتان',
      one: 'ورقة واحدة',
    );
    return '$_temp0 · $cells خلية';
  }

  @override
  String get deleteSheetConfirm => 'حذف هذا الجدول؟';

  @override
  String sheetDeleteConfirm(String name) {
    return 'حذف الورقة «$name»؟';
  }

  @override
  String get sheetNameTaken => 'يوجد ورقة أخرى بالاسم نفسه';

  @override
  String get sheetAdd => 'إضافة ورقة';

  @override
  String get sheetGoTo => 'الانتقال إلى خلية أو نطاق';

  @override
  String get sheetBadReference => 'مرجع غير صالح (مثل B7 أو A1:C5)';

  @override
  String get sheetNotInList => 'هذه الخلية تقبل قيمة من قائمتها فقط';

  @override
  String sheetPickValue(String cell) {
    return 'اختر قيمة للخلية $cell';
  }

  @override
  String sheetCopied(String range) {
    return 'تم نسخ $range';
  }

  @override
  String get sheetSaved => 'تم حفظ الجدول';

  @override
  String get sheetExporting => 'جارٍ التصدير…';

  @override
  String get sheetTabFormulas => 'الصيغ';

  @override
  String get sheetTabData => 'البيانات';

  @override
  String get sheetExportXlsx => 'تصدير Excel';

  @override
  String get sheetPdfAllSheets => 'PDF لكل الأوراق';

  @override
  String get sheetAutomatic => 'تلقائي';

  @override
  String get sheetNoFill => 'بلا تعبئة';

  @override
  String get sheetBorders => 'الحدود';

  @override
  String get sheetHAlign => 'المحاذاة الأفقية';

  @override
  String get sheetVAlign => 'المحاذاة العمودية';

  @override
  String get sheetAlignGeneral => 'عام (حسب القيمة)';

  @override
  String get sheetAlignTop => 'أعلى';

  @override
  String get sheetAlignMiddle => 'وسط';

  @override
  String get sheetAlignBottom => 'أسفل';

  @override
  String get sheetWrap => 'التفاف النص';

  @override
  String get sheetMergeCenter => 'دمج وتوسيط';

  @override
  String get sheetNumberFormat => 'تنسيق الأرقام';

  @override
  String get sheetFormatGeneral => 'عام';

  @override
  String get sheetFormatNumber => 'رقم';

  @override
  String get sheetFormatCurrency => 'عملة';

  @override
  String get sheetFormatPercent => 'نسبة مئوية';

  @override
  String get sheetFormatDate => 'تاريخ';

  @override
  String get sheetFormatTime => 'وقت';

  @override
  String get sheetFormatDateTime => 'تاريخ ووقت';

  @override
  String get sheetFormatText => 'نص';

  @override
  String get sheetDecimalPlaces => 'المنازل العشرية';

  @override
  String get sheetThousands => 'فاصل الآلاف';

  @override
  String get sheetMoreDecimals => 'زيادة المنازل العشرية';

  @override
  String get sheetFewerDecimals => 'تقليل المنازل العشرية';

  @override
  String get sheetClear => 'مسح';

  @override
  String get sheetClearAll => 'مسح الكل';

  @override
  String get sheetClearContents => 'مسح المحتوى';

  @override
  String get sheetInsertRowAbove => 'صف أعلى';

  @override
  String get sheetInsertRowBelow => 'صف أسفل';

  @override
  String get sheetInsertColBefore => 'عمود قبل';

  @override
  String get sheetInsertColAfter => 'عمود بعد';

  @override
  String get sheetDeleteRows => 'حذف الصفوف';

  @override
  String get sheetDeleteCols => 'حذف الأعمدة';

  @override
  String get sheetColumnWidth => 'عرض العمود';

  @override
  String get sheetRowHeight => 'ارتفاع الصف';

  @override
  String get sheetAutoFit => 'ملاءمة العرض';

  @override
  String get sheetPoints => 'نقطة';

  @override
  String get sheetSizeRange =>
      'من 8 إلى 600 نقطة، ويمكنك أيضًا سحب حافة العنوان';

  @override
  String get sheetAutoSum => 'جمع تلقائي';

  @override
  String get sheetFunctions => 'الدوال';

  @override
  String get sheetFunctionsHelp =>
      'تبدأ الصيغ بعلامة =، وتُفصل الوسائط بفاصلة (, أو ،). اضغط على الخلايا أثناء كتابة الصيغة لإضافة مراجعها.';

  @override
  String get sheetShowFormulas => 'إظهار الصيغ';

  @override
  String get sheetSortAsc => 'فرز تصاعدي';

  @override
  String get sheetSortDesc => 'فرز تنازلي';

  @override
  String get sheetSortMerged => 'ألغِ دمج الخلايا الممتدة عبر الصفوف قبل الفرز';

  @override
  String get sheetClearFilters => 'مسح التصفية';

  @override
  String get sheetFilterHint =>
      'اضغط زر التصفية في خلية العنوان لاختيار ما يظهر';

  @override
  String sheetFilterTitle(String column) {
    return 'تصفية: $column';
  }

  @override
  String get sheetBlanks => '(فارغة)';

  @override
  String get searchHint => 'بحث';

  @override
  String get sheetRemoveDuplicates => 'إزالة التكرارات';

  @override
  String get sheetDuplicatesHelp =>
      'تُحذف الصفوف التي تكرّر صفًا سابقًا في الأعمدة المختارة.';

  @override
  String get sheetHasHeader => 'بياناتي تحتوي صف عناوين';

  @override
  String sheetColumnN(String name) {
    return 'العمود $name';
  }

  @override
  String sheetDuplicatesRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'حُذف $count صفًا مكررًا',
      few: 'حُذفت $count صفوف مكررة',
      two: 'حُذف صفان مكرران',
      one: 'حُذف صف مكرر واحد',
      zero: 'لا توجد صفوف مكررة',
    );
    return '$_temp0';
  }

  @override
  String get sheetValidation => 'قائمة منسدلة';

  @override
  String sheetValidationHelp(String range) {
    return 'القيم المسموح بها في $range، قيمة في كل سطر:';
  }

  @override
  String get sheetValidationHint => 'مدفوع\nآجل\nملغى';

  @override
  String get sheetFreezeRow => 'تجميد الصف الأول';

  @override
  String get sheetFreezeCol => 'تجميد العمود الأول';

  @override
  String get sheetFitWidth => 'ملاءمة عرض الصفحة';

  @override
  String get sheetFitWidthHelp => 'تصغير الأعمدة كلها لتتسع في عرض صفحة واحدة';

  @override
  String get sheetRepeatHeader => 'تكرار صف العناوين';

  @override
  String get sheetRepeatHeaderHelp => 'طباعة الصف الأول أعلى كل صفحة';

  @override
  String get sheetPrintGridlines => 'طباعة خطوط الشبكة';

  @override
  String get sheetPageNumbers => 'أرقام الصفحات';

  @override
  String sheetScale(int percent) {
    return 'المقياس $percent٪';
  }

  @override
  String get fnSum => 'يجمع الأرقام';

  @override
  String get fnAverage => 'متوسط الأرقام';

  @override
  String get fnCount => 'يعدّ الخلايا التي تحتوي أرقامًا';

  @override
  String get fnCounta => 'يعدّ الخلايا غير الفارغة';

  @override
  String get fnMin => 'أصغر رقم';

  @override
  String get fnMax => 'أكبر رقم';

  @override
  String get fnIf => 'قيمة عند تحقق الشرط وأخرى عند عدمه';

  @override
  String get fnRound => 'يقرّب إلى عدد من المنازل العشرية';

  @override
  String get fnSumif => 'يجمع الخلايا التي تحقق شرطًا';

  @override
  String get fnCountif => 'يعدّ الخلايا التي تحقق شرطًا';

  @override
  String get fnAverageif => 'متوسط الخلايا التي تحقق شرطًا';

  @override
  String get fnIferror => 'قيمة بديلة عندما تعطي الصيغة خطأ';

  @override
  String get fnAbs => 'القيمة المطلقة';

  @override
  String get fnAnd => 'TRUE إذا تحققت كل الشروط';

  @override
  String get fnOr => 'TRUE إذا تحقق أي شرط';

  @override
  String get fnNot => 'يعكس TRUE و FALSE';

  @override
  String get fnConcat => 'يدمج النصوص';

  @override
  String get fnToday => 'تاريخ اليوم';

  @override
  String get sheetOpenAgain =>
      'سبق أن عدّلت هذا الملف. هل تتابع نسختك المحفوظة أم تعيد تحميله من الملف؟';

  @override
  String get sheetReloadFile => 'إعادة التحميل';

  @override
  String get sheetContinueEditing => 'متابعة التعديل';

  @override
  String get sheetEditSpreadsheet => 'تعديل كجدول';

  @override
  String get toolPresentations => 'العروض التقديمية';

  @override
  String get newPresentation => 'عرض جديد';

  @override
  String get untitledDeck => 'عرض بلا عنوان';

  @override
  String get decksEmpty =>
      'لا توجد عروض بعد. أنشئ عرضًا جديدًا أو افتح ملف PowerPoint (.pptx) لتعديله.';

  @override
  String get openPptx => 'فتح ملف PowerPoint';

  @override
  String get deleteDeckConfirm => 'حذف هذا العرض؟';

  @override
  String get deckEditPresentation => 'تعديل العرض';

  @override
  String get deckTabFormat => 'تنسيق';

  @override
  String get deckTabArrange => 'ترتيب';

  @override
  String get layoutTitle => 'شريحة عنوان';

  @override
  String get layoutTitleContent => 'عنوان ومحتوى';

  @override
  String get layoutComparison => 'مقارنة';

  @override
  String get layoutBlank => 'فارغة';

  @override
  String get deckChooseLayout => 'اختر تخطيط الشريحة';

  @override
  String get hintTitle => 'انقر مرتين لإضافة عنوان';

  @override
  String get hintSubtitle => 'انقر مرتين لإضافة عنوان فرعي';

  @override
  String get hintBody => 'انقر مرتين لإضافة نص';

  @override
  String get hintColumnHead => 'انقر مرتين لإضافة عنوان العمود';

  @override
  String get deckNewSlide => 'شريحة جديدة';

  @override
  String get deckDuplicateSlide => 'تكرار الشريحة';

  @override
  String get deckDeleteSlide => 'حذف الشريحة';

  @override
  String get deckChangeLayout => 'التخطيط';

  @override
  String get deckLastSlide => 'يجب أن يبقى في العرض شريحة واحدة على الأقل';

  @override
  String get deckSlideDeleted => 'حُذفت الشريحة';

  @override
  String get deckTextBox => 'مربع نص';

  @override
  String get shapeRoundRect => 'مستطيل مستدير';

  @override
  String get deckPicture => 'صورة';

  @override
  String get deckReplacePicture => 'استبدال الصورة';

  @override
  String get deckBorderColor => 'لون الحد';

  @override
  String get deckBringForward => 'تقديم خطوة';

  @override
  String get deckSendBackward => 'إرجاع خطوة';

  @override
  String get deckGroup => 'تجميع';

  @override
  String get deckUngroup => 'فك التجميع';

  @override
  String get deckAlignLeft => 'محاذاة لليسار';

  @override
  String get deckAlignHCenter => 'توسيط أفقي';

  @override
  String get deckAlignRight => 'محاذاة لليمين';

  @override
  String get deckAlignTop => 'محاذاة للأعلى';

  @override
  String get deckAlignVMiddle => 'توسيط عمودي';

  @override
  String get deckAlignBottom => 'محاذاة للأسفل';

  @override
  String get deckDistributeH => 'توزيع أفقي';

  @override
  String get deckDistributeV => 'توزيع عمودي';

  @override
  String get deckRotate90 => 'تدوير 90°';

  @override
  String get deckResetRotation => 'بلا تدوير';

  @override
  String get deckMultiSelect => 'تحديد متعدد';

  @override
  String get deckMultiHint =>
      'اضغط على العناصر لإضافتها إلى التحديد أو إزالتها منه';

  @override
  String get deckGroupHint => 'اختر عنصرين أو أكثر للتجميع';

  @override
  String get deckDistributeHint => 'اختر ثلاثة عناصر أو أكثر للتوزيع';

  @override
  String get deckAlignHint =>
      'عنصر واحد يُحاذى إلى الشريحة، وعدة عناصر تُحاذى فيما بينها';

  @override
  String get deckBullets => 'تعداد نقطي';

  @override
  String get deckThemeFont => 'خط النسق';

  @override
  String get deckTheme => 'النسق';

  @override
  String get deckThemeOffice => 'مكتبي';

  @override
  String get deckThemeDesert => 'صحراء';

  @override
  String get deckThemeOcean => 'محيط';

  @override
  String get deckThemeForest => 'غابة';

  @override
  String get deckThemeNight => 'ليل';

  @override
  String get deckThemeRoyal => 'ملكي';

  @override
  String get deckThemeMint => 'نعناع';

  @override
  String get deckThemeCoral => 'مرجان';

  @override
  String get deckThemeCustom => 'مخصص';

  @override
  String get deckThemeColors => 'ألوان النسق';

  @override
  String get deckThemeHint => 'تتغيّر ألوان النسق وخطوطه في كل الشرائح معًا';

  @override
  String get deckSlotBg => 'الخلفية 1';

  @override
  String get deckSlotBg2 => 'الخلفية 2';

  @override
  String get deckSlotText => 'النص 1';

  @override
  String get deckSlotText2 => 'النص 2';

  @override
  String deckSlotAccent(int n) {
    return 'تمييز $n';
  }

  @override
  String get deckBackground => 'الخلفية';

  @override
  String get deckBgTheme => 'حسب النسق';

  @override
  String get deckBgSolid => 'لون';

  @override
  String get deckBgGradient => 'تدرّج';

  @override
  String get deckBgImage => 'صورة';

  @override
  String get deckGradientAngle => 'الزاوية';

  @override
  String get deckBgDim => 'تعتيم';

  @override
  String get deckApplyAll => 'تطبيق على كل الشرائح';

  @override
  String get deckColor1 => 'اللون الأول';

  @override
  String get deckColor2 => 'اللون الثاني';

  @override
  String get deckSlideSize => 'مقاس الشرائح';

  @override
  String get deckRatioWide => 'عريض 16:9';

  @override
  String get deckRatioStandard => 'قياسي 4:3';

  @override
  String get deckRatioCustom => 'مخصص';

  @override
  String get deckWidthCm => 'العرض (سم)';

  @override
  String get deckHeightCm => 'الارتفاع (سم)';

  @override
  String get exportPptx => 'تصدير PowerPoint (.pptx)';

  @override
  String get deckPresent => 'عرض الشرائح';

  @override
  String get deckPresentEnd => 'انتهى العرض. انقر للخروج.';

  @override
  String get deckNoColor => 'بلا';

  @override
  String get deckDirAuto => 'تلقائي';

  @override
  String get deckDirRtl => 'من اليمين لليسار';

  @override
  String get deckDirLtr => 'من اليسار لليمين';

  @override
  String get deckEditText => 'تعديل النص';

  @override
  String deckSlideOf(int n, int total) {
    return 'الشريحة $n من $total';
  }

  @override
  String deckSlides(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count شريحة',
      many: '$count شريحة',
      few: '$count شرائح',
      two: 'شريحتان',
      one: 'شريحة واحدة',
      zero: 'لا شرائح',
    );
    return '$_temp0';
  }

  @override
  String get toolPresentationsDesc =>
      'شرائح 16:9 أو 4:3 بنسق موحّد، وتصدير PDF و PowerPoint';

  @override
  String get libraryCreate => 'إنشاء';

  @override
  String get toolNotebooks => 'دفاتر الملاحظات';

  @override
  String get toolNotebooksDesc =>
      'أقسام ملوّنة وصفحات على ورق مسطّر أو مربعات أو نقط';

  @override
  String get newNotebook => 'دفتر جديد';

  @override
  String get untitledNotebook => 'دفتر بلا عنوان';

  @override
  String get notebooksEmpty =>
      'لا توجد دفاتر بعد. أنشئ دفترًا لتدوين ملاحظاتك.';

  @override
  String get deleteNotebookConfirm => 'حذف هذا الدفتر وكل صفحاته؟';

  @override
  String get notebookColor => 'اللون';

  @override
  String get newSection => 'قسم جديد';

  @override
  String get untitledSection => 'قسم بلا عنوان';

  @override
  String get deleteSectionConfirm => 'حذف هذا القسم وكل صفحاته؟';

  @override
  String get newPage => 'صفحة جديدة';

  @override
  String get newSubpage => 'صفحة فرعية';

  @override
  String get untitledPage => 'صفحة بلا عنوان';

  @override
  String get pageMakeSub => 'جعلها صفحة فرعية';

  @override
  String get pagePromote => 'جعلها صفحة رئيسية';

  @override
  String get deletePageConfirm => 'حذف هذه الصفحة وصفحاتها الفرعية؟';

  @override
  String get sectionEmpty => 'لا توجد صفحات في هذا القسم.';

  @override
  String get paperStyle => 'نمط الورق';

  @override
  String get paperBlank => 'فارغ';

  @override
  String get paperRuled => 'مسطّر';

  @override
  String get paperGrid => 'مربعات';

  @override
  String get paperDots => 'نقط';

  @override
  String get spacingWide => 'عريض';

  @override
  String get spacingCollege => 'متوسط';

  @override
  String get spacingNarrow => 'ضيّق';

  @override
  String get spacing5mm => '5 مم';

  @override
  String get spacingQuarterIn => '¼ بوصة';

  @override
  String get marginLine => 'خط الهامش';

  @override
  String get noteTitleHint => 'العنوان';

  @override
  String get noteBodyHint => 'اكتب هنا…';

  @override
  String get pageDirection => 'اتجاه الصفحة';

  @override
  String noteSheets(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ورقة',
      few: '$count أوراق',
      two: 'ورقتان',
      one: 'ورقة واحدة',
    );
    return '$_temp0';
  }

  @override
  String noteSheetN(int n) {
    return 'الورقة $n';
  }

  @override
  String get sectionOptions => 'خيارات القسم';

  @override
  String get tagTodo => 'مربع مهمة';

  @override
  String get tagImportant => 'مهم';

  @override
  String get tagQuestion => 'سؤال';

  @override
  String get tagLater => 'تذكير لاحق';

  @override
  String get tagClear => 'إزالة العلامات';

  @override
  String get tasksTitle => 'المهام والعلامات';

  @override
  String get tasksOpen => 'مفتوحة';

  @override
  String get tasksDone => 'مكتملة';

  @override
  String get tasksAll => 'الكل';

  @override
  String get tasksAllTags => 'كل العلامات';

  @override
  String get tasksAllNotebooks => 'كل الدفاتر';

  @override
  String get tasksAllSections => 'كل الأقسام';

  @override
  String get tasksEmpty => 'لا توجد مهام أو علامات مطابقة.';

  @override
  String get tasksMarkDone => 'تم الإنجاز';

  @override
  String get tasksEmptyParagraph => '(فقرة فارغة)';

  @override
  String get tasksOpenPage => 'فتح الصفحة';

  @override
  String tasksSummary(int open, int done) {
    return '$open مفتوحة · $done مكتملة';
  }

  @override
  String get noteToolType => 'كتابة';

  @override
  String get noteToolPen => 'قلم';

  @override
  String get noteToolHighlighter => 'قلم تمييز';

  @override
  String get noteToolLasso => 'تحديد حر';

  @override
  String get noteInsert => 'إدراج';

  @override
  String get noteInsertPdf => 'ملف PDF للكتابة عليه';

  @override
  String get noteInsertImage => 'صورة';

  @override
  String get noteInsertPdfFailed =>
      'تعذّر فتح الملف. إن كان محمياً بكلمة مرور فافتح قفله أولاً من المكتبة.';

  @override
  String get noteInsertFailed => 'تعذّر إدراج الملف.';

  @override
  String get noteRemovePdf => 'إزالة الملف المدرج';

  @override
  String noteRemovePdfConfirm(String name) {
    return 'ستُزال صفحات «$name» من الصفحة مع كل ما كُتب عليها. يمكنك التراجع عن ذلك.';
  }

  @override
  String notePdfPageN(String name, int n) {
    return '$name — صفحة $n';
  }

  @override
  String get noteEditTable => 'تحرير الجدول';

  @override
  String noteSelectionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count عنصراً محدّداً',
      few: '$count عناصر محدّدة',
      two: 'عنصران محدّدان',
      one: 'عنصر واحد محدّد',
    );
    return '$_temp0';
  }

  @override
  String get noteLassoHint => 'ارسم حول ما تريد تحديده، أو انقر عليه.';

  @override
  String get noteTwoFingers => 'اسحب بإصبعين للتمرير.';

  @override
  String get noteClearSelection => 'إلغاء التحديد';

  @override
  String get exportWordDocx => 'تصدير إلى Word';

  @override
  String get noteDocxNotConverted =>
      'لا يظهر في Word (صدّر الصفحة إلى PDF لرؤيته):';

  @override
  String noteDocxInk(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n ضربة بالقلم أو التمييز',
      few: '$n ضربات بالقلم أو التمييز',
      two: 'ضربتان بالقلم أو التمييز',
      one: 'ضربة واحدة بالقلم أو التمييز',
    );
    return '$_temp0';
  }

  @override
  String noteDocxPdf(String name, int pages) {
    return 'ملف PDF المُدرج «$name» ($pages ص) وما كُتب عليه';
  }

  @override
  String noteDocxTurned(int n) {
    return '$n صورة أو جدول مُدار وُضع معتدلاً';
  }

  @override
  String get officeTooLarge =>
      'الملف أكبر من الحد المسموح للاستيراد (100 ميجابايت)، أو أن محتواه المضغوط يتمدد إلى حجم غير معقول.';

  @override
  String get incomingTooLarge =>
      'هذا الملف أكبر من 1 جيجابايت، ولا يمكن فتحه في التطبيق.';

  @override
  String get incomingBlocked =>
      'تعذّر فتح هذا الملف: التطبيق يفتح فقط الملفات التي ترسلها التطبيقات الأخرى بشكل آمن.';

  @override
  String get linkBlocked =>
      'لا يُفتح هذا الرابط: يُسمح فقط بروابط الويب (https) والبريد والهاتف.';

  @override
  String get linkInsecureTitle => 'رابط غير مشفّر';

  @override
  String linkInsecureBody(String url) {
    return 'هذا الرابط يستخدم http بدون تشفير:\n$url\n\nهل تريد فتحه في المتصفح؟';
  }
}
