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
  String get libraryEmptyBody => 'افتح ملف PDF للبدء. ستظهر الملفات التي تفتحها هنا مع غلافها.';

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
  String get toolPageNumbersDesc => 'إضافة أرقام مع التحكم بالمكان والحجم والخط';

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
  String get toolOcr => 'التعرف الضوئي على النصوص OCR';

  @override
  String get toolCv => 'صانع السيرة الذاتية ATS';

  @override
  String get toolOffice => 'وورد / إكسل / باوربوينت';

  @override
  String get toolCloud => 'المزامنة السحابية';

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
  String get numberFormat => 'الصيغة';

  @override
  String get arabicDigits => 'أرقام هندية (١٢٣)';

  @override
  String get skipFirstPage => 'تخطي الصفحة الأولى';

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
  String get fontsLicenseNote => 'تأكد من امتلاكك حق استخدام وتضمين أي خط تستورده.';

  @override
  String get fontsOtfNote => 'خطوط OTF تعمل عبر المحرك الأصلي؛ يُنصح بـ TTF لأفضل توافق.';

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
  String get aboutPrivacy => 'الخصوصية: ملفاتك لا تغادر جهازك. لا حسابات ولا تتبّع.';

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
  String get savedColorsEmpty => 'احفظ الألوان التي تستخدمها كثيراً. اضغط مطولاً على لون محفوظ لحذفه.';

  @override
  String get customColor => 'لون مخصّص';

  @override
  String get toolCategoryCreate => 'إنشاء';

  @override
  String get toolCreateDocument => 'إنشاء مستند';

  @override
  String get toolCreateDocumentDesc => 'اكتب مستنداً بمقاس A4 بالعربية أو الإنجليزية وصدّره PDF';

  @override
  String get newDocument => 'مستند جديد';

  @override
  String get untitledDocument => 'مستند بلا عنوان';

  @override
  String get documentsEmpty => 'لا توجد مستندات بعد. أنشئ مستنداً لكتابة خطاب أو تقرير أو سيرة ذاتية وتصديره PDF.';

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
  String get layersHint => 'تبقى التعديلات منفصلة عن ملف PDF حتى تحفظ. اسحب لإعادة ترتيب الطبقات.';

  @override
  String get editsRestored => 'تمت استعادة تعديلاتك السابقة';

  @override
  String get discardEdits => 'تجاهل كل التعديلات';

  @override
  String get discardEditsConfirm => 'هل تريد حذف كل الطبقات والتعديلات لهذا الملف؟ لن يتغير ملف PDF نفسه.';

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
  String get organizeHint2 => 'اضغط للتحديد. اضغط مطولاً واسحب للنقل؛ الصفحات المحددة تنتقل معاً.';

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
  String get letterSpacingHint => 'التباعد الكبير بين الحروف قد يفصل الحروف العربية المتصلة.';

  @override
  String get shadow => 'الظل';

  @override
  String get shadowOffset => 'إزاحة الظل';

  @override
  String get brushPressure => 'فرشاة حسب الضغط';

  @override
  String get brushPressureHint => 'تتغير السماكة حسب ضغط القلم، أو سرعة الرسم بالإصبع.';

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
  String get blankCanvasHint => 'ابدأ التصميم من الصفر على صفحة فارغة بأي مقاس.';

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
  String get exportPdfPrintDesc => 'جودة كاملة مع الحفاظ على النصوص والرسوم المتجهة.';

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
}
