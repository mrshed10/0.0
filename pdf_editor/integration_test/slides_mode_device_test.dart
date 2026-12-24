import 'dart:io';

import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/office/text_export.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_render_service.dart';
import 'package:arabic_pdf_editor/core/slides/slide_model.dart';
import 'package:arabic_pdf_editor/core/slides/slide_ops.dart';
import 'package:arabic_pdf_editor/core/slides/slide_pdf.dart';
import 'package:arabic_pdf_editor/core/slides/slide_pptx.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// On-device check of V4 phase 4 with the native renderer: themed slides
/// with Arabic titles and bullets, a gradient and a picture background,
/// rotated and grouped shapes, an arrow, and the PPTX round trip.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  late Directory out;
  var n = 0;
  String id() => 'd${n++}';

  setUpAll(() async {
    await AppPaths.init();
    await HiveStore.init();
    await FontManager.instance.init();
    out = Directory(p.join(AppPaths.instance.documents.path, 'selftest'))..createSync(recursive: true);
  });

  Deck deck() {
    final d = Deck(id: 'dev', title: 'عرض الجهاز', updated: DateTime(2026), theme: DeckTheme.preset('ocean'));
    final s1 = SlideOps.newSlide(SlideLayout.title, d, id);
    s1.elements[0].text = 'خطة المشروع 2026';
    s1.elements[1].text = 'فريق التطوير · Offline';

    final s2 = SlideOps.newSlide(SlideLayout.comparison, d, id)
      ..background = SlideBackground(
        kind: BgKind.solid,
        color: const SlideColor.fixed(Color(0xFFFFFFFF)),
      );
    final r = {for (final e in s2.elements) e.role: e};
    r[PhRole.title]!
      ..text = 'المقارنة'
      ..color = const SlideColor.slot(ThemeSlots.accent1);
    r[PhRole.headA]!.text = 'النظام الحالي';
    r[PhRole.bodyA]!
      ..text = 'يعتمد على الإنترنت\nتكلفة شهرية\nبطيء'
      ..color = const SlideColor.fixed(Color(0xFF263238));
    r[PhRole.headB]!.text = 'المقترح';
    r[PhRole.bodyB]!
      ..text = 'يعمل دون اتصال\nمجاني\nسريع'
      ..color = const SlideColor.fixed(Color(0xFF263238));
    final g = id();
    s2.elements.addAll([
      SlideEl(
        id: id(),
        kind: ElKind.shape,
        shape: ShapeType.roundRect,
        frame: const Rect.fromLTWH(380, 430, 200, 70),
        fill: const SlideColor.slot(ThemeSlots.accent2),
        text: 'ابدأ الآن',
        bold: true,
        color: const SlideColor.fixed(Color(0xFF0B2545)),
        align: TextAlignX.center,
        vAlign: VAlign.middle,
        group: g,
      ),
      SlideEl(
        id: id(),
        kind: ElKind.shape,
        shape: ShapeType.arrow,
        frame: const Rect.fromLTWH(600, 465, 140, 0),
        stroke: const SlideColor.slot(ThemeSlots.accent1),
        strokeWidth: 4,
        group: g,
      ),
    ]);

    final im = img.Image(width: 320, height: 180);
    for (var y = 0; y < 180; y++) {
      for (var x = 0; x < 320; x++) {
        im.setPixelRgb(x, y, 40 + x ~/ 3, 90 + y ~/ 3, 160);
      }
    }
    final bgPath = p.join(out.path, 'slide_bg.png');
    File(bgPath).writeAsBytesSync(img.encodePng(im));
    final s3 = Slide(
      id: id(),
      background: SlideBackground(kind: BgKind.image, imagePath: bgPath, dim: 0.35),
      elements: [
        SlideEl(
          id: id(),
          kind: ElKind.text,
          frame: const Rect.fromLTWH(60, 60, 840, 70),
          text: 'نقاط رئيسية',
          fontSize: 36,
          bold: true,
          color: const SlideColor.fixed(Color(0xFFFFFFFF)),
          dir: TextDir.rtl,
        ),
        SlideEl(
          id: id(),
          kind: ElKind.text,
          frame: const Rect.fromLTWH(60, 150, 520, 300),
          text: 'الخصوصية أولًا\nلا ذكاء اصطناعي\nتصدير PDF و PowerPoint',
          bullets: true,
          fontSize: 24,
          color: const SlideColor.fixed(Color(0xFFFFFFFF)),
          dir: TextDir.rtl,
        ),
        SlideEl(
          id: id(),
          kind: ElKind.shape,
          shape: ShapeType.ellipse,
          frame: const Rect.fromLTWH(660, 200, 180, 180),
          fill: const SlideColor.slot(ThemeSlots.accent4),
          stroke: const SlideColor.fixed(Color(0xFFFFFFFF)),
          strokeWidth: 3,
          opacity: 0.85,
        ),
        SlideEl(
          id: id(),
          kind: ElKind.shape,
          shape: ShapeType.triangle,
          frame: const Rect.fromLTWH(700, 390, 100, 90),
          fill: const SlideColor.slot(ThemeSlots.accent2),
          rotation: 20,
        ),
      ],
    );
    d.slides.addAll([s1, s2, s3]);
    return d;
  }

  testWidgets('native slides PDF and PPTX round trip', (tester) async {
    final d = deck();
    final bytes = await SlidePdf.render(d);
    final path = p.join(out.path, 'slides_mode.pdf');
    File(path).writeAsBytesSync(bytes);
    final pdf = sf.PdfDocument(inputBytes: bytes);
    try {
      expect(pdf.pages.count, 3);
      expect(pdf.pages[0].size.width, closeTo(960, 1));
      expect(pdf.pages[0].size.height, closeTo(540, 1));
    } finally {
      pdf.dispose();
    }
    final pages = await TextExport.extract(PdfInput(path));
    for (final (i, t) in pages.indexed) {
      debugPrint('QA slides page ${i + 1}: ${t.replaceAll('\n', ' | ')}');
    }
    expect(pages[0], contains('خطة المشروع'));
    expect(pages[1], contains('النظام الحالي'));
    expect(pages[1], contains('ابدأ الآن'));
    expect(pages[2], contains('الخصوصية'));
    expect(pages[2], contains('PowerPoint'));

    final pptx = await DeckPptx.export(d);
    File(p.join(out.path, 'slides_mode.pptx')).writeAsBytesSync(pptx);
    final back = await DeckPptx.read(
      pptx,
      id: 'b',
      title: 'b',
      newId: id,
      saveImage: (name, b) async {
        final f = File(p.join(out.path, 'in_$name'))..writeAsBytesSync(b);
        return f.path;
      },
    );
    expect(back.slides.length, 3);
    expect(back.theme.id, 'ocean');
    expect(back.slides[2].background.kind, BgKind.image);
    expect(back.slides[1].elements.where((e) => e.group != null).length, 2);
    debugPrint('QA slides pptx ${pptx.length} bytes');

    final pngs = await PdfRenderService.exportImages(
      PdfInput(path),
      pages: [1, 2, 3],
      format: ExportImageFormat.png,
      dpi: 90,
    );
    debugPrint('QA slides pngs ${pngs.map((f) => f.path).join(',')}');
    if (const bool.fromEnvironment('HOLD')) await Future<void>.delayed(const Duration(seconds: 90));
  });
}
