import 'cv_model.dart';

/// Guide content per sector. It is fixed sample text (no text generation):
/// it only shows what each section is for, and the user overwrites or
/// clears it.
class _Sample {
  const _Sample({
    required this.title,
    required this.objective,
    required this.jobs,
    required this.degree,
    required this.project,
    required this.skills,
    required this.cert,
    required this.achievements,
  });

  /// [ar, en] pairs.
  final List<String> title;
  final List<String> objective;

  /// Two jobs: [title, org, details] per language.
  final List<List<String>> jobs;
  final List<String> degree;
  final List<String> project;
  final List<String> skills;
  final List<String> cert;
  final List<String> achievements;
}

const _samples = <CvSector, _Sample>{
  CvSector.tech: _Sample(
    title: ['مطوّر تطبيقات', 'Software Developer'],
    objective: [
      'مطوّر برمجيات بخبرة 4 سنوات في بناء تطبيقات الويب والجوال. أسعى للانضمام إلى فريق تقني يقدّر جودة الكود وتجربة المستخدم.',
      'Software developer with 4 years of experience building web and mobile apps. Looking to join a team that values clean code and great user experience.',
    ],
    jobs: [
      [
        'مطوّر تطبيقات جوال',
        'اسم الشركة',
        'طوّرت تطبيقاً يستخدمه 50 ألف مستخدم\nحسّنت سرعة التحميل بنسبة 30%\nعملت ضمن فريق Agile من 6 أعضاء',
      ],
      ['مطوّر ويب', 'اسم الشركة', 'بنيت واجهات برمجية REST\nكتبت اختبارات آلية'],
      [
        'Mobile Developer',
        'Company name',
        'Built an app used by 50,000 users\nCut load time by 30%\nWorked in a 6-person Agile team',
      ],
      ['Web Developer', 'Company name', 'Built REST APIs\nWrote automated tests'],
    ],
    degree: ['بكالوريوس علوم الحاسب', 'B.Sc. Computer Science'],
    project: ['تطبيق لإدارة المهام — Flutter وقاعدة بيانات محلية', 'Task manager app — Flutter with a local database'],
    skills: [
      'لغات البرمجة: Dart، Kotlin، JavaScript\nأطر العمل: Flutter، React\nأدوات: Git، Docker، SQL',
      'Languages: Dart, Kotlin, JavaScript\nFrameworks: Flutter, React\nTools: Git, Docker, SQL',
    ],
    cert: ['شهادة مطوّر سحابي', 'Cloud Developer Certificate'],
    achievements: ['المركز الأول في هاكاثون محلي', 'First place in a local hackathon'],
  ),
  CvSector.engineering: _Sample(
    title: ['مهندس مدني', 'Civil Engineer'],
    objective: [
      'مهندس مدني بخبرة في الإشراف على مشاريع البنية التحتية وإدارة المواقع، أركّز على السلامة والجودة والالتزام بالجدول الزمني.',
      'Civil engineer experienced in supervising infrastructure projects and site management, focused on safety, quality and schedules.',
    ],
    jobs: [
      [
        'مهندس موقع',
        'اسم الشركة',
        'أشرفت على تنفيذ مشروع بقيمة 20 مليون\nأدرت فريقاً من 25 فنياً\nخفّضت الهدر في المواد بنسبة 12%',
      ],
      ['مهندس تصميم', 'اسم المكتب الهندسي', 'أعددت المخططات الإنشائية\nراجعت الكميات والمواصفات'],
      [
        'Site Engineer',
        'Company name',
        'Supervised a 20M project\nLed a team of 25 technicians\nReduced material waste by 12%',
      ],
      ['Design Engineer', 'Consultancy name', 'Prepared structural drawings\nReviewed quantities and specifications'],
    ],
    degree: ['بكالوريوس الهندسة المدنية', 'B.Sc. Civil Engineering'],
    project: ['تصميم جسر مشاة — مشروع التخرج', 'Pedestrian bridge design — graduation project'],
    skills: [
      'البرامج: AutoCAD، Revit، Primavera\nالإدارة: تخطيط المشاريع، ضبط الجودة\nالسلامة: معايير السلامة المهنية',
      'Software: AutoCAD, Revit, Primavera\nManagement: project planning, quality control\nSafety: occupational safety standards',
    ],
    cert: ['شهادة إدارة المشاريع الاحترافية', 'Project Management Professional'],
    achievements: ['تسليم المشروع قبل موعده بشهر', 'Delivered a project one month early'],
  ),
  CvSector.management: _Sample(
    title: ['مدير عمليات', 'Operations Manager'],
    objective: [
      'قائد إداري بخبرة 8 سنوات في تطوير العمليات وقيادة الفرق وتحقيق الأهداف التشغيلية والمالية.',
      'Manager with 8 years of experience improving operations, leading teams and meeting operational and financial goals.',
    ],
    jobs: [
      [
        'مدير عمليات',
        'اسم الشركة',
        'قدت فريقاً من 40 موظفاً\nخفّضت التكاليف التشغيلية 15%\nأطلقت نظاماً جديداً لمؤشرات الأداء',
      ],
      ['مشرف إداري', 'اسم الشركة', 'نظّمت سير العمل اليومي\nدرّبت الموظفين الجدد'],
      ['Operations Manager', 'Company name', 'Led a team of 40\nCut operating costs by 15%\nLaunched a new KPI system'],
      ['Administrative Supervisor', 'Company name', 'Organized daily workflow\nTrained new staff'],
    ],
    degree: ['ماجستير إدارة الأعمال', 'MBA'],
    project: ['مشروع إعادة هيكلة الإدارة', 'Department restructuring project'],
    skills: [
      'القيادة وبناء الفرق\nالتخطيط الاستراتيجي\nإدارة الميزانيات\nتحليل البيانات',
      'Leadership and team building\nStrategic planning\nBudget management\nData analysis',
    ],
    cert: ['شهادة Six Sigma — الحزام الأخضر', 'Six Sigma Green Belt'],
    achievements: ['جائزة أفضل قسم لعام 2024', 'Best Department Award 2024'],
  ),
  CvSector.finance: _Sample(
    title: ['محاسب', 'Accountant'],
    objective: [
      'محاسب دقيق بخبرة في إعداد القوائم المالية والتسويات البنكية والالتزام بالمعايير المحاسبية.',
      'Detail-oriented accountant experienced in financial statements, bank reconciliations and accounting standards.',
    ],
    jobs: [
      [
        'محاسب أول',
        'اسم الشركة',
        'أعددت القوائم المالية الشهرية\nأدرت الحسابات الدائنة والمدينة\nشاركت في المراجعة السنوية',
      ],
      ['محاسب', 'اسم الشركة', 'أنجزت التسويات البنكية\nأدخلت القيود اليومية'],
      [
        'Senior Accountant',
        'Company name',
        'Prepared monthly financial statements\nManaged payables and receivables\nSupported the annual audit',
      ],
      ['Accountant', 'Company name', 'Completed bank reconciliations\nRecorded daily entries'],
    ],
    degree: ['بكالوريوس المحاسبة', 'B.Sc. Accounting'],
    project: ['أتمتة تقارير المصروفات', 'Expense report automation'],
    skills: [
      'المعايير الدولية IFRS\nبرامج: Excel، SAP، QuickBooks\nإعداد الموازنات\nالتحليل المالي',
      'IFRS standards\nSoftware: Excel, SAP, QuickBooks\nBudgeting\nFinancial analysis',
    ],
    cert: ['محاسب إداري معتمد', 'Certified Management Accountant'],
    achievements: ['اكتشاف أخطاء وفّرت 200 ألف', 'Found errors that saved 200K'],
  ),
  CvSector.health: _Sample(
    title: ['ممرض/ة', 'Registered Nurse'],
    objective: [
      'ممرض/ة بخبرة في الرعاية السريرية ورعاية المرضى، ملتزم/ة بالسلامة والتعاطف والعمل ضمن الفريق الطبي.',
      'Registered nurse experienced in clinical and patient care, committed to safety, compassion and teamwork.',
    ],
    jobs: [
      [
        'ممرض/ة',
        'اسم المستشفى',
        'قدّمت الرعاية لـ 20 مريضاً يومياً\nتابعت العلامات الحيوية وأعطيت الأدوية\nثقّفت المرضى وذويهم',
      ],
      ['ممرض/ة متدرّب/ة', 'اسم المستشفى', 'عملت في أقسام الطوارئ والباطنة'],
      [
        'Staff Nurse',
        'Hospital name',
        'Cared for 20 patients per shift\nMonitored vital signs and gave medication\nEducated patients and families',
      ],
      ['Nursing Intern', 'Hospital name', 'Rotated through emergency and internal medicine'],
    ],
    degree: ['بكالوريوس التمريض', 'B.Sc. Nursing'],
    project: ['مبادرة للتوعية بالأمراض المزمنة', 'Chronic disease awareness initiative'],
    skills: [
      'الإنعاش القلبي الرئوي\nمكافحة العدوى\nالسجلات الطبية الإلكترونية\nالتواصل مع المرضى',
      'CPR / BLS\nInfection control\nElectronic health records\nPatient communication',
    ],
    cert: ['شهادة دعم الحياة الأساسي BLS', 'Basic Life Support (BLS)'],
    achievements: ['تكريم الممرض/ة المثالي/ة', 'Nurse of the Month award'],
  ),
  CvSector.education: _Sample(
    title: ['معلّم/ة', 'Teacher'],
    objective: [
      'معلّم/ة شغوف/ة بخبرة في التدريس وتصميم الأنشطة التفاعلية التي ترفع تحصيل الطلاب.',
      'Passionate teacher experienced in teaching and designing interactive activities that raise student achievement.',
    ],
    jobs: [
      ['معلّم/ة', 'اسم المدرسة', 'درّست 5 فصول بمعدل 30 طالباً\nرفعت نسبة النجاح إلى 95%\nصمّمت أنشطة تعلّم نشط'],
      ['معلّم/ة متعاون/ة', 'اسم المدرسة', 'أعددت خطط الدروس\nتابعت تقدّم الطلاب'],
      [
        'Teacher',
        'School name',
        'Taught 5 classes of 30 students\nRaised the pass rate to 95%\nDesigned active-learning activities',
      ],
      ['Assistant Teacher', 'School name', 'Prepared lesson plans\nTracked student progress'],
    ],
    degree: ['بكالوريوس التربية', 'B.Ed. Education'],
    project: ['نادٍ للقراءة في المدرسة', 'School reading club'],
    skills: [
      'التخطيط للدروس\nإدارة الصف\nالتعليم الإلكتروني\nالتقويم والقياس',
      'Lesson planning\nClassroom management\nE-learning tools\nAssessment',
    ],
    cert: ['الرخصة المهنية للمعلمين', 'Teaching license'],
    achievements: ['جائزة المعلّم المتميّز', 'Outstanding Teacher Award'],
  ),
  CvSector.sales: _Sample(
    title: ['مسؤول مبيعات', 'Sales Executive'],
    objective: [
      'مسؤول مبيعات يحقق الأهداف باستمرار، بخبرة في بناء علاقات العملاء وتطوير قنوات بيع جديدة.',
      'Sales executive who consistently meets targets, experienced in building client relationships and new channels.',
    ],
    jobs: [
      ['مسؤول مبيعات', 'اسم الشركة', 'حققت 120% من الهدف السنوي\nأضفت 35 عميلاً جديداً\nأدرت محفظة بقيمة 3 ملايين'],
      ['مندوب مبيعات', 'اسم الشركة', 'زرت العملاء ميدانياً\nأعددت عروض الأسعار'],
      [
        'Sales Executive',
        'Company name',
        'Reached 120% of the annual target\nWon 35 new clients\nManaged a 3M portfolio',
      ],
      ['Sales Representative', 'Company name', 'Visited clients in the field\nPrepared quotations'],
    ],
    degree: ['بكالوريوس التسويق', 'B.A. Marketing'],
    project: ['حملة إطلاق منتج جديد', 'New product launch campaign'],
    skills: [
      'التفاوض وإغلاق الصفقات\nإدارة علاقات العملاء CRM\nالعروض التقديمية\nتحليل السوق',
      'Negotiation and closing\nCRM\nPresentations\nMarket analysis',
    ],
    cert: ['شهادة في المبيعات الاستشارية', 'Consultative Selling Certificate'],
    achievements: ['أفضل مندوب مبيعات في المنطقة', 'Top regional sales rep'],
  ),
  CvSector.freelance: _Sample(
    title: ['مصمم جرافيك مستقل', 'Freelance Graphic Designer'],
    objective: [
      'مصمم مستقل أنجز أكثر من 100 مشروع للهويات البصرية ومواقع التواصل لعملاء محليين ودوليين.',
      'Freelance designer with 100+ branding and social media projects for local and international clients.',
    ],
    jobs: [
      [
        'مصمم مستقل',
        'عمل حر',
        'صمّمت هويات بصرية لـ 30 علامة تجارية\nأدرت المشاريع والتواصل مع العملاء\nحافظت على تقييم 5 نجوم',
      ],
      ['مصمم', 'اسم الوكالة', 'صمّمت حملات إعلانية رقمية'],
      [
        'Freelance Designer',
        'Self-employed',
        'Created brand identities for 30 brands\nManaged projects and client communication\nKept a 5-star rating',
      ],
      ['Designer', 'Agency name', 'Designed digital ad campaigns'],
    ],
    degree: ['بكالوريوس التصميم الجرافيكي', 'B.A. Graphic Design'],
    project: ['هوية بصرية لمقهى محلي', 'Brand identity for a local café'],
    skills: [
      'Adobe Illustrator، Photoshop، Figma\nالهوية البصرية\nتصميم المحتوى الرقمي\nإدارة الوقت',
      'Adobe Illustrator, Photoshop, Figma\nBrand identity\nDigital content design\nTime management',
    ],
    cert: ['شهادة تصميم تجربة المستخدم', 'UX Design Certificate'],
    achievements: ['معرض أعمال يضم 40 مشروعاً', 'Portfolio of 40 projects'],
  ),
};

/// Fills [d] with the guide content for its sector and language.
void applyCvSample(CvData d) {
  final s = _samples[d.sector]!;
  final i = d.arabic ? 0 : 1;
  String t(String ar, String en) => d.arabic ? ar : en;
  final jobs = s.jobs.sublist(i * 2, i * 2 + 2);
  d
    ..fullName = t('اسمك الكامل', 'Your Full Name')
    ..jobTitle = s.title[i]
    ..email = 'name@example.com'
    ..phone = '+000 000 000 000'
    ..location = t('المدينة، الدولة', 'City, Country')
    ..links = 'linkedin.com/in/username'
    ..objective = s.objective[i]
    ..personalDetails = t(
      'تاريخ الميلاد: 01/01/1995\nالجنسية: ____\nالحالة الاجتماعية: ____',
      'Date of birth: 01/01/1995\nNationality: ____\nMarital status: ____',
    )
    ..experience = [
      CvEntry(
        title: jobs[0][0],
        org: jobs[0][1],
        place: t('المدينة', 'City'),
        period: t('2022 – حتى الآن', '2022 – Present'),
        details: jobs[0][2],
      ),
      CvEntry(
        title: jobs[1][0],
        org: jobs[1][1],
        place: t('المدينة', 'City'),
        period: '2019 – 2022',
        details: jobs[1][2],
      ),
    ]
    ..education = [
      CvEntry(
        title: s.degree[i],
        org: t('اسم الجامعة', 'University name'),
        place: t('المدينة', 'City'),
        period: '2015 – 2019',
        details: t('المعدل: ممتاز', 'GPA: 3.8 / 4'),
      ),
    ]
    ..projects = [CvEntry(title: s.project[i], period: '2023')]
    ..certificates = [CvEntry(title: s.cert[i], org: t('الجهة المانحة', 'Issuer'), period: '2023')]
    ..skills = s.skills[i]
    ..languages = t('العربية — اللغة الأم\nالإنجليزية — متقدّم', 'Arabic — Native\nEnglish — Fluent')
    ..achievements = s.achievements[i]
    ..hobbies = t('القراءة، التطوّع، الرياضة', 'Reading, volunteering, sports')
    ..letter = CoverLetter(
      recipient: t('مدير/ة التوظيف\nاسم الشركة\nالمدينة', 'Hiring Manager\nCompany name\nCity'),
      date: t('1 يناير 2026', 'January 1, 2026'),
      subject: t('طلب التقدّم لوظيفة ${s.title[0]}', 'Application for the ${s.title[1]} position'),
      greeting: t('السادة الكرام،', 'Dear Hiring Manager,'),
      body: t(
        'أتقدّم بطلبي لشغل وظيفة ${s.title[0]} المعلن عنها. اكتب هنا فقرة قصيرة تعرّف بنفسك وسبب اهتمامك بالوظيفة.\n\nاذكر في هذه الفقرة أبرز خبراتك وإنجازاتك المرتبطة بمتطلبات الوظيفة، مع أرقام إن أمكن.\n\nاختم بشكر القارئ وإبداء استعدادك لإجراء مقابلة.',
        'I am writing to apply for the ${s.title[1]} position. Use this paragraph to introduce yourself and why the role interests you.\n\nUse this paragraph for your most relevant experience and achievements, with numbers where possible.\n\nClose by thanking the reader and saying you would welcome an interview.',
      ),
      closing: t('مع خالص التحية والتقدير،', 'Sincerely,'),
    );
}
