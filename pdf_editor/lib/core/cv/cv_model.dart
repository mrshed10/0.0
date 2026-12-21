import 'dart:ui';

/// CV layouts. All are single-column, real-text layouts that applicant
/// tracking systems (ATS) can parse: no tables, text boxes or columns.
enum CvTemplate {
  /// Reverse-chronological: experience first.
  chronological,

  /// Skills-based: skills and achievements first, roles listed briefly.
  functional,

  /// Hybrid: a skills summary, then detailed experience.
  hybrid,

  /// Academic CV / Biodata: personal details and education first.
  academic,
}

enum CvSector { tech, engineering, management, finance, health, education, sales, freelance }

/// Editable sections, in the order they appear in the editor.
enum CvSection {
  objective,
  personalDetails,
  experience,
  education,
  projects,
  skills,
  certificates,
  languages,
  achievements,
  hobbies,
}

/// How a user-added section is laid out.
enum CvCustomKind {
  /// A paragraph.
  text,

  /// One bullet per line.
  bullets,

  /// "Label: value" lines (nationality, date of birth…).
  fields,
}

/// A section the user added (volunteering, references, …).
class CvCustomSection {
  CvCustomSection({
    required this.id,
    this.title = '',
    this.kind = CvCustomKind.bullets,
    this.content = '',
    this.hidden = false,
    this.fontId,
  });

  final String id;
  String title;
  CvCustomKind kind;
  String content;
  bool hidden;

  /// Font of this section; null = the CV's fonts.
  String? fontId;

  Map<String, Object?> toMap() => {
    'id': id,
    't': title,
    'k': kind.name,
    'c': content,
    if (hidden) 'h': true,
    if (fontId != null) 'f': fontId,
  };

  factory CvCustomSection.fromMap(Map m) => CvCustomSection(
    id: m['id'] as String? ?? 'x${m.hashCode}',
    title: m['t'] as String? ?? '',
    kind: CvCustomKind.values.asNameMap()[m['k']] ?? CvCustomKind.bullets,
    content: m['c'] as String? ?? '',
    hidden: m['h'] as bool? ?? false,
    fontId: m['f'] as String?,
  );
}

/// One dated entry (job, degree, project, certificate).
class CvEntry {
  CvEntry({this.title = '', this.org = '', this.place = '', this.period = '', this.details = ''});

  String title;

  /// Company, university or issuer.
  String org;
  String place;

  /// Free text such as "2021 – Present".
  String period;

  /// One bullet per line.
  String details;

  bool get isEmpty => title.trim().isEmpty && org.trim().isEmpty && details.trim().isEmpty;

  Map<String, Object?> toMap() => {'t': title, 'o': org, 'p': place, 'd': period, 'x': details};

  factory CvEntry.fromMap(Map m) => CvEntry(
    title: m['t'] as String? ?? '',
    org: m['o'] as String? ?? '',
    place: m['p'] as String? ?? '',
    period: m['d'] as String? ?? '',
    details: m['x'] as String? ?? '',
  );

  CvEntry copy() => CvEntry.fromMap(toMap());
}

/// Look of the CV and its cover letter (they always share it).
class CvDesign {
  CvDesign({
    this.fontId = 'cairo',
    this.headingFontId = 'cairo',
    this.accent = const Color(0xFF1565C0),
    this.fontSize = 10.5,
    this.marginMm = 16,
    this.lineHeight = 1.3,
    this.onePage = false,
    this.showPhoto = true,
    this.showSignature = false,
  });

  String fontId;
  String headingFontId;
  Color accent;

  /// Body size in points.
  double fontSize;
  double marginMm;
  double lineHeight;

  /// Shrinks sizes and spacing until the CV fits on one A4 page.
  bool onePage;
  bool showPhoto;
  bool showSignature;

  Map<String, Object?> toMap() => {
    'font': fontId,
    'hfont': headingFontId,
    'accent': accent.toARGB32(),
    'size': fontSize,
    'margin': marginMm,
    'lh': lineHeight,
    'one': onePage,
    'photo': showPhoto,
    'sig': showSignature,
  };

  factory CvDesign.fromMap(Map m) => CvDesign(
    fontId: m['font'] as String? ?? 'cairo',
    headingFontId: m['hfont'] as String? ?? 'cairo',
    accent: Color(m['accent'] as int? ?? 0xFF1565C0),
    fontSize: (m['size'] as num?)?.toDouble() ?? 10.5,
    marginMm: (m['margin'] as num?)?.toDouble() ?? 16,
    lineHeight: (m['lh'] as num?)?.toDouble() ?? 1.3,
    onePage: m['one'] as bool? ?? false,
    showPhoto: m['photo'] as bool? ?? true,
    showSignature: m['sig'] as bool? ?? false,
  );
}

/// The cover letter written alongside a CV.
class CoverLetter {
  CoverLetter({
    this.recipient = '',
    this.date = '',
    this.subject = '',
    this.greeting = '',
    this.body = '',
    this.closing = '',
  });

  /// Name, title, company and address, one per line.
  String recipient;
  String date;
  String subject;
  String greeting;

  /// Paragraphs separated by blank lines.
  String body;
  String closing;

  bool get isEmpty => body.trim().isEmpty && subject.trim().isEmpty;

  Map<String, Object?> toMap() => {
    'to': recipient,
    'date': date,
    'subj': subject,
    'greet': greeting,
    'body': body,
    'close': closing,
  };

  factory CoverLetter.fromMap(Map m) => CoverLetter(
    recipient: m['to'] as String? ?? '',
    date: m['date'] as String? ?? '',
    subject: m['subj'] as String? ?? '',
    greeting: m['greet'] as String? ?? '',
    body: m['body'] as String? ?? '',
    closing: m['close'] as String? ?? '',
  );
}

/// Everything the user typed into a CV. Saved locally (Hive); nothing ever
/// leaves the device.
class CvData {
  CvData({
    required this.id,
    this.name = '',
    required this.updated,
    this.arabic = true,
    this.template = CvTemplate.chronological,
    this.sector = CvSector.tech,
    CvDesign? design,
    this.fullName = '',
    this.jobTitle = '',
    this.email = '',
    this.phone = '',
    this.location = '',
    this.links = '',
    this.photoPath,
    this.signaturePath,
    this.objective = '',
    this.personalDetails = '',
    List<CvEntry>? experience,
    List<CvEntry>? education,
    List<CvEntry>? projects,
    List<CvEntry>? certificates,
    this.skills = '',
    this.languages = '',
    this.achievements = '',
    this.hobbies = '',
    Set<CvSection>? hidden,
    CoverLetter? letter,
    Map<String, String>? titles,
    Map<String, String>? fonts,
    List<CvCustomSection>? custom,
  }) : titles = titles ?? {},
       fonts = fonts ?? {},
       custom = custom ?? [],
       design = design ?? CvDesign(),
       experience = experience ?? [],
       education = education ?? [],
       projects = projects ?? [],
       certificates = certificates ?? [],
       hidden = hidden ?? {},
       letter = letter ?? CoverLetter();

  final String id;

  /// Name of the CV in the list (not printed).
  String name;
  DateTime updated;

  /// Content language and direction: Arabic (RTL) or English (LTR).
  bool arabic;
  CvTemplate template;
  CvSector sector;
  CvDesign design;

  String fullName;
  String jobTitle;
  String email;
  String phone;
  String location;

  /// Website / LinkedIn / portfolio, one per line.
  String links;
  String? photoPath;
  String? signaturePath;

  String objective;

  /// "Label: value" lines (date of birth, nationality…), mainly for Biodata.
  String personalDetails;
  List<CvEntry> experience;
  List<CvEntry> education;
  List<CvEntry> projects;
  List<CvEntry> certificates;

  /// One skill (or "Group: a, b, c") per line.
  String skills;

  /// "Language — level" per line.
  String languages;

  /// One achievement per line.
  String achievements;
  String hobbies;

  /// Sections the user switched off.
  Set<CvSection> hidden;
  CoverLetter letter;

  /// Section titles typed by the user, by [CvSection.name] (empty = default).
  Map<String, String> titles;

  /// Font of a built-in section, by [CvSection.name].
  Map<String, String> fonts;

  /// Sections added by the user, printed after the built-in ones.
  List<CvCustomSection> custom;

  bool shows(CvSection s) => !hidden.contains(s);

  String? customTitle(CvSection s) {
    final t = titles[s.name]?.trim();
    return t == null || t.isEmpty ? null : t;
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'updated': updated.millisecondsSinceEpoch,
    'ar': arabic,
    'tpl': template.name,
    'sector': sector.name,
    'design': design.toMap(),
    'fullName': fullName,
    'jobTitle': jobTitle,
    'email': email,
    'phone': phone,
    'location': location,
    'links': links,
    'photo': photoPath,
    'signature': signaturePath,
    'objective': objective,
    'personal': personalDetails,
    'exp': [for (final e in experience) e.toMap()],
    'edu': [for (final e in education) e.toMap()],
    'proj': [for (final e in projects) e.toMap()],
    'cert': [for (final e in certificates) e.toMap()],
    'skills': skills,
    'langs': languages,
    'ach': achievements,
    'hobbies': hobbies,
    'hidden': [for (final h in hidden) h.name],
    'letter': letter.toMap(),
    if (titles.isNotEmpty) 'titles': titles,
    if (fonts.isNotEmpty) 'fonts': fonts,
    if (custom.isNotEmpty) 'custom': [for (final c in custom) c.toMap()],
  };

  static Map<String, String> _strings(Object? v) => {
    for (final e in (v as Map? ?? const {}).entries)
      if (e.value is String) '${e.key}': e.value as String,
  };

  static List<CvEntry> _entries(Object? v) => [for (final e in (v as List? ?? const [])) CvEntry.fromMap(e as Map)];

  factory CvData.fromMap(Map m) => CvData(
    id: m['id'] as String,
    name: m['name'] as String? ?? '',
    updated: DateTime.fromMillisecondsSinceEpoch(m['updated'] as int? ?? 0),
    arabic: m['ar'] as bool? ?? true,
    template: CvTemplate.values.asNameMap()[m['tpl']] ?? CvTemplate.chronological,
    sector: CvSector.values.asNameMap()[m['sector']] ?? CvSector.tech,
    design: CvDesign.fromMap(m['design'] as Map? ?? const {}),
    fullName: m['fullName'] as String? ?? '',
    jobTitle: m['jobTitle'] as String? ?? '',
    email: m['email'] as String? ?? '',
    phone: m['phone'] as String? ?? '',
    location: m['location'] as String? ?? '',
    links: m['links'] as String? ?? '',
    photoPath: m['photo'] as String?,
    signaturePath: m['signature'] as String?,
    objective: m['objective'] as String? ?? '',
    personalDetails: m['personal'] as String? ?? '',
    experience: _entries(m['exp']),
    education: _entries(m['edu']),
    projects: _entries(m['proj']),
    certificates: _entries(m['cert']),
    skills: m['skills'] as String? ?? '',
    languages: m['langs'] as String? ?? '',
    achievements: m['ach'] as String? ?? '',
    hobbies: m['hobbies'] as String? ?? '',
    hidden: {for (final h in (m['hidden'] as List? ?? const [])) ?CvSection.values.asNameMap()[h]},
    letter: CoverLetter.fromMap(m['letter'] as Map? ?? const {}),
    titles: _strings(m['titles']),
    fonts: _strings(m['fonts']),
    custom: [for (final c in (m['custom'] as List? ?? const [])) CvCustomSection.fromMap(c as Map)],
  );

  /// Clears every text field (keeps design, template, photo and signature).
  void clearContent() {
    fullName = jobTitle = email = phone = location = links = '';
    objective = personalDetails = skills = languages = achievements = hobbies = '';
    experience = [];
    education = [];
    projects = [];
    certificates = [];
    letter = CoverLetter();
    for (final c in custom) {
      c.content = '';
    }
  }
}
