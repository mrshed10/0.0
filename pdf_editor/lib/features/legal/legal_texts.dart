/// Full legal texts shown in the app (Arabic and English). Keep them in sync
/// with docs/privacy-policy.html and docs/terms.html.
library;

/// Bumped when the terms change in a way users must accept again.
const kConsentVersion = 1;

/// Effective date of the current texts.
const kLegalDateAr = '21 ديسمبر 2026';
const kLegalDateEn = 'December 21, 2026';

typedef LegalSection = (String heading, String body);

enum LegalDoc { terms, privacy }

List<LegalSection> legalSections(LegalDoc doc, {required bool arabic}) => switch ((doc, arabic)) {
  (LegalDoc.terms, true) => termsAr,
  (LegalDoc.terms, false) => termsEn,
  (LegalDoc.privacy, true) => privacyAr,
  (LegalDoc.privacy, false) => privacyEn,
};

// ---------------------------------------------------------------- Terms (AR)

const termsAr = <LegalSection>[
  (
    'مقدمة وقبول الشروط',
    'تطبيق «المحرّر العربي للـ PDF» من تطوير مرشد الصالحي (ويُشار إليه فيما يلي بـ«التطبيق» و«المطوّر»). '
        'باستخدامك التطبيق فإنك تقرّ بأنك قرأت شروط الاستخدام وإخلاء المسؤولية هذه وفهمتها ووافقت عليها. '
        'إذا لم توافق على أي بند منها فيُرجى عدم استخدام التطبيق وحذفه من جهازك.',
  ),
  (
    '1. طبيعة التطبيق: أداة محلية',
    'التطبيق أداة لتحرير ملفات PDF وإنشاء المستندات تعمل بالكامل على جهازك. لا يتطلب إنشاء حساب أو تسجيل دخول، '
        'ولا يحتوي على خوادم خاصة بالمطوّر، ولا يستخدم أي ذكاء اصطناعي توليدي. جميع الملفات التي تفتحها أو تنشئها '
        'تبقى على جهازك، ولا تخرج منه إلا إذا اخترت أنت مشاركتها أو حفظها في مكان آخر.',
  ),
  (
    '2. مسؤولية المستخدم',
    'أنت وحدك المسؤول مسؤولية كاملة عن:\n'
        '• محتوى الملفات التي تفتحها أو تعدّلها أو تنشئها أو توقّعها أو تشاركها باستخدام التطبيق.\n'
        '• التأكد من أنك تملك الحق القانوني في تعديل كل ملف أو توقيعه أو فك حمايته أو تحويله.\n'
        '• صحة البيانات التي تُدخلها في القوالب (الفواتير، العقود، الشهادات، السير الذاتية، أوراق العمل وغيرها) ومطابقتها للواقع.\n'
        '• الالتزام بالأنظمة والقوانين المعمول بها في بلدك وأي بلد تستخدم فيه المستندات الناتجة.',
  ),
  (
    '3. الاستخدامات المحظورة',
    'يُحظر حظراً تاماً استخدام التطبيق في أي مما يلي:\n'
        '• التزوير بجميع أشكاله، بما في ذلك تزوير المستندات الرسمية أو الشهادات أو الأختام أو التواقيع أو الفواتير أو العقود أو الوثائق الأكاديمية.\n'
        '• انتحال شخصية أي فرد أو جهة، أو توقيع مستند نيابة عن غيرك دون تفويض صريح.\n'
        '• انتهاك حقوق الغير، ومنها حقوق الملكية الفكرية وحقوق النشر والعلامات التجارية والخصوصية.\n'
        '• فك حماية ملفات لا تملك الحق في الوصول إليها، أو محاولة تجاوز أي حماية تقنية دون إذن صاحبها.\n'
        '• الاحتيال أو الغش الأكاديمي أو تضليل أي جهة أو أي غرض آخر غير مشروع.\n'
        'القوالب المضمّنة (مثل شهادات الشكر والفواتير والعقود) نماذج تصميم عامة للاستخدام المشروع فقط، '
        'ولا تمثّل أي جهة رسمية، ولا تمنح المستند الناتج أي صفة رسمية.',
  ),
  (
    '4. كلمات المرور وأداة فك القفل',
    'أداة «فك قفل PDF» تعمل حصرياً عند إدخالك كلمة المرور الصحيحة للملف، وغرضها إزالة كلمة مرور تعرفها أصلاً من ملف تملكه. '
        'التطبيق لا يتضمن ولا يدعم أي وسيلة لكسر كلمات المرور أو تخمينها أو تجاوزها.',
  ),
  (
    '5. الخدمات الخارجية الاختيارية',
    '• حزم لغات التعرّف الضوئي على النص (OCR): عند أول استخدام للأداة وبطلب منك، يُنزّل التطبيق ملفات بيانات اللغة '
        'العامة من مشروع Tesseract مفتوح المصدر عبر موقع GitHub، ويتحقق من سلامتها، ثم يعمل بعدها دون إنترنت.\n'
        '• التخزين السحابي: إن اخترت استيراد ملف من Google Drive أو Dropbox أو غيرهما، أو حفظه فيها، فإن ذلك يتم عبر منتقي الملفات '
        'في نظام أندرويد وتطبيقات تلك الخدمات المثبتة على جهازك، ويخضع لشروطها وسياسات خصوصيتها. لا يتصل التطبيق بهذه الخدمات مباشرة '
        'ولا يطّلع على بيانات حسابك فيها.',
  ),
  (
    '6. إخلاء المسؤولية عن الضمانات',
    'يُقدَّم التطبيق «كما هو» و«حسب توفره» دون أي ضمانات صريحة أو ضمنية، بما في ذلك ضمانات الملاءمة لغرض معيّن أو خلوّه من الأخطاء. '
        'نتائج التعرّف الضوئي على النص وتحويل ملفات الأوفيس وتصدير النصوص والضغط تقريبية وقد تختلف عن الأصل، '
        'وعليك مراجعة كل مستند ناتج قبل الاعتماد عليه أو إرساله. ننصحك بالاحتفاظ بنسخة من ملفاتك الأصلية دائماً.',
  ),
  (
    '7. حدود المسؤولية',
    'إلى أقصى حد يسمح به القانون، لا يتحمّل المطوّر أي مسؤولية عن أي أضرار مباشرة أو غير مباشرة أو عرضية أو تبعية، '
        'ومنها فقدان البيانات أو الملفات أو الأرباح، أو أي مطالبات قانونية ناتجة عن استخدامك التطبيق أو المستندات التي تنشئها به، '
        'أو عن إساءة استخدامه من قبلك أو من قبل غيرك.',
  ),
  (
    '8. الملكية الفكرية والتراخيص',
    'التطبيق وتصميمه وقوالبه ملك للمطوّر. المستندات التي تنشئها أنت ملكك. يستخدم التطبيق مكتبات وخطوطاً مفتوحة المصدر '
        'تُعرض تراخيصها كاملة في صفحة «حول التطبيق» ← «التراخيص».',
  ),
  (
    '9. التعديلات على الشروط',
    'قد نحدّث هذه الشروط عند إصدار نسخ جديدة من التطبيق. عند حدوث تغيير جوهري سيُطلب منك الموافقة على الشروط المحدّثة. '
        'استمرارك في استخدام التطبيق بعد التحديث يعني موافقتك عليه.',
  ),
  (
    '10. التواصل',
    'للاستفسارات أو البلاغات يمكنك التواصل مع المطوّر عبر وسيلة التواصل المذكورة في صفحة التطبيق على متجر Google Play.',
  ),
];

// ---------------------------------------------------------------- Terms (EN)

const termsEn = <LegalSection>[
  (
    'Introduction and acceptance',
    '“Arabic PDF Editor” is developed by Murshed Al-Salehi (“the app” and “the developer”). By using the app you confirm '
        'that you have read, understood and accepted these Terms of Use and Disclaimer. If you do not agree with any part '
        'of them, please do not use the app and remove it from your device.',
  ),
  (
    '1. A local tool',
    'The app is a tool for editing PDF files and creating documents that runs entirely on your device. It requires no '
        'account or sign-in, has no developer servers and uses no generative AI. Every file you open or create stays on '
        'your device and leaves it only when you choose to share it or save it elsewhere.',
  ),
  (
    '2. Your responsibility',
    'You alone are fully responsible for:\n'
        '• the content of the files you open, edit, create, sign or share with the app;\n'
        '• making sure you have the legal right to edit, sign, unlock or convert each file;\n'
        '• the accuracy of the information you enter in templates (invoices, contracts, certificates, CVs, worksheets and others);\n'
        '• complying with the laws and regulations that apply in your country and wherever the resulting documents are used.',
  ),
  (
    '3. Prohibited use',
    'You must not use the app for any of the following:\n'
        '• forgery of any kind, including forging official documents, certificates, seals, signatures, invoices, contracts or academic records;\n'
        '• impersonating any person or organization, or signing a document on someone else’s behalf without explicit authorization;\n'
        '• infringing the rights of others, including intellectual property, copyright, trademarks and privacy;\n'
        '• removing protection from files you are not entitled to access, or trying to bypass any technical protection without its owner’s permission;\n'
        '• fraud, academic dishonesty, misleading anyone, or any other unlawful purpose.\n'
        'The built-in templates (such as certificates of appreciation, invoices and contracts) are generic designs for '
        'legitimate use only. They do not represent any official body and do not give the resulting document any official status.',
  ),
  (
    '4. Passwords and the unlock tool',
    'The “Unlock PDF” tool works only when you enter the file’s correct password. Its purpose is to remove a password '
        'you already know from a file you own. The app contains and supports no way to crack, guess or bypass passwords.',
  ),
  (
    '5. Optional external services',
    '• OCR language packs: the first time you use text recognition, and only when you ask, the app downloads the public '
        'language data of the open-source Tesseract project from GitHub, verifies its integrity and then works offline.\n'
        '• Cloud storage: if you choose to import a file from, or save a file to, Google Drive, Dropbox or a similar service, '
        'this happens through Android’s file picker and that service’s app installed on your device, under its own terms '
        'and privacy policy. The app does not connect to these services itself and never sees your account details.',
  ),
  (
    '6. Disclaimer of warranties',
    'The app is provided “as is” and “as available”, without warranties of any kind, express or implied, including '
        'fitness for a particular purpose or freedom from errors. Results of text recognition, Office conversion, text '
        'export and compression are approximate and may differ from the original; review every resulting document before '
        'relying on it or sending it. Always keep a copy of your original files.',
  ),
  (
    '7. Limitation of liability',
    'To the maximum extent permitted by law, the developer is not liable for any direct, indirect, incidental or '
        'consequential damages, including loss of data, files or profits, or any legal claims arising from your use of the '
        'app or of documents you create with it, or from its misuse by you or anyone else.',
  ),
  (
    '8. Intellectual property and licenses',
    'The app, its design and its templates belong to the developer. Documents you create are yours. The app uses '
        'open-source libraries and fonts whose full licenses are listed under About → Licenses.',
  ),
  (
    '9. Changes to these terms',
    'These terms may be updated with new versions of the app. After a material change you will be asked to accept the '
        'updated terms. Continuing to use the app after an update means you accept it.',
  ),
  (
    '10. Contact',
    'For questions or reports, contact the developer through the contact details on the app’s Google Play page.',
  ),
];

// -------------------------------------------------------------- Privacy (AR)

const privacyAr = <LegalSection>[
  (
    'الخلاصة',
    'لا يجمع التطبيق أي بيانات شخصية، ولا يرفع ملفاتك أو مستنداتك إلى أي خادم، ولا يحتوي على إعلانات أو أدوات تحليل '
        'أو تتبّع، ولا يتطلب أي حساب. كل المعالجة تتم على جهازك.',
  ),
  (
    '1. البيانات التي يعالجها التطبيق',
    'يعالج التطبيق على جهازك فقط: ملفات PDF والصور وملفات الأوفيس التي تختارها، والمستندات والسير الذاتية ومشاريع التحرير التي تنشئها، '
        'والتواقيع والخطوط التي تضيفها، وإعداداتك (اللغة والمظهر والخط الافتراضي وموافقتك على الشروط). '
        'تُحفظ هذه البيانات في التخزين الخاص بالتطبيق على جهازك، ولا يستطيع المطوّر ولا أي طرف آخر الوصول إليها، '
        'وتُحذف عند حذف التطبيق أو مسح بياناته.',
  ),
  (
    '2. ما لا نجمعه',
    'لا نجمع ولا نرسل: ملفاتك أو محتواها، أو اسمك أو بريدك أو رقم هاتفك، أو موقعك، أو جهات اتصالك، أو معرّفات الجهاز أو الإعلانات، '
        'أو سجلات الاستخدام أو الأعطال. لا يتضمن التطبيق أي مكتبة إعلانات أو تحليلات أو تتبّع من أي طرف ثالث.',
  ),
  (
    '3. الاتصال بالإنترنت',
    'لا يتصل التطبيق بالإنترنت إلا في الحالات التالية، وكلها بطلب صريح منك:\n'
        '• تنزيل حزم لغات التعرّف الضوئي على النص (العربية والإنجليزية) من مستودع مشروع Tesseract العام على GitHub عند أول استخدام لأداة OCR. '
        'يمكنك بدلاً من ذلك استيراد ملفات اللغة يدوياً دون أي اتصال.\n'
        '• تنزيل خط من رابط https تُدخله أنت بنفسك في شاشة الخطوط.\n'
        '• تنزيل قالب سيرة ذاتية أو قالب تصميم من رابط https تُدخله أنت بنفسك؛ يُنزَّل ذلك الملف وحده ويُحفظ على جهازك.\n'
        'لا يُرسل في هذه الطلبات أي ملف أو بيانات خاصة بك؛ وكما في أي اتصال بالإنترنت، قد يرى الخادم المعني عنوان IP الخاص بجهازك وفق سياسته. '
        'وإذا فتحت رابطاً خارجياً من داخل التطبيق (مثل مواقع الخطوط المجانية) فسيُفتح في متصفحك.',
  ),
  (
    '4. التخزين السحابي الاختياري',
    'عند اختيارك استيراد ملف من Google Drive أو Dropbox أو غيرهما، أو حفظ ملف أو نسخة احتياطية فيها، يتم النقل عبر منتقي الملفات '
        'في نظام أندرويد وتطبيق الخدمة المثبت على جهازك. لا يحصل التطبيق على اسم المستخدم أو كلمة المرور أو أي بيانات من حسابك، '
        'ولا يرسل شيئاً إلا الملف الذي تختاره أنت إلى الوجهة التي تحددها أنت. تخضع الملفات المحفوظة هناك لسياسة خصوصية تلك الخدمة.',
  ),
  (
    '5. المشاركة والطباعة',
    'لا تتم مشاركة أي ملف إلا عندما تضغط أنت على «مشاركة» أو «طباعة» أو «حفظ في الجهاز» وتختار التطبيق أو الوجهة بنفسك.',
  ),
  (
    '6. الأذونات',
    '• الإنترنت: لتنزيل حزم لغات OCR، أو خط أو قالب من رابط تُدخله، وفقط عند طلبك.\n'
        '• الوصول إلى الملفات والصور والكاميرا: يتم عبر منتقيات النظام في أندرويد، وفقط للملف أو الصورة التي تختارها في كل مرة.',
  ),
  (
    '7. الأطفال',
    'لا يجمع التطبيق أي بيانات من أي مستخدم، بمن في ذلك الأطفال. يمكن للطلاب استخدام القوالب التعليمية دون مشاركة أي معلومات.',
  ),
  (
    '8. الأمان والتحكم في بياناتك',
    'بياناتك محفوظة في المساحة الخاصة بالتطبيق التي يحميها نظام أندرويد. أنت تتحكم فيها بالكامل: يمكنك حذف أي ملف من داخل التطبيق، '
        'أو حذف جميع البيانات بمسح بيانات التطبيق أو حذفه. ملفات النسخ الاحتياطي التي تنشئها تبقى في المكان الذي تختاره وتحت تصرفك.',
  ),
  (
    '9. التغييرات على هذه السياسة',
    'إذا تغيّرت هذه السياسة فسننشر النسخة المحدّثة داخل التطبيق وعلى صفحة سياسة الخصوصية، مع تاريخ السريان الجديد.',
  ),
  (
    '10. التواصل',
    'المطوّر: مرشد الصالحي. للاستفسارات تواصل عبر وسيلة التواصل المذكورة في صفحة التطبيق على متجر Google Play.',
  ),
];

// -------------------------------------------------------------- Privacy (EN)

const privacyEn = <LegalSection>[
  (
    'Summary',
    'The app collects no personal data, does not upload your files or documents to any server, contains no ads, '
        'analytics or tracking, and requires no account. All processing happens on your device.',
  ),
  (
    '1. Data the app processes',
    'On your device only, the app processes: the PDF, image and Office files you choose; the documents, CVs and edit '
        'projects you create; the signatures and fonts you add; and your settings (language, theme, default font and your '
        'acceptance of the terms). This data is kept in the app’s private storage on your device. Neither the developer nor '
        'anyone else can access it, and it is deleted when you uninstall the app or clear its data.',
  ),
  (
    '2. What we do not collect',
    'We do not collect or transmit your files or their content, your name, email or phone number, your location, your '
        'contacts, device or advertising identifiers, or usage and crash logs. The app contains no third-party advertising, '
        'analytics or tracking library.',
  ),
  (
    '3. Internet use',
    'The app connects to the internet only in the following cases, all at your explicit request:\n'
        '• downloading the OCR language packs (Arabic and English) from the public Tesseract project repository on GitHub the '
        'first time you use text recognition. You can instead import the language files manually without any connection;\n'
        '• downloading a font from an https link that you enter yourself on the Fonts screen;\n'
        '• downloading a CV template or design template from an https link that you enter yourself; only that file is '
        'downloaded and it is saved on your device.\n'
        'No file or personal data of yours is sent in these requests; as with any internet connection, the server involved can '
        'see your device’s IP address under its own policy. If you open an external link from the app (such as free font '
        'websites), it opens in your browser.',
  ),
  (
    '4. Optional cloud storage',
    'When you choose to import a file from, or save a file or backup to, Google Drive, Dropbox or a similar service, the '
        'transfer happens through Android’s file picker and that service’s app installed on your device. The app never '
        'receives your user name, password or any account data, and sends nothing except the file you pick to the '
        'destination you choose. Files stored there are subject to that service’s privacy policy.',
  ),
  (
    '5. Sharing and printing',
    'No file is shared unless you tap “Share”, “Print” or “Save to device” and choose the app or destination yourself.',
  ),
  (
    '6. Permissions',
    '• Internet: only to download the OCR language packs, or a font or template from a link you enter, when you ask.\n'
        '• Files, photos and camera: accessed through Android’s system pickers, and only for the file or picture you choose each time.',
  ),
  (
    '7. Children',
    'The app collects no data from any user, including children. Students can use the education templates without sharing any information.',
  ),
  (
    '8. Security and control',
    'Your data is kept in the app’s private storage, protected by Android. You are in full control: delete any file '
        'inside the app, or delete everything by clearing the app’s data or uninstalling it. Backup files you create stay '
        'wherever you choose to keep them.',
  ),
  (
    '9. Changes to this policy',
    'If this policy changes, the updated version will be published in the app and on the privacy policy page, with the new effective date.',
  ),
  (
    '10. Contact',
    'Developer: Murshed Al-Salehi. For questions, use the contact details on the app’s Google Play page.',
  ),
];
