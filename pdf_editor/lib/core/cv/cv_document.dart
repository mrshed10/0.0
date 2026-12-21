import 'dart:io';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../arabic/text_spec.dart';
import '../document/doc_model.dart';
import '../document/doc_render_service.dart';
import 'cv_model.dart';

/// Turns a [CvData] into a single-column A4 document (real, selectable
/// text in reading order, which is what ATS parsers need) and renders it
/// with the app's Arabic-aware engine.
class CvDocument {
  CvDocument(this.cv, {this.scale = 1});

  final CvData cv;

  /// < 1 to tighten sizes and spacing (fit on one page).
  final double scale;

  int _n = 0;

  /// Font of the section being built (null = design fonts).
  String? _font;
  String _id() => 'cv-${_n++}';

  CvDesign get _d => cv.design;
  String _t(String ar, String en) => cv.arabic ? ar : en;

  static const _muted = Color(0xFF555555);

  double get _size => (_d.fontSize * scale).clamp(7.5, 16.0);

  PageSetup get setup {
    final margin = (_d.marginMm * (scale < 1 ? scale : 1)).clamp(8.0, 30.0) * PageSetup.mm;
    return PageSetup(
      marginTop: margin,
      marginBottom: margin,
      marginSide: margin,
      fontId: _d.fontId,
      fontSize: _size,
      lineHeight: (_d.lineHeight * (scale < 1 ? (0.5 + scale / 2) : 1)).clamp(1.05, 2.0),
      rtl: cv.arabic,
      pageNumbers: false,
      arabicDigits: false,
    );
  }

  TextDir get _dir => cv.arabic ? TextDir.rtl : TextDir.ltr;

  DocBlock _p(List<TextRun> runs, {BlockType type = BlockType.paragraph, BlockAlign align = BlockAlign.start}) =>
      DocBlock(id: _id(), type: type, align: align, dir: _dir, runs: runs);

  TextRun _run(
    String text, {
    bool bold = false,
    Color? color,
    double? size,
    bool heading = false,
    bool italic = false,
  }) => TextRun(
    text,
    RunStyle(
      bold: bold,
      color: color,
      size: size,
      italic: italic,
      fontId: _font ?? (heading ? _d.headingFontId : null),
    ),
  );

  static List<String> _lines(String s) => [
    for (final l in s.split('\n'))
      if (l.trim().isNotEmpty) l.trim().replaceFirst(RegExp(r'^[•\-\*]\s*'), ''),
  ];

  /// Separator between inline items. In Arabic it is wrapped in RLM marks
  /// so LTR items (e-mail, phone, years) stay in right-to-left order.
  String get _sep => cv.arabic ? '  \u200F•\u200F  ' : '  •  ';

  bool get _centeredHeader => cv.template == CvTemplate.academic;

  // ------------------------------------------------------------- header

  List<DocBlock> _header({bool photo = true}) {
    final align = _centeredHeader ? BlockAlign.center : BlockAlign.start;
    final out = <DocBlock>[];
    if (photo && _d.showPhoto && cv.photoPath != null && File(cv.photoPath!).existsSync()) {
      out.add(
        DocBlock(
          id: _id(),
          type: BlockType.image,
          align: align,
          imagePath: cv.photoPath,
          imageWidth: 0.15 * scale.clamp(0.8, 1.0),
        ),
      );
    }
    if (cv.fullName.trim().isNotEmpty) {
      out.add(
        _p(
          [_run(cv.fullName.trim(), bold: true, color: _d.accent, size: _size * 2.1, heading: true)],
          type: BlockType.heading1,
          align: align,
        ),
      );
    }
    if (cv.jobTitle.trim().isNotEmpty) {
      out.add(_p([_run(cv.jobTitle.trim(), size: _size * 1.25, color: _muted, heading: true)], align: align));
    }
    final contact = [
      cv.email,
      cv.phone,
      cv.location,
      ..._lines(cv.links),
    ].map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (contact.isNotEmpty) {
      // Each item is isolated so phone numbers and e-mails keep their
      // order inside Arabic text.
      out.add(_p([_run(contact.join(_sep), size: _size * 0.95)], align: align));
    }
    out.add(DocBlock(id: _id(), type: BlockType.divider));
    return out;
  }

  // ----------------------------------------------------------- sections

  String sectionTitle(CvSection s) => cv.customTitle(s) ?? defaultSectionTitle(s);

  String defaultSectionTitle(CvSection s) => switch (s) {
    CvSection.objective =>
      cv.template == CvTemplate.academic ? _t('الهدف', 'Objective') : _t('الملخص المهني', 'Professional Summary'),
    CvSection.personalDetails => _t('البيانات الشخصية', 'Personal Details'),
    CvSection.experience => _t('الخبرات العملية', 'Work Experience'),
    CvSection.education => _t('التعليم', 'Education'),
    CvSection.projects =>
      cv.template == CvTemplate.academic ? _t('الأبحاث والمشاريع', 'Research & Projects') : _t('المشاريع', 'Projects'),
    CvSection.skills =>
      cv.template == CvTemplate.chronological ? _t('المهارات', 'Skills') : _t('المهارات الأساسية', 'Core Skills'),
    CvSection.certificates => _t('الشهادات والدورات', 'Certifications'),
    CvSection.languages => _t('اللغات', 'Languages'),
    CvSection.achievements => _t('الإنجازات', 'Achievements'),
    CvSection.hobbies => _t('الاهتمامات', 'Interests'),
  };

  /// Section order of each template.
  static List<CvSection> order(CvTemplate t) => switch (t) {
    CvTemplate.chronological => const [
      CvSection.objective,
      CvSection.experience,
      CvSection.education,
      CvSection.skills,
      CvSection.projects,
      CvSection.certificates,
      CvSection.languages,
      CvSection.achievements,
      CvSection.hobbies,
      CvSection.personalDetails,
    ],
    CvTemplate.functional => const [
      CvSection.objective,
      CvSection.skills,
      CvSection.achievements,
      CvSection.projects,
      CvSection.experience,
      CvSection.education,
      CvSection.certificates,
      CvSection.languages,
      CvSection.hobbies,
      CvSection.personalDetails,
    ],
    CvTemplate.hybrid => const [
      CvSection.objective,
      CvSection.skills,
      CvSection.experience,
      CvSection.achievements,
      CvSection.education,
      CvSection.projects,
      CvSection.certificates,
      CvSection.languages,
      CvSection.hobbies,
      CvSection.personalDetails,
    ],
    CvTemplate.academic => const [
      CvSection.personalDetails,
      CvSection.objective,
      CvSection.education,
      CvSection.projects,
      CvSection.experience,
      CvSection.certificates,
      CvSection.skills,
      CvSection.languages,
      CvSection.achievements,
      CvSection.hobbies,
    ],
  };

  List<DocBlock> _heading(CvSection s) => _headingText(sectionTitle(s));

  List<DocBlock> _headingText(String title) => [
    _p([_run(title, bold: true, color: _d.accent, size: _size * 1.3, heading: true)], type: BlockType.heading2),
  ];

  List<DocBlock> _fieldLines(String text) => [
    for (final l in _lines(text))
      if (l.contains(':'))
        _p([_run(l.substring(0, l.indexOf(':') + 1), bold: true), _run(l.substring(l.indexOf(':') + 1))])
      else
        _p([_run(l)]),
  ];

  List<DocBlock> _custom(CvCustomSection c) {
    if (c.hidden || c.title.trim().isEmpty && c.content.trim().isEmpty) return const [];
    _font = c.fontId;
    try {
      final body = switch (c.kind) {
        CvCustomKind.text => [
          if (c.content.trim().isNotEmpty) _p([_run(c.content.trim())], align: BlockAlign.justify),
        ],
        CvCustomKind.bullets => _bullets(c.content),
        CvCustomKind.fields => _fieldLines(c.content),
      };
      if (body.isEmpty) return const [];
      return [if (c.title.trim().isNotEmpty) ..._headingText(c.title.trim()), ...body];
    } finally {
      _font = null;
    }
  }

  List<DocBlock> _bullets(String text) => [for (final l in _lines(text)) _bulletLine(l)];

  /// "Group: a, b" lines get a bold label.
  DocBlock _bulletLine(String l) {
    final i = l.indexOf(RegExp('[:：]'));
    if (i > 0 && i < 40) {
      return _p([_run(l.substring(0, i + 1), bold: true), _run(l.substring(i + 1))], type: BlockType.bullet);
    }
    return _p([_run(l)], type: BlockType.bullet);
  }

  List<DocBlock> _entries(List<CvEntry> list, {bool details = true}) {
    final out = <DocBlock>[];
    for (final e in list.where((e) => !e.isEmpty)) {
      final runs = <TextRun>[_run(e.title.trim(), bold: true, size: _size * 1.08)];
      if (e.org.trim().isNotEmpty) {
        runs.add(_run(e.title.trim().isEmpty ? e.org.trim() : '  —  ${e.org.trim()}', size: _size * 1.08));
      }
      out.add(_p(runs));
      final meta = [e.period.trim(), e.place.trim()].where((s) => s.isNotEmpty).join(_sep);
      if (meta.isNotEmpty) out.add(_p([_run(meta, color: _muted, size: _size * 0.92)]));
      if (details) out.addAll(_bullets(e.details));
    }
    return out;
  }

  List<DocBlock> _section(CvSection s) {
    _font = cv.fonts[s.name];
    try {
      return _sectionBody(s);
    } finally {
      _font = null;
    }
  }

  List<DocBlock> _sectionBody(CvSection s) {
    final List<DocBlock> body = switch (s) {
      CvSection.objective => [
        if (cv.objective.trim().isNotEmpty) _p([_run(cv.objective.trim())], align: BlockAlign.justify),
      ],
      CvSection.personalDetails => _fieldLines(cv.personalDetails),
      CvSection.experience => _entries(cv.experience, details: cv.template != CvTemplate.functional),
      CvSection.education => _entries(cv.education),
      CvSection.projects => _entries(cv.projects),
      CvSection.certificates => _entries(cv.certificates),
      CvSection.skills => _bullets(cv.skills),
      CvSection.languages => _bullets(cv.languages),
      CvSection.achievements => _bullets(cv.achievements),
      CvSection.hobbies => [
        if (cv.hobbies.trim().isNotEmpty) _p([_run(cv.hobbies.trim())]),
      ],
    };
    if (body.isEmpty) return const [];
    return [..._heading(s), ...body];
  }

  List<DocBlock> _signature() {
    final sig = cv.signaturePath;
    if (!_d.showSignature || sig == null || !File(sig).existsSync()) return const [];
    return [
      DocBlock(id: _id(), type: BlockType.image, align: BlockAlign.end, imagePath: sig, imageWidth: 0.22),
      if (cv.fullName.trim().isNotEmpty) _p([_run(cv.fullName.trim(), bold: true)], align: BlockAlign.end),
    ];
  }

  // ---------------------------------------------------------- documents

  RichDoc buildCv() {
    final blocks = <DocBlock>[
      ..._header(),
      for (final s in order(cv.template))
        if (cv.shows(s)) ..._section(s),
      for (final c in cv.custom) ..._custom(c),
      ..._signature(),
    ];
    return RichDoc(
      id: 'cv-${cv.id}',
      title: cv.fullName.trim().isEmpty
          ? cv.name
          : _t('السيرة الذاتية - ${cv.fullName.trim()}', 'CV - ${cv.fullName.trim()}'),
      updated: DateTime.now(),
      setup: setup,
      blocks: blocks,
    );
  }

  RichDoc buildLetter() {
    final l = cv.letter;
    final blocks = <DocBlock>[
      ..._header(photo: false),
      if (l.date.trim().isNotEmpty) _p([_run(l.date.trim(), color: _muted)], align: BlockAlign.end),
      for (final line in _lines(l.recipient)) _p([_run(line)]),
      if (l.subject.trim().isNotEmpty) ...[
        _p([_run(' ')]),
        _p([_run(l.subject.trim(), bold: true, color: _d.accent, size: _size * 1.1, heading: true)]),
      ],
      if (l.greeting.trim().isNotEmpty) ...[
        _p([_run(' ')]),
        _p([_run(l.greeting.trim())]),
      ],
      for (final para in l.body.split(RegExp(r'\n\s*\n')))
        if (para.trim().isNotEmpty) _p([_run(para.trim().replaceAll('\n', ' '))], align: BlockAlign.justify),
      if (l.closing.trim().isNotEmpty) _p([_run(l.closing.trim())]),
      ..._signature(),
      if (!_d.showSignature && cv.fullName.trim().isNotEmpty) _p([_run(cv.fullName.trim(), bold: true)]),
    ];
    return RichDoc(
      id: 'letter-${cv.id}',
      title: _t('خطاب تقديم - ${cv.fullName.trim()}', 'Cover Letter - ${cv.fullName.trim()}'),
      updated: DateTime.now(),
      setup: setup,
      blocks: blocks,
    );
  }

  // ------------------------------------------------------------ fitting

  /// Builds the CV; with "one page" on, tightens it step by step until it
  /// fits on a single page (or the smallest readable size is reached).
  static Future<RichDoc> fitted(CvData cv, {bool letter = false}) async {
    if (letter || !cv.design.onePage) {
      final d = CvDocument(cv);
      return letter ? d.buildLetter() : d.buildCv();
    }
    RichDoc? doc;
    for (final s in const [1.0, 0.94, 0.88, 0.83, 0.78, 0.74]) {
      doc = CvDocument(cv, scale: s).buildCv();
      if (await pageCount(doc) <= 1) return doc;
    }
    return doc!;
  }

  static Future<int> pageCount(RichDoc doc) async {
    final bytes = await DocRenderService.render(doc);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    try {
      return pdf.pages.count;
    } finally {
      pdf.dispose();
    }
  }
}
