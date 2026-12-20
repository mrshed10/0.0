import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_stamp_service.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Runs on a device: verifies the native (HarfBuzz) engine produces PDFs
/// with embedded fonts. Outputs are written to `<app documents>/selftest`.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native Arabic engine stamps shaped text', (tester) async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    ArabicTextService.instance.preferred = 'native';
    final engine = await ArabicTextService.instance.engine();
    expect(engine.id, 'native');

    final out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
    final src = sf.PdfDocument();
    for (var i = 0; i < 2; i++) {
      src.pages.add();
    }
    final source = p.join(out.path, 'source.pdf');
    File(source).writeAsBytesSync(src.saveSync());
    src.dispose();

    final overlays = await PdfStampService.applyOverlays(PdfInput(source), [
      TextItem(
        id: '1',
        page: 1,
        position: const Offset(40, 60),
        width: 480,
        text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ\nالمحرّر العربي للـ PDF — Arabic PDF Editor 2026',
        fontId: 'amiri',
        fontSize: 22,
      ),
      TextItem(
        id: '2',
        page: 1,
        position: const Offset(40, 200),
        width: 480,
        text: 'نصٌّ عريض بخط نسخ مع أرقام ١٢٣ و English',
        fontId: 'naskh',
        fontSize: 18,
        bold: true,
        color: const Color(0xFF0F5C8C),
      ),
    ]);
    File(p.join(out.path, 'overlays.pdf')).writeAsBytesSync(overlays);

    final numbered = await PdfStampService.addPageNumbers(
      PdfInput(source),
      const PageNumberOptions(pattern: 'صفحة {n} من {total}', arabicDigits: true, fontSize: 14),
    );
    File(p.join(out.path, 'numbers.pdf')).writeAsBytesSync(numbered);

    final watermark = await PdfStampService.addWatermark(
      PdfInput(source),
      const WatermarkOptions(text: 'سرّي — Confidential', fontSize: 40),
    );
    File(p.join(out.path, 'watermark.pdf')).writeAsBytesSync(watermark);

    expect(String.fromCharCodes(overlays).contains('FontFile2'), isTrue);
  });
}
