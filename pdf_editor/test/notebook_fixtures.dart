import 'dart:io';
import 'dart:math' as math;

import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:flutter/services.dart';

/// Flutter family of the notebook's default font in tests.
const notebookFamily = 'NotoNaskhArabic';

/// Registers the real Naskh and Amiri fonts, with Flutter (for line breaks)
/// and with [FontManager] (for the PDF engines).
Future<void> loadNotebookFonts() async {
  Future<void> load(String family, String file) async {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(Uint8List.fromList(bytes))))).load();
  }

  await load(notebookFamily, 'NotoNaskhArabic-Regular.ttf');
  await load('Amiri', 'Amiri-Regular.ttf');
  String path(String f) => File('assets/fonts/$f').absolute.path;
  FontManager.instance.debugSetFonts([
    AppFont(
      id: FontManager.defaultFontId,
      displayName: 'Naskh',
      family: notebookFamily,
      path: path('NotoNaskhArabic-Regular.ttf'),
      boldPath: path('NotoNaskhArabic-Bold.ttf'),
      builtin: true,
    ),
    AppFont(id: 'amiri', displayName: 'Amiri', family: 'Amiri', path: path('Amiri-Regular.ttf'), builtin: true),
  ]);
}

/// Long Arabic prose: varied word lengths, short and long paragraphs, an
/// empty paragraph, Latin words, numbers and punctuation. Deterministic.
String longArabicText({int paragraphs = 120}) {
  const words = [
    'في',
    'من',
    'إلى',
    'على',
    'العلم',
    'المعرفة',
    'الطالب',
    'المحاضرة',
    'الدراسة',
    'والتطبيق',
    'الاستراتيجيات',
    'المستقبلية',
    'بالإضافة',
    'المعلومات',
    'التحليل',
    'النتائج',
    'أولًا',
    'ثانيًا',
    'قال',
    'كان',
    'هذا',
    'التي',
    'الذي',
    'جامعة',
    'صنعاء',
    'الرياضيات',
    'الفيزياء',
    'الكيمياء',
    'مُلاحظة',
    'مهمّة',
    'سؤال؟',
    'نعم،',
    'لا.',
    'PDF',
    'OneNote',
    '2026',
    '١٢٣٤',
    '(مثال)',
    'المسؤوليات',
    'والمستقبليات',
    'فاستسقيناكموها',
    'الاستراتيجية',
    'التكنولوجيا',
    'الحاسوب',
  ];
  final rnd = math.Random(42);
  final out = <String>[];
  for (var p = 0; p < paragraphs; p++) {
    if (p % 17 == 5) {
      out.add('');
      continue;
    }
    final n = p % 9 == 0 ? 3 : 10 + rnd.nextInt(70);
    out.add([for (var i = 0; i < n; i++) words[rnd.nextInt(words.length)]].join(' '));
  }
  return out.join('\n');
}
