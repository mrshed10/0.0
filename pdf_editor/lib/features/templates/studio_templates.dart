import 'package:material_ui/material_ui.dart';

import '../../core/arabic/text_spec.dart';
import '../../core/pdf/overlay_items.dart';
import '../../l10n/gen/app_localizations.dart';
import '../editor/studio_project.dart';
import 'education_templates.dart';
import 'template_kit.dart';

/// Hand-editable design templates. Every element is a separate item in the
/// layers studio; the sample text is only a guide to overwrite.
enum StudioTemplate {
  invoice(Icons.receipt_long_outlined),
  quote(Icons.request_quote_outlined),
  report(Icons.analytics_outlined),
  contract(Icons.handshake_outlined),
  letter(Icons.mail_outline),
  businessCard(Icons.contact_mail_outlined),
  poster(Icons.campaign_outlined),
  researchCover(Icons.school_outlined, education: true),
  worksheet(Icons.quiz_outlined, education: true),
  timetable(Icons.calendar_view_week_outlined, education: true),
  certificate(Icons.workspace_premium_outlined, education: true);

  const StudioTemplate(this.icon, {this.education = false});
  final IconData icon;

  /// Shown in the "Teachers & students" group.
  final bool education;

  String title(AppLocalizations l) => switch (this) {
    invoice => l.tplInvoice,
    quote => l.tplQuote,
    report => l.tplReport,
    contract => l.tplContract,
    letter => l.tplLetter,
    businessCard => l.tplBusinessCard,
    poster => l.tplPoster,
    researchCover => l.tplResearchCover,
    worksheet => l.tplWorksheet,
    timetable => l.tplTimetable,
    certificate => l.tplCertificate,
  };

  String subtitle(AppLocalizations l) => switch (this) {
    invoice => l.tplInvoiceDesc,
    quote => l.tplQuoteDesc,
    report => l.tplReportDesc,
    contract => l.tplContractDesc,
    letter => l.tplLetterDesc,
    businessCard => l.tplBusinessCardDesc,
    poster => l.tplPosterDesc,
    researchCover => l.tplResearchCoverDesc,
    worksheet => l.tplWorksheetDesc,
    timetable => l.tplTimetableDesc,
    certificate => l.tplCertificateDesc,
  };
}

/// A generated template: page sizes and the editable layers.
class TemplateDoc {
  TemplateDoc(this.pages, this.layers);
  final List<Size> pages;
  final List<StudioLayer> layers;
}

const _a4 = Size(595.28, 841.89);
const _a3 = Size(841.89, 1190.55);

/// 85 × 55 mm.
const _card = Size(85 * 72 / 25.4, 55 * 72 / 25.4);

TemplateDoc buildTemplate(StudioTemplate t, TemplateStyle s, {required String backName, required String contentName}) {
  final (size, pageCount, draw) = switch (t) {
    StudioTemplate.invoice => (_a4, 1, (TemplateCanvas c) => _invoice(c, quote: false)),
    StudioTemplate.quote => (_a4, 1, (TemplateCanvas c) => _invoice(c, quote: true)),
    StudioTemplate.report => (_a4, 2, _report),
    StudioTemplate.contract => (_a4, 1, _contract),
    StudioTemplate.letter => (_a4, 1, _letter),
    StudioTemplate.businessCard => (_card, 2, _businessCard),
    StudioTemplate.poster => (_a3, 1, _poster),
    StudioTemplate.researchCover => (_a4, 1, researchCover),
    StudioTemplate.worksheet => (_a4, 1, worksheet),
    StudioTemplate.timetable => (kA4Landscape, 1, timetable),
    StudioTemplate.certificate => (kA4Landscape, 1, certificate),
  };
  final c = TemplateCanvas(s, size);
  draw(c);
  return TemplateDoc(List.filled(pageCount, size), c.layers(backName, contentName));
}

// ---------------------------------------------------------------- invoice

void _invoice(TemplateCanvas c, {required bool quote}) {
  final s = c.style;
  final w = c.pageSize.width;
  const m = 40.0;
  final inner = w - 2 * m;
  // Header band.
  c.box(0, 0, w, 110, fill: s.accent);
  c.logo(m, 22, 66);
  c.text(s.t('اسم شركتك', 'Your Company'), m + 80, 30, 220, size: 18, bold: true, heading: true, color: Colors.white);
  c.text(
    s.t('العنوان • الهاتف • البريد الإلكتروني', 'Address • Phone • Email'),
    m + 80,
    60,
    240,
    size: 9,
    color: Colors.white,
  );
  c.text(
    quote ? s.t('عرض سعر', 'QUOTATION') : s.t('فاتورة', 'INVOICE'),
    w - m - 200,
    34,
    200,
    size: 26,
    bold: true,
    heading: true,
    color: Colors.white,
    align: TextAlignX.end,
  );
  // Meta + bill to.
  c.text(
    quote ? s.t('مقدَّم إلى', 'Prepared for') : s.t('فاتورة إلى', 'Bill to'),
    m,
    134,
    220,
    size: 10,
    bold: true,
    color: s.deep,
  );
  c.text(
    s.t('اسم العميل\nاسم الشركة\nالعنوان\nالهاتف', 'Client name\nCompany\nAddress\nPhone'),
    m,
    152,
    220,
    size: 10,
    color: TemplateCanvas.muted,
  );
  c.text(
    quote
        ? s.t(
            'رقم العرض: Q-001\nالتاريخ: 2026/01/01\nصالح حتى: 2026/01/31',
            'Quote no.: Q-001\nDate: 2026-01-01\nValid until: 2026-01-31',
          )
        : s.t(
            'رقم الفاتورة: 001\nالتاريخ: 2026/01/01\nتاريخ الاستحقاق: 2026/01/15',
            'Invoice no.: 001\nDate: 2026-01-01\nDue date: 2026-01-15',
          ),
    w - m - 220,
    134,
    220,
    size: 10,
    align: TextAlignX.end,
  );
  // Table.
  final cols = [inner * 0.46, inner * 0.14, inner * 0.18, inner * 0.22];
  final num = [TextAlignX.start, TextAlignX.center, TextAlignX.end, TextAlignX.end];
  // Arabic fonts are tall: four 10 pt lines from y=152 need ~90 pt.
  var y = 262.0;
  c.box(m, y, inner, 26, fill: s.accent);
  c.row(
    [s.t('الوصف', 'Description'), s.t('الكمية', 'Qty'), s.t('سعر الوحدة', 'Unit price'), s.t('المجموع', 'Amount')],
    m,
    y + 7,
    cols,
    bold: true,
    color: Colors.white,
    aligns: num,
  );
  y += 26;
  final rows = [
    [s.t('خدمة أو منتج 1', 'Service or product 1'), '1', '100.00', '100.00'],
    [s.t('خدمة أو منتج 2', 'Service or product 2'), '2', '50.00', '100.00'],
    [s.t('خدمة أو منتج 3', 'Service or product 3'), '1', '75.00', '75.00'],
    ['', '', '', ''],
    ['', '', '', ''],
  ];
  for (final (i, r) in rows.indexed) {
    if (i.isOdd) c.box(m, y, inner, 26, fill: s.tint);
    if (r.first.isNotEmpty) c.row(r, m, y + 7, cols, aligns: num);
    y += 26;
  }
  c.line(m, y, m + inner, y, color: s.accent, width: 1.2);
  // Totals.
  y += 14;
  final tx = m + cols[0] + cols[1];
  final tw = cols[2] + cols[3];
  for (final (label, value, strong) in [
    (s.t('المجموع الفرعي', 'Subtotal'), '275.00', false),
    (s.t('الضريبة (15%)', 'Tax (15%)'), '41.25', false),
    (s.t('الإجمالي', 'Total'), '316.25', true),
  ]) {
    if (strong) c.box(tx, y - 5, tw, 26, fill: s.accent);
    c.row(
      [label, value],
      tx,
      y,
      [cols[2], cols[3]],
      bold: strong,
      size: strong ? 11 : 10,
      color: strong ? Colors.white : TemplateCanvas.ink,
      aligns: const [TextAlignX.start, TextAlignX.end],
    );
    y += 26;
  }
  // Notes.
  y += 20;
  c.text(
    quote ? s.t('الشروط', 'Terms') : s.t('ملاحظات وطريقة الدفع', 'Notes & payment'),
    m,
    y,
    300,
    size: 10,
    bold: true,
    color: s.deep,
  );
  c.text(
    quote
        ? s.t(
            'الأسعار بالريال وتشمل التوريد. مدة التنفيذ 14 يوماً من تاريخ الموافقة.',
            'Prices include delivery. Delivery within 14 days of approval.',
          )
        : s.t('التحويل البنكي: اسم البنك — رقم الحساب (IBAN)', 'Bank transfer: Bank name — Account (IBAN)'),
    m,
    y + 18,
    300,
    size: 9.5,
    color: TemplateCanvas.muted,
  );
  // Footer.
  final h = c.pageSize.height;
  c.line(m, h - 70, m + inner, h - 70, color: s.accent, width: 1);
  c.text(
    s.t('شكراً لتعاملكم معنا', 'Thank you for your business'),
    m,
    h - 58,
    inner,
    size: 11,
    bold: true,
    heading: true,
    color: s.deep,
    align: TextAlignX.center,
  );
}

// ----------------------------------------------------------------- report

void _report(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  const m = 56.0;
  // Cover.
  c.box(0, 0, 150, h, fill: s.accent);
  c.box(150, 0, 10, h, fill: s.tint);
  c.logo(m - 16, 60, 70);
  c.text(
    s.t('تقرير', 'REPORT'),
    190,
    250,
    w - 240,
    size: 14,
    bold: true,
    color: s.deep,
    letterSpacing: s.arabic ? 0 : 0.2,
  );
  c.text(
    s.t('عنوان التقرير الرئيسي', 'Main report title'),
    190,
    278,
    w - 240,
    size: 34,
    bold: true,
    heading: true,
    lineHeight: 1.15,
  );
  c.text(
    s.t('عنوان فرعي يصف موضوع التقرير بإيجاز', 'A short subtitle describing the subject'),
    190,
    380,
    w - 240,
    size: 14,
    color: TemplateCanvas.muted,
  );
  c.line(190, 430, 290, 430, color: s.accent, width: 3);
  c.text(
    s.t(
      'إعداد: اسمك\nالجهة: اسم الجهة\nالتاريخ: يناير 2026',
      'Prepared by: Your name\nOrganization: Name\nDate: January 2026',
    ),
    190,
    450,
    w - 240,
    size: 11,
  );
  // Content page.
  c.page = 2;
  c.box(0, 0, w, 6, fill: s.accent);
  c.text(s.t('عنوان التقرير الرئيسي', 'Main report title'), m, 26, w - 2 * m, size: 9, color: TemplateCanvas.muted);
  var y = 70.0;
  for (final (i, (title, body)) in [
    (
      s.t('ملخص تنفيذي', 'Executive summary'),
      s.t(
        'اكتب هنا ملخصاً قصيراً لأهم ما في التقرير: الهدف، النتائج الرئيسية، والتوصيات. احذف هذا النص واكتب محتواك.',
        'Write a short summary of the report here: purpose, key findings and recommendations. Delete this text and write your own.',
      ),
    ),
    (
      s.t('المقدمة', 'Introduction'),
      s.t('خلفية الموضوع ونطاق التقرير والمنهجية المتّبعة.', 'Background, scope of the report and the method used.'),
    ),
    (
      s.t('النتائج', 'Findings'),
      s.t(
        '• النتيجة الأولى\n• النتيجة الثانية\n• النتيجة الثالثة',
        '• First finding\n• Second finding\n• Third finding',
      ),
    ),
    (
      s.t('التوصيات', 'Recommendations'),
      s.t('1. التوصية الأولى\n2. التوصية الثانية', '1. First recommendation\n2. Second recommendation'),
    ),
  ].indexed) {
    c.text('${i + 1}', m, y, 28, size: 18, bold: true, heading: true, color: s.accent);
    c.text(title, m + 32, y + 2, w - 2 * m - 32, size: 16, bold: true, heading: true, color: s.deep);
    c.line(m + 32, y + 30, w - m, y + 30, color: s.tint, width: 1.5);
    c.text(body, m + 32, y + 40, w - 2 * m - 32, size: 11, lineHeight: 1.5);
    y += 150;
  }
  // Highlight box.
  c.box(m, y - 10, w - 2 * m, 70, fill: s.tint, stroke: s.accent, strokeWidth: 1);
  c.text(
    s.t('معلومة بارزة أو رقم مهم يلفت انتباه القارئ', 'A key figure or highlight that catches the reader\'s eye'),
    m + 16,
    y + 14,
    w - 2 * m - 32,
    size: 13,
    bold: true,
    heading: true,
    color: s.deep,
    align: TextAlignX.center,
  );
}

// --------------------------------------------------------------- contract

void _contract(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  const m = 50.0;
  final inner = w - 2 * m;
  c.box(m, 40, inner, 3, fill: s.accent);
  c.text(
    s.t('عقد اتفاق', 'AGREEMENT'),
    m,
    58,
    inner,
    size: 24,
    bold: true,
    heading: true,
    color: s.deep,
    align: TextAlignX.center,
  );
  c.text(
    s.t('رقم العقد: ___  •  التاريخ: ___', 'Contract no.: ___  •  Date: ___'),
    m,
    96,
    inner,
    size: 10,
    color: TemplateCanvas.muted,
    align: TextAlignX.center,
  );
  c.box(m, 124, inner, 92, fill: s.tint);
  c.text(
    s.t(
      'الطرف الأول: ____________ ويُشار إليه بـ «الطرف الأول».\nالطرف الثاني: ____________ ويُشار إليه بـ «الطرف الثاني».\nاتفق الطرفان وهما بكامل الأهلية على ما يلي:',
      'First party: ____________ (the "First Party").\nSecond party: ____________ (the "Second Party").\nBoth parties, having full legal capacity, agree as follows:',
    ),
    m + 14,
    136,
    inner - 28,
    size: 11,
    lineHeight: 1.5,
  );
  var y = 238.0;
  final clauses = [
    (
      s.t('البند الأول: موضوع العقد', 'Clause 1: Subject'),
      s.t(
        'يصف هذا البند موضوع الاتفاق والخدمات أو الأعمال المطلوبة.',
        'Describe the subject of the agreement and the required work.',
      ),
    ),
    (
      s.t('البند الثاني: المدة', 'Clause 2: Term'),
      s.t('تبدأ مدة العقد من تاريخ ____ وتنتهي في ____.', 'The term starts on ____ and ends on ____.'),
    ),
    (
      s.t('البند الثالث: المقابل المالي', 'Clause 3: Payment'),
      s.t(
        'يلتزم الطرف الثاني بدفع مبلغ ____ على النحو الآتي: ____.',
        'The Second Party shall pay ____ as follows: ____.',
      ),
    ),
    (
      s.t('البند الرابع: الالتزامات', 'Clause 4: Obligations'),
      s.t('يلتزم كل طرف بما يلي: ____.', 'Each party undertakes the following: ____.'),
    ),
    (
      s.t('البند الخامس: أحكام عامة', 'Clause 5: General'),
      s.t(
        'حُرّر هذا العقد من نسختين بيد كل طرف نسخة للعمل بموجبها.',
        'This agreement is made in two copies, one for each party.',
      ),
    ),
  ];
  for (final (title, body) in clauses) {
    c.text(title, m, y, inner, size: 12, bold: true, heading: true, color: s.deep);
    c.text(body, m, y + 20, inner, size: 11, lineHeight: 1.45);
    y += 70;
  }
  // Signatures.
  final half = (inner - 30) / 2;
  final sy = h - 170;
  for (final (i, label) in [s.t('الطرف الأول', 'First Party'), s.t('الطرف الثاني', 'Second Party')].indexed) {
    final x = m + i * (half + 30);
    c.text(label, x, sy, half, size: 12, bold: true, heading: true, color: s.deep, align: TextAlignX.center);
    c.text(
      s.t('الاسم:\n\nالتوقيع:', 'Name:\n\nSignature:'),
      x,
      sy + 26,
      half,
      size: 10.5,
      color: TemplateCanvas.muted,
      lineHeight: 1.6,
    );
    c.line(x + 60, sy + 42, x + half, sy + 42);
    c.line(x + 60, sy + 76, x + half, sy + 76);
  }
}

// ----------------------------------------------------------------- letter

void _letter(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  const m = 56.0;
  final inner = w - 2 * m;
  c.logo(m, 36, 60);
  c.text(
    s.t('اسم الجهة أو الشركة', 'Organization name'),
    m + 72,
    42,
    280,
    size: 17,
    bold: true,
    heading: true,
    color: s.deep,
  );
  c.text(s.t('الإدارة أو القسم', 'Department'), m + 72, 68, 280, size: 10, color: TemplateCanvas.muted);
  c.text(
    s.t('هاتف: 000 000 000\nبريد: info@example.com', 'Phone: 000 000 000\nEmail: info@example.com'),
    w - m - 170,
    44,
    170,
    size: 9,
    color: TemplateCanvas.muted,
    align: TextAlignX.end,
  );
  c.box(m, 110, inner, 2.5, fill: s.accent);
  c.text(s.t('التاريخ: 2026/01/01\nالرقم: ___', 'Date: 2026-01-01\nRef.: ___'), m, 128, 220, size: 10.5);
  c.text(
    s.t('السيد/ ____________ المحترم\nالمسمى الوظيفي\nاسم الجهة', 'Mr./Ms. ____________\nJob title\nOrganization'),
    m,
    178,
    300,
    size: 11,
    lineHeight: 1.4,
  );
  c.text(
    s.t('الموضوع: ____________', 'Subject: ____________'),
    m,
    250,
    inner,
    size: 12,
    bold: true,
    heading: true,
    color: s.deep,
  );
  c.text(
    s.t(
      'السلام عليكم ورحمة الله وبركاته، وبعد:\n\nاكتب هنا نص الخطاب. هذا نص إرشادي فقط، احذفه واكتب محتواك بنفسك. يمكنك تحريك أي عنصر أو تغيير لونه وخطه من الاستوديو.\n\nوتفضّلوا بقبول فائق الاحترام والتقدير،',
      'Dear Sir or Madam,\n\nWrite the body of your letter here. This is guide text only: delete it and write your own. Every element can be moved, recolored or restyled in the studio.\n\nYours faithfully,',
    ),
    m,
    282,
    inner,
    size: 11.5,
    lineHeight: 1.6,
  );
  c.text(
    s.t('الاسم\nالمسمى الوظيفي', 'Name\nJob title'),
    w - m - 200,
    560,
    200,
    size: 11,
    bold: true,
    align: TextAlignX.center,
  );
  c.line(w - m - 180, 612, w - m - 20, 612);
  c.box(0, h - 40, w, 40, fill: s.tint);
  c.text(
    s.t('العنوان • الموقع الإلكتروني', 'Address • Website'),
    m,
    h - 27,
    inner,
    size: 9,
    color: s.deep,
    align: TextAlignX.center,
  );
}

// ---------------------------------------------------------- business card

void _businessCard(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  // Front.
  c.box(0, 0, 10, h, fill: s.accent);
  c.text(s.t('الاسم الكامل', 'Full Name'), 24, 22, w - 40, size: 15, bold: true, heading: true, color: s.deep);
  c.text(s.t('المسمى الوظيفي', 'Job Title'), 24, 44, w - 40, size: 8.5, color: TemplateCanvas.muted);
  c.line(24, 66, 84, 66, color: s.accent, width: 1.5);
  c.text(
    s.t('☎ 000 000 000\n✉ name@example.com\n⌂ المدينة، الدولة', '☎ 000 000 000\n✉ name@example.com\n⌂ City, Country'),
    24,
    78,
    w - 40,
    size: 7.5,
    lineHeight: 1.45,
  );
  // Back.
  c.page = 2;
  c.box(0, 0, w, h, fill: s.accent);
  c.logo((w - 56) / 2, 26, 56);
  c.text(
    s.t('اسم الشركة', 'Company'),
    10,
    92,
    w - 20,
    size: 13,
    bold: true,
    heading: true,
    color: Colors.white,
    align: TextAlignX.center,
  );
  c.text(
    s.t('شعار أو عبارة قصيرة', 'Short tagline'),
    10,
    114,
    w - 20,
    size: 7.5,
    color: Colors.white,
    align: TextAlignX.center,
  );
}

// ----------------------------------------------------------------- poster

void _poster(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  const m = 70.0;
  c.box(0, 0, w, h * 0.55, fill: s.accent);
  c.box(w - 300, -120, 420, 420, fill: Color.lerp(s.accent, Colors.white, 0.2), shape: ShapeKind.ellipse);
  c.box(-90, h * 0.55 - 150, 260, 260, fill: s.deep, shape: ShapeKind.ellipse);
  c.logo(m, 60, 90);
  c.text(
    s.t('فعالية', 'EVENT'),
    m,
    220,
    w - 2 * m,
    size: 26,
    bold: true,
    color: Colors.white,
    letterSpacing: s.arabic ? 0 : 0.3,
  );
  c.text(
    s.t('العنوان الكبير\nللإعلان', 'Big headline\nfor your poster'),
    m,
    262,
    w - 2 * m,
    size: 72,
    bold: true,
    heading: true,
    color: Colors.white,
    lineHeight: 1.1,
  );
  c.text(
    s.t('وصف قصير يشرح الفكرة أو العرض', 'A short line that explains the idea'),
    m,
    h * 0.55 + 40,
    w - 2 * m,
    size: 24,
    color: TemplateCanvas.ink,
  );
  final bw = (w - 2 * m - 40) / 3;
  for (final (i, (title, value)) in [
    (s.t('التاريخ', 'Date'), s.t('1 يناير 2026', 'Jan 1, 2026')),
    (s.t('الوقت', 'Time'), s.t('7:00 مساءً', '7:00 PM')),
    (s.t('المكان', 'Place'), s.t('اسم المكان', 'Venue name')),
  ].indexed) {
    final x = m + i * (bw + 20);
    c.box(x, h * 0.55 + 120, bw, 120, fill: s.tint);
    c.text(title, x + 16, h * 0.55 + 140, bw - 32, size: 16, bold: true, color: s.deep);
    c.text(value, x + 16, h * 0.55 + 172, bw - 32, size: 20, bold: true, heading: true);
  }
  c.box(m, h - 200, w - 2 * m, 90, fill: s.deep);
  c.text(
    s.t('سجّل الآن  •  www.example.com', 'Register now  •  www.example.com'),
    m,
    h - 172,
    w - 2 * m,
    size: 26,
    bold: true,
    heading: true,
    color: Colors.white,
    align: TextAlignX.center,
  );
}
