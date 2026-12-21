import 'package:material_ui/material_ui.dart';

import '../../core/arabic/text_spec.dart';
import '../../core/pdf/overlay_items.dart';
import 'template_kit.dart';

/// Education pack: research cover, worksheet / quiz, weekly timetable and a
/// certificate of appreciation. Same DSL as the business templates, so every
/// element stays a separate editable item and Arabic layouts are mirrored.

const kA4Landscape = Size(841.89, 595.28);

/// Gold used for certificate frames and the seal outline.
const _gold = Color(0xFFC9A227);

// ------------------------------------------------------------ research cover

void researchCover(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  c.box(24, 24, w - 48, h - 48, stroke: s.accent, strokeWidth: 2.5);
  c.box(32, 32, w - 64, h - 64, stroke: s.tint, strokeWidth: 1.2);
  c.logo((w - 84) / 2, 62, 84);
  c.text(
    s.t('اسم الجامعة\nالكلية\nالقسم', 'University name\nCollege\nDepartment'),
    60,
    160,
    w - 120,
    size: 13,
    bold: true,
    color: s.deep,
    align: TextAlignX.center,
    lineHeight: 1.45,
  );
  c.line((w - 120) / 2, 262, (w + 120) / 2, 262, color: s.accent, width: 2);
  c.text(
    s.t('بحث بعنوان', 'A research paper entitled'),
    60,
    300,
    w - 120,
    size: 14,
    color: TemplateCanvas.muted,
    align: TextAlignX.center,
  );
  c.text(
    s.t('عنوان البحث يُكتب هنا\nفي سطر أو سطرين', 'Research title goes here\nin one or two lines'),
    60,
    332,
    w - 120,
    size: 28,
    bold: true,
    heading: true,
    align: TextAlignX.center,
    lineHeight: 1.2,
  );
  c.text(
    s.t('مقدَّم لمقرر: اسم المقرر ورمزه', 'Submitted for: Course name and code'),
    60,
    452,
    w - 120,
    size: 13,
    color: s.deep,
    align: TextAlignX.center,
  );
  // Student / supervisor details.
  const bx = 90.0;
  final bw = w - 2 * bx;
  c.box(bx, 520, bw, 178, fill: s.tint);
  c.box(bx, 520, 5, 178, fill: s.accent);
  var y = 538.0;
  for (final (label, value) in [
    (s.t('إعداد الطالب/ة:', 'Prepared by:'), s.t('الاسم الكامل', 'Full name')),
    (s.t('الرقم الجامعي:', 'Student ID:'), '0000000'),
    (s.t('إشراف:', 'Supervisor:'), s.t('د. اسم الأستاذ/ة', 'Dr. Instructor name')),
    (s.t('الفصل الدراسي:', 'Semester:'), s.t('الفصل الأول 2026', 'Fall 2026')),
  ]) {
    c.text(label, bx + 24, y, 130, size: 12, bold: true, color: s.deep);
    c.text(value, bx + 160, y, bw - 184, size: 12);
    y += 38;
  }
  c.text(
    s.t('العام الجامعي 2026 م', 'Academic year 2026'),
    60,
    h - 96,
    w - 120,
    size: 11,
    color: TemplateCanvas.muted,
    align: TextAlignX.center,
  );
}

// --------------------------------------------------------- worksheet / quiz

void worksheet(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width;
  const m = 36.0;
  final inner = w - 2 * m;
  // Header.
  c.box(m, 28, inner, 104, fill: s.tint, stroke: s.accent, strokeWidth: 1.2);
  c.logo(m + 12, 40, 80);
  c.text(
    s.t('اسم المدرسة / الجامعة\nالقسم أو المرحلة', 'School / University\nDepartment or grade'),
    m + 104,
    46,
    170,
    size: 10,
    bold: true,
    color: s.deep,
    lineHeight: 1.45,
  );
  c.text(
    s.t('ورقة عمل', 'Worksheet'),
    m + 270,
    50,
    inner - 270 - 150,
    size: 20,
    bold: true,
    heading: true,
    color: s.accent,
    align: TextAlignX.center,
  );
  c.text(
    s.t(
      'المادة: ............\nالصف: ............\nالزمن: ...... دقيقة',
      'Subject: ............\nClass: ............\nTime: ...... min',
    ),
    w - m - 150,
    40,
    140,
    size: 9.5,
    lineHeight: 1.5,
  );
  // Student line + score box.
  c.text(
    s.t(
      'اسم الطالب/ة: ...........................................   الشعبة: ..........',
      'Student name: ...........................................   Section: ..........',
    ),
    m,
    154,
    inner - 110,
    size: 11,
  );
  c.box(w - m - 92, 142, 92, 50, stroke: s.accent, strokeWidth: 1.2);
  c.text(s.t('الدرجة', 'Score'), w - m - 92, 146, 92, size: 9, color: TemplateCanvas.muted, align: TextAlignX.center);
  c.text('      / 20', w - m - 92, 164, 92, size: 13, bold: true, align: TextAlignX.center);
  // Instructions.
  c.box(m, 206, inner, 40, fill: const Color(0xFFF5F5F5));
  c.text(
    s.t(
      'التعليمات: اقرأ الأسئلة جيداً قبل الإجابة، واكتب بخط واضح.',
      'Instructions: read each question carefully and write clearly.',
    ),
    m + 12,
    216,
    inner - 24,
    size: 10.5,
    color: TemplateCanvas.muted,
  );

  var y = 266.0;
  void question(String title) {
    c.box(m, y, 6, 22, fill: s.accent);
    c.text(title, m + 14, y, inner - 14, size: 12.5, bold: true, heading: true, color: s.deep);
    y += 34;
  }

  // Q1: multiple choice.
  question(s.t('السؤال الأول: اختر الإجابة الصحيحة', 'Question 1: Choose the correct answer'));
  final opt = List.filled(4, inner / 4 - 6);
  for (var i = 1; i <= 2; i++) {
    c.text(s.t('$i. نص السؤال هنا؟', '$i. Question text here?'), m + 14, y, inner - 14, size: 11);
    y += 24;
    c.row(
      s.arabic
          ? ['أ) الخيار', 'ب) الخيار', 'ج) الخيار', 'د) الخيار']
          : ['a) Option', 'b) Option', 'c) Option', 'd) Option'],
      m + 24,
      y,
      opt,
      size: 10.5,
      color: TemplateCanvas.muted,
    );
    y += 32;
  }
  y += 6;
  // Q2: true / false.
  question(s.t('السؤال الثاني: ضع كلمة (صح) أو (خطأ) بين القوسين', 'Question 2: Write True or False in the brackets'));
  for (var i = 1; i <= 3; i++) {
    c.text(s.t('$i. العبارة هنا.', '$i. Statement here.'), m + 14, y, inner - 110, size: 11);
    c.text('(            )', w - m - 96, y, 96, size: 11, align: TextAlignX.end);
    y += 28;
  }
  y += 10;
  // Q3: short answers.
  question(s.t('السؤال الثالث: أجب عمّا يلي', 'Question 3: Answer the following'));
  for (var i = 1; i <= 2; i++) {
    c.text(s.t('$i. السؤال هنا؟', '$i. Question here?'), m + 14, y, inner - 14, size: 11);
    y += 28;
    for (var k = 0; k < 2; k++) {
      c.line(m + 24, y + 14, w - m, y + 14);
      y += 26;
    }
    y += 4;
  }
  c.line(m, y + 8, w - m, y + 8, color: s.tint, width: 1.5);
  c.text(
    s.t('انتهت الأسئلة — مع التمنيات بالتوفيق', 'End of questions — good luck!'),
    m,
    y + 20,
    inner * 0.6,
    size: 10.5,
    color: s.deep,
  );
  c.text(
    s.t('المعلم/ة: ............', 'Teacher: ............'),
    m + inner * 0.6,
    y + 20,
    inner * 0.4,
    size: 10.5,
    align: TextAlignX.end,
  );
}

// ---------------------------------------------------------- weekly timetable

void timetable(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  const m = 30.0;
  final inner = w - 2 * m;
  c.box(0, 0, w, 8, fill: s.accent);
  c.logo(m, 22, 54);
  c.text(
    s.t('الجدول الدراسي الأسبوعي', 'Weekly Timetable'),
    m + 66,
    26,
    inner - 66 - 260,
    size: 22,
    bold: true,
    heading: true,
    color: s.deep,
  );
  c.text(
    s.t('الاسم / الفصل: ............', 'Name / Class: ............'),
    m + 66,
    62,
    inner - 66 - 260,
    size: 11,
    color: TemplateCanvas.muted,
  );
  c.text(
    s.t('الفصل الدراسي الأول 2026\nيبدأ اليوم الدراسي 7:00 ص', 'Term 1, 2026\nSchool day starts 7:00 AM'),
    w - m - 250,
    28,
    250,
    size: 10,
    lineHeight: 1.5,
    align: TextAlignX.end,
  );

  const top = 100.0, headH = 42.0;
  const dayW = 86.0, breakW = 46.0;
  final periodW = (inner - dayW - breakW) / 7;
  final rowH = (h - top - headH - 60) / 5;
  final days = s.arabic
      ? ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس']
      : ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday'];
  final subjects = s.arabic
      ? ['رياضيات', 'علوم', 'لغة عربية', 'لغة إنجليزية', 'اجتماعيات', 'حاسب آلي', 'تربية فنية', 'تربية بدنية']
      : ['Maths', 'Science', 'English', 'Arabic', 'History', 'Computing', 'Art', 'P.E.'];
  final times = ['7:00', '7:45', '8:30', '9:15', '10:20', '11:05', '11:50'];

  // Column starts (from the start edge): day, P1..P4, break, P5..P7.
  final cols = <(double, double)>[];
  var x = m;
  cols.add((x, dayW));
  x += dayW;
  for (var p = 0; p < 7; p++) {
    if (p == 4) {
      cols.add((x, breakW));
      x += breakW;
    }
    cols.add((x, periodW));
    x += periodW;
  }

  // Header row.
  c.box(m, top, inner, headH, fill: s.accent);
  c.text(
    s.t('اليوم / الحصة', 'Day / Period'),
    m,
    top + 13,
    dayW,
    size: 9.5,
    bold: true,
    color: Colors.white,
    align: TextAlignX.center,
  );
  var period = 0;
  for (var i = 1; i < cols.length; i++) {
    final (cx, cw) = cols[i];
    if (cw == breakW) continue;
    c.text(
      '${s.t('الحصة', 'Period')} ${period + 1}\n${times[period]}',
      cx,
      top + 4,
      cw,
      size: 9,
      bold: true,
      color: Colors.white,
      align: TextAlignX.center,
      lineHeight: 1.3,
    );
    period++;
  }
  // Body.
  for (var d = 0; d < 5; d++) {
    final y = top + headH + d * rowH;
    if (d.isOdd) c.box(m, y, inner, rowH, fill: s.tint);
    c.box(m, y, dayW, rowH, fill: Color.lerp(s.tint, s.accent, 0.18));
    c.text(days[d], m, y + rowH / 2 - 9, dayW, size: 11, bold: true, color: s.deep, align: TextAlignX.center);
    var p = 0;
    for (var i = 1; i < cols.length; i++) {
      final (cx, cw) = cols[i];
      if (cw == breakW) continue;
      c.text(
        subjects[(d * 3 + p) % subjects.length],
        cx + 2,
        y + rowH / 2 - 8,
        cw - 4,
        size: 10,
        align: TextAlignX.center,
      );
      p++;
    }
    c.line(m, y + rowH, w - m, y + rowH);
  }
  // Break column and grid lines.
  final (bx, _) = cols[5];
  final bodyTop = top + headH, bodyH = rowH * 5;
  c.box(bx, bodyTop, breakW, bodyH, fill: const Color(0xFFEEEEEE));
  c.text(
    s.t('استراحة', 'Break'),
    bx,
    bodyTop + bodyH / 2 - 8,
    breakW,
    size: 9,
    bold: true,
    color: TemplateCanvas.muted,
    align: TextAlignX.center,
  );
  for (var i = 1; i < cols.length; i++) {
    final (cx, _) = cols[i];
    c.line(cx, top, cx, bodyTop + bodyH);
  }
  c.box(m, top, inner, headH + bodyH, stroke: s.accent, strokeWidth: 1.2);
  c.text(
    s.t(
      'ملاحظات: ........................................................',
      'Notes: ........................................................',
    ),
    m,
    h - 44,
    inner,
    size: 10,
    color: TemplateCanvas.muted,
  );
}

// -------------------------------------------------------------- certificate

void certificate(TemplateCanvas c) {
  final s = c.style;
  final w = c.pageSize.width, h = c.pageSize.height;
  c.box(0, 0, w, h, fill: Color.lerp(s.accent, Colors.white, 0.95));
  c.box(18, 18, w - 36, h - 36, stroke: s.accent, strokeWidth: 6);
  c.box(32, 32, w - 64, h - 64, stroke: _gold, strokeWidth: 1.5);
  for (final (cx, cy) in [(32.0, 32.0), (w - 32, 32.0), (32.0, h - 32), (w - 32, h - 32)]) {
    c.box(cx - 9, cy - 9, 18, 18, fill: _gold, shape: ShapeKind.ellipse);
  }
  c.logo((w - 64) / 2, 46, 64);
  c.text(
    s.t('شهادة شكر وتقدير', 'Certificate of Appreciation'),
    80,
    118,
    w - 160,
    size: 32,
    bold: true,
    heading: true,
    color: s.deep,
    align: TextAlignX.center,
  );
  c.text(
    s.t('يسرّ إدارة (اسم الجهة) أن تمنح هذه الشهادة إلى', '(Organization name) proudly presents this certificate to'),
    80,
    182,
    w - 160,
    size: 14,
    color: TemplateCanvas.muted,
    align: TextAlignX.center,
  );
  c.text(
    s.t('اسم المكرَّم/ة', 'Recipient Name'),
    80,
    212,
    w - 160,
    size: 34,
    bold: true,
    heading: true,
    color: s.accent,
    align: TextAlignX.center,
  );
  c.line((w - 320) / 2, 276, (w + 320) / 2, 276, color: _gold, width: 1.5);
  c.text(
    s.t(
      'تقديراً لجهوده/ا المتميّزة وتفانيه/ا في العمل، متمنّين له/ا دوام التوفيق والنجاح.',
      'In recognition of outstanding effort and dedication, with best wishes for continued success.',
    ),
    120,
    292,
    w - 240,
    size: 14,
    align: TextAlignX.center,
    lineHeight: 1.6,
  );
  c.text(
    s.t('حُرّرت بتاريخ: 1 / 1 / 2026', 'Issued on: January 1, 2026'),
    80,
    370,
    w - 160,
    size: 12,
    color: TemplateCanvas.muted,
    align: TextAlignX.center,
  );
  // Signature (start side): place a saved signature on the line.
  const sx = 96.0, sw = 210.0;
  c.line(sx, 478, sx + sw, 478, color: TemplateCanvas.ink, width: 0.8);
  c.text(
    s.t('التوقيع\nاسم المدير/ة — المنصب', 'Signature\nName — Title'),
    sx,
    486,
    sw,
    size: 11,
    align: TextAlignX.center,
    lineHeight: 1.4,
  );
  // Seal (end side): replace with a stamp from the stamp tool.
  const seal = 112.0;
  final ex = w - 96 - seal;
  c.box(ex, 402, seal, seal, stroke: _gold, strokeWidth: 1.5, shape: ShapeKind.ellipse, dashed: true);
  c.text(s.t('الختم', 'Seal'), ex, 448, seal, size: 12, color: TemplateCanvas.muted, align: TextAlignX.center);
}
