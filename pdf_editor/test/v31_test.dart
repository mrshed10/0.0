import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/cv/cv_document.dart';
import 'package:arabic_pdf_editor/core/cv/cv_model.dart';
import 'package:arabic_pdf_editor/core/cv/cv_template_file.dart';
import 'package:arabic_pdf_editor/core/document/doc_export.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/image/background_remover.dart';
import 'package:arabic_pdf_editor/core/image/image_compressor.dart';
import 'package:arabic_pdf_editor/core/net/link_download.dart';
import 'package:arabic_pdf_editor/core/office/docx_import.dart';
import 'package:arabic_pdf_editor/core/office/office_text.dart';
import 'package:arabic_pdf_editor/core/office/pptx_import.dart';
import 'package:arabic_pdf_editor/core/office/xlsx_import.dart';
import 'package:arabic_pdf_editor/core/pdf/overlay_items.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/library_repository.dart';
import 'package:arabic_pdf_editor/core/templates/user_templates.dart';
import 'package:arabic_pdf_editor/features/editor/stamp_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// V3.1: unified library, edit-text-directly, document export formats,
/// picture wrapping, signatures / stamps, image compression, CV and
/// template imports. Set `PDF_TEST_OUT=<dir>` to keep the generated files.
void main() {
  late Directory tmp;
  var n = 0;
  String id() => 'id${n++}';
  Future<String> save(String name, Uint8List bytes) async {
    final f = File('${tmp.path}/${id()}_$name')..writeAsBytesSync(bytes);
    return f.path;
  }

  void keep(String name, List<int> bytes) {
    final dir = Platform.environment['PDF_TEST_OUT'];
    if (dir != null) File('$dir/$name').writeAsBytesSync(bytes);
  }

  Uint8List fixture(String name) => File('test/assets/office/$name').readAsBytesSync();

  setUpAll(() {
    FontManager.instance.debugSetFonts([
      AppFont(
        id: FontManager.defaultFontId,
        displayName: 'naskh',
        family: 'NotoNaskhArabic',
        path: File('assets/fonts/NotoNaskhArabic-Regular.ttf').absolute.path,
        boldPath: File('assets/fonts/NotoNaskhArabic-Bold.ttf').absolute.path,
        builtin: true,
      ),
      AppFont(
        id: 'amiri',
        displayName: 'amiri',
        family: 'Amiri',
        path: File('assets/fonts/Amiri-Regular.ttf').absolute.path,
        boldPath: File('assets/fonts/Amiri-Bold.ttf').absolute.path,
        builtin: true,
      ),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    DocRenderService.forceFallback = true;
    tmp = Directory.systemTemp.createTempSync('v31');
    AppPaths.initForTesting(tmp);
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  group('library formats', () {
    test('file kinds and legacy formats', () {
      expect(FileKind.of('/a/b.PDF'), FileKind.pdf);
      expect(FileKind.of('x.docx'), FileKind.docx);
      expect(FileKind.of('x.xlsx'), FileKind.xlsx);
      expect(FileKind.of('x.pptx'), FileKind.pptx);
      expect(FileKind.of('x.doc'), isNull);
      expect(FileKind.isLegacyOffice('x.PPT'), isTrue);
      expect(FileKind.isLegacyOffice('x.txt'), isFalse);
    });

    test('edit text directly: sheets and slides become editable blocks', () async {
      final reader = OfficeText(newId: id, saveImage: save);
      final sheets = await reader.fromBytes(FileKind.xlsx, fixture('sample.xlsx'));
      expect(sheets.rtl, isTrue);
      final rows = sheets.blocks.where((b) => b.type == BlockType.paragraph).toList();
      expect(rows.first.runs.first.style.bold, isTrue);
      expect(rows.first.plainText, contains(kCellSeparator));
      final slides = await reader.fromBytes(FileKind.pptx, fixture('sample.pptx'));
      expect(slides.blocks.where((b) => b.type == BlockType.heading2), isNotEmpty);
      expect(slides.blocks.where((b) => b.type == BlockType.bullet), isNotEmpty);
      expect(slides.blocks.where((b) => b.type == BlockType.pageBreak).length, greaterThanOrEqualTo(1));
      final words = await reader.fromBytes(FileKind.docx, fixture('sample.docx'));
      expect(words.blocks.first.plainText, 'تقرير المشروع');
      final pdf = reader.fromPdfPages(['سطر أول\nتكملة\n\nفقرة ثانية', 'Page two']);
      expect(pdf.rtl, isTrue);
      expect(pdf.blocks.map((b) => b.plainText), ['سطر أول تكملة', 'فقرة ثانية', '', 'Page two']);
    });
  });

  group('document export', () {
    late RichDoc doc;
    setUp(() {
      final photo = img.Image(width: 200, height: 120);
      img.fill(photo, color: img.ColorRgb8(30, 120, 200));
      final photoPath = '${tmp.path}/photo.png';
      File(photoPath).writeAsBytesSync(img.encodePng(photo));
      DocBlock t(BlockType type, String text, {RunStyle style = RunStyle.plain}) =>
          DocBlock(id: id(), type: type, runs: [TextRun(text, style)]);
      doc = RichDoc(
        id: 'd',
        title: 'تقرير <تجريبي>',
        updated: DateTime(2026),
        setup: PageSetup(rtl: true, fontId: FontManager.defaultFontId),
        blocks: [
          t(BlockType.heading1, 'العنوان الرئيسي'),
          DocBlock(
            id: id(),
            runs: [
              const TextRun('نص '),
              const TextRun('عريض', RunStyle(bold: true)),
              const TextRun(' و'),
              const TextRun('ملوّن', RunStyle(color: Color(0xFFC62828))),
            ],
          ),
          DocBlock(id: id(), type: BlockType.image, imagePath: photoPath, imageWidth: 0.4, wrap: ImageWrap.textRight),
          t(BlockType.paragraph, 'هذه الفقرة بجانب الصورة ' * 6),
          t(BlockType.bullet, 'بند أول'),
          t(BlockType.bullet, 'بند ثانٍ'),
          t(BlockType.numbered, 'خطوة 1'),
          DocBlock(id: id(), type: BlockType.pageBreak),
          t(BlockType.heading2, 'Products'),
          t(BlockType.paragraph, 'الاسم  |  الكمية  |  السعر', style: const RunStyle(bold: true)),
          t(BlockType.paragraph, 'قلم  |  3  |  2.5'),
          DocBlock(id: id(), type: BlockType.image, imagePath: photoPath, imageWidth: 0.5),
        ],
      );
    });

    test('model keeps the wrap setting', () {
      final b = doc.blocks[2];
      expect(DocBlock.fromMap(b.toMap()).wrap, ImageWrap.textRight);
      expect(DocBlock.fromMap(doc.blocks[1].toMap()).wrap, ImageWrap.none);
    });

    test('DOCX opens again with styles, lists and pictures', () async {
      final bytes = DocExport.build(DocExportFormat.docx, doc);
      keep('v31_doc.docx', bytes);
      final xml = utf8.decode(ZipDecoder().decodeBytes(bytes).findFile('word/document.xml')!.content);
      expect(xml, contains('<wp:anchor'));
      expect(xml, contains('<wp:wrapSquare'));
      expect(xml, contains('<w:bidi/>'));
      final back = await DocxImporter(newId: id, saveImage: save).parse(bytes);
      expect(back.rtl, isTrue);
      final b = back.blocks;
      expect(b.first.type, BlockType.heading1);
      expect(b.first.plainText, 'العنوان الرئيسي');
      expect(b.any((x) => x.runs.any((r) => r.style.bold && r.text == 'عريض')), isTrue);
      expect(b.any((x) => x.runs.any((r) => r.style.color == const Color(0xFFC62828))), isTrue);
      expect(b.where((x) => x.type == BlockType.bullet).length, 2);
      expect(b.where((x) => x.type == BlockType.numbered).length, 1);
      expect(b.where((x) => x.type == BlockType.image).length, 2);
      expect(b.where((x) => x.type == BlockType.pageBreak).length, 1);
    });

    test('XLSX: rows and cells, bold header, RTL sheet, page break = new sheet', () {
      final bytes = DocExport.build(DocExportFormat.xlsx, doc);
      keep('v31_doc.xlsx', bytes);
      final sheets = XlsxImporter().parse(bytes);
      expect(sheets.length, 2);
      expect(sheets[1].rtl, isTrue);
      expect(sheets[1].rows[1], ['الاسم', 'الكمية', 'السعر']);
      expect(sheets[1].rows[2], ['قلم', '3', '2.5']);
    });

    test('PPTX: a slide per heading with points and a picture', () async {
      final bytes = DocExport.build(DocExportFormat.pptx, doc);
      keep('v31_doc.pptx', bytes);
      final deck = await PptxImporter(newId: id, saveImage: save, fontId: 'naskh').parse(bytes);
      expect(deck.pages.length, 2);
      final texts = deck.content.whereType<TextItem>().map((t) => t.text).join('\n');
      expect(texts, contains('العنوان الرئيسي'));
      expect(texts, contains('• بند أول'));
      expect(texts, contains('Products'));
      expect(deck.background.whereType<ImageItem>().length, 2);
    });

    test('HTML and TXT', () {
      final html = utf8.decode(DocExport.build(DocExportFormat.html, doc));
      keep('v31_doc.html', utf8.encode(html));
      expect(html, contains('<html lang="ar" dir="rtl">'));
      expect(html, contains('<title>تقرير &lt;تجريبي&gt;</title>'));
      expect(html, contains('<h1 dir="rtl">العنوان الرئيسي</h1>'));
      expect(html, contains('<b>عريض</b>'));
      expect(html, contains('float:left'));
      expect(html, contains('<ul dir="rtl">'));
      expect(html, contains('data:image/png;base64,'));
      final txt = utf8.decode(DocExport.build(DocExportFormat.txt, doc));
      expect(txt, contains('• بند أول'));
      expect(txt, contains('١. خطوة 1'));
    });

    test('PDF with a picture wrapped by text renders', () async {
      final pdf = await DocRenderService.render(doc);
      keep('v31_wrap.pdf', pdf);
      expect(pdf.length, greaterThan(3000));
    });
  });

  group('signature & stamp images', () {
    test('white paper becomes transparent, ink stays, trimmed', () {
      final im = img.Image(width: 200, height: 100, numChannels: 3);
      img.fill(im, color: img.ColorRgb8(238, 236, 230)); // Slightly grey paper.
      img.fillRect(im, x1: 60, y1: 40, x2: 140, y2: 50, color: img.ColorRgb8(20, 30, 140)); // Blue ink.
      final png = BackgroundRemover.cutout(Uint8List.fromList(img.encodeJpg(im, quality: 95)))!;
      final out = img.decodePng(png)!;
      expect(out.numChannels, 4);
      expect(out.width, lessThan(110)); // Trimmed to the ink plus padding.
      expect(out.getPixel(0, 0).a, 0);
      final c = out.getPixel(out.width ~/ 2, out.height ~/ 2);
      expect(c.a, 255);
      expect(c.b, greaterThan(100));
    });

    test('keeps the background when asked', () {
      final im = img.Image(width: 40, height: 40, numChannels: 3);
      img.fill(im, color: img.ColorRgb8(255, 255, 255));
      final png = BackgroundRemover.cutout(
        Uint8List.fromList(img.encodePng(im)),
        const CutoutOptions(removeWhite: false, trim: false),
      )!;
      final out = img.decodePng(png)!;
      expect(out.width, 40);
      expect(out.getPixel(5, 5).a, 255);
      expect(BackgroundRemover.cutout(Uint8List.fromList([1, 2, 3])), isNull);
    });

    test('stamp day name and time line', () {
      final d = DateTime(2026, 12, 21, 9, 5); // A Monday.
      expect(stampDayName(d, arabic: true), 'الاثنين');
      expect(stampDayName(d, arabic: false), 'Monday');
      final line = stampDateLine(d, day: true, date: true, time: true, arabic: true)!;
      expect(line, startsWith('الاثنين - '));
      expect(line, contains('2026/12/21'));
      expect(line, contains('09:05'));
      expect(stampDateLine(d, day: false, date: false, time: false, arabic: true), isNull);
    });
  });

  group('image compressor', () {
    Uint8List photo() {
      final im = img.Image(width: 1200, height: 800);
      for (final px in im) {
        final x = px.x, y = px.y;
        px
          ..r = (x * 7 + y * 3) % 256
          ..g = (x * y) % 256
          ..b = ((x ^ y) * 5) % 256;
      }
      return Uint8List.fromList(img.encodePng(im));
    }

    setUp(() => ImageCompressor.forceFallback = true);

    test('dimensions and formats', () {
      final b = photo();
      expect(ImageCompressor.dimensions(b), (1200, 800));
      expect(ImageCompressor.dimensions(Uint8List.fromList([0, 1, 2])), isNull);
      expect(ImgFormat.ofPath('a.JPEG'), ImgFormat.jpg);
      expect(ImgFormat.ofPath('a.webp'), ImgFormat.webp);
      expect(ImgFormat.ofPath('a.gif'), isNull);
      expect(ImageCompressor.webpSupported, isFalse);
    });

    test('JPG reaches 100 KB and 250 KB targets', () async {
      final c = ImageCompressor(photo());
      expect(c.fullSide, 1200);
      for (final target in [100 * 1024, 250 * 1024]) {
        final r = await c.toTarget(ImgFormat.jpg, target);
        expect(r.fits, isTrue);
        expect(r.length, lessThanOrEqualTo(target));
        expect(img.decodeJpg(r.bytes), isNotNull);
      }
      final big = await c.toTarget(ImgFormat.jpg, 250 * 1024);
      final small = await c.toTarget(ImgFormat.jpg, 100 * 1024);
      expect(small.length, lessThan(big.length));
    });

    test('PNG shrinks with a palette / smaller dimensions', () async {
      final c = ImageCompressor(photo());
      final r = await c.toTarget(ImgFormat.png, 250 * 1024);
      expect(r.length, lessThanOrEqualTo(250 * 1024));
      final out = img.decodePng(r.bytes)!;
      expect(out.width, r.width);
      expect(r.width / r.height, closeTo(1.5, 0.02));
    });

    test('search shrinks when even low quality is too big, and reports misses', () async {
      final sides = <int>[];
      Future<CompressResult> fake(int side, int q) async {
        sides.add(side);
        // Size proportional to area and quality.
        final n = (side * side * q / 1000).round();
        return CompressResult(Uint8List(n), side, side, ImgFormat.jpg, quality: q);
      }

      final r = await searchTarget(ImgFormat.jpg, 20000, 2000, fake);
      expect(r.fits, isTrue);
      expect(r.length, lessThanOrEqualTo(20000));
      expect(r.width, lessThan(2000));
      final miss = await searchTarget(ImgFormat.jpg, 1, 2000, fake);
      expect(miss.fits, isFalse);
    });
  });

  group('CV builder', () {
    CvData sample() => CvData(
      id: 'a',
      name: 'My CV',
      updated: DateTime(2026),
      fullName: 'سارة أحمد',
      skills: 'Flutter\nDart',
      personalDetails: 'الجنسية: سعودية\nتاريخ الميلاد: 1998/04/02',
      photoPath: '/tmp/photo.jpg',
      titles: {'skills': 'قدراتي'},
      fonts: {'skills': 'amiri'},
      custom: [
        CvCustomSection(id: 'v', title: 'العمل التطوعي', content: 'الهلال الأحمر\nتعليم الأطفال'),
        CvCustomSection(id: 'f', title: 'معلومات إضافية', kind: CvCustomKind.fields, content: 'رخصة القيادة: نعم'),
        CvCustomSection(id: 'h', title: 'مخفي', content: 'x', hidden: true),
      ],
    );

    test('renamed sections, per-section font and custom sections in the document', () {
      final doc = CvDocument(sample()).buildCv();
      String text(DocBlock b) => b.runs.map((r) => r.text).join();
      final headings = [for (final b in doc.blocks.where((b) => b.type == BlockType.heading2)) text(b)];
      expect(headings, contains('قدراتي'));
      expect(headings, isNot(contains('المهارات')));
      expect(headings, containsAll(['العمل التطوعي', 'معلومات إضافية', 'البيانات الشخصية']));
      expect(headings, isNot(contains('مخفي')));
      final skillsHeading = doc.blocks.firstWhere((b) => text(b) == 'قدراتي');
      expect(skillsHeading.runs.first.style.fontId, 'amiri');
      final flutter = doc.blocks.firstWhere((b) => text(b) == 'Flutter');
      expect(flutter.runs.first.style.fontId, 'amiri');
      final volunteer = doc.blocks.firstWhere((b) => text(b) == 'الهلال الأحمر');
      expect(volunteer.type, BlockType.bullet);
      expect(volunteer.runs.first.style.fontId, isNull);
      final licence = doc.blocks.firstWhere((b) => text(b).startsWith('رخصة القيادة:'));
      expect(licence.runs.first.style.bold, isTrue);
      expect(doc.blocks.any((b) => text(b).startsWith('الجنسية:')), isTrue);
    });

    test('model round-trip keeps titles, fonts and custom sections', () {
      final back = CvData.fromMap(sample().toMap());
      expect(back.titles, {'skills': 'قدراتي'});
      expect(back.fonts, {'skills': 'amiri'});
      expect(back.custom.length, 3);
      expect(back.custom[1].kind, CvCustomKind.fields);
      expect(back.custom[2].hidden, isTrue);
      expect(CvData.fromMap({'id': 'old'}).custom, isEmpty);
    });

    test('template file: export, import, layout-only, invalid', () {
      final bytes = CvTemplateFile.encode(sample());
      final map = CvTemplateFile.decode(bytes);
      expect(map.containsKey('id'), isFalse);
      expect(map['photo'], isNull);
      final cv = CvData.fromMap({...map, 'id': 'new'});
      expect(cv.fullName, 'سارة أحمد');
      expect(cv.photoPath, isNull);
      expect(cv.titles['skills'], 'قدراتي');
      expect(cv.custom.first.title, 'العمل التطوعي');

      final empty = CvData.fromMap({
        ...CvTemplateFile.decode(CvTemplateFile.encode(sample(), withContent: false)),
        'id': 'n',
      });
      expect(empty.fullName, '');
      expect(empty.skills, '');
      expect(empty.custom.first.content, '');
      expect(empty.custom.first.title, 'العمل التطوعي');
      expect(empty.fonts['skills'], 'amiri');

      expect(() => CvTemplateFile.decode(Uint8List.fromList(utf8.encode('{"a":1}'))), throwsFormatException);
      expect(() => CvTemplateFile.decode(Uint8List.fromList([0xff, 0xfe, 0])), throwsFormatException);
    });

    test('links: https only, file names', () {
      expect(LinkDownload.parse('example.com/t.json').toString(), 'https://example.com/t.json');
      expect(LinkDownload.parse('http://example.com/a'), isNull);
      expect(LinkDownload.parse('file:///etc/passwd'), isNull);
      expect(LinkDownload.parse('not a link'), isNull);
      expect(LinkDownload.parse('localhost'), isNull);
      final u = Uri.parse('https://x.org/files/cv%20one.json?dl=1');
      expect(LinkDownload.fileNameOf(u, null), 'cv one.json');
      expect(LinkDownload.fileNameOf(u, 'attachment; filename="card.pdf"'), 'card.pdf');
      expect(LinkDownload.fileNameOf(u, "attachment; filename*=UTF-8''%D9%82%D8%A7%D9%84%D8%A8.docx"), 'قالب.docx');
    });
  });

  group('design templates', () {
    test('format detection', () {
      final png = Uint8List.fromList(img.encodePng(img.Image(width: 4, height: 4)));
      expect(UserTemplateRepository.detect(png, 'a.bin'), TemplateSource.image);
      expect(UserTemplateRepository.detect(fixture('sample.docx'), 'x'), TemplateSource.docx);
      expect(UserTemplateRepository.detect(fixture('sample.xlsx'), 'x.xlsx'), isNull);
      expect(UserTemplateRepository.detect(Uint8List.fromList(utf8.encode('%PDF-1.7 ...')), 'x'), TemplateSource.pdf);
      expect(UserTemplateRepository.detect(Uint8List.fromList(utf8.encode('hello')), 'x.pdf'), isNull);
    });

    test('import image, PDF and Word; saved, reloaded, renamed and deleted', () async {
      final repo = UserTemplateRepository();
      expect(repo.items, isEmpty);
      final im = img.Image(width: 300, height: 600);
      img.fill(im, color: img.ColorRgb8(10, 120, 200));
      final a = await repo.import(Uint8List.fromList(img.encodeJpg(im)), 'poster.jpg');
      expect(a.kind, UserTemplateKind.image);
      expect((a.width, a.height), (300, 600));
      expect(File(a.path).existsSync(), isTrue);
      expect(a.thumbPath, a.path);

      final pdf = await DocRenderService.render(
        CvDocument(CvData(id: 'z', updated: DateTime(2026), fullName: 'قالب', skills: 'أ')).buildCv(),
      );
      final b = await repo.import(pdf, 'flyer.pdf');
      expect(b.kind, UserTemplateKind.pdf);
      expect(b.pages, greaterThanOrEqualTo(1));

      final c = await repo.import(fixture('sample.docx'), 'letterhead.docx');
      expect(c.kind, UserTemplateKind.pdf);
      expect(c.name, 'letterhead');
      expect(File(c.path).readAsBytesSync().sublist(0, 5), utf8.encode('%PDF-'));

      await expectLater(
        repo.import(Uint8List.fromList(utf8.encode('nope')), 'x.txt'),
        throwsA(isA<TemplateImportException>()),
      );

      final again = UserTemplateRepository();
      expect(again.items.map((t) => t.name), ['letterhead', 'flyer', 'poster']);
      await again.rename(again.items.last, 'ملصق');
      await again.delete(again.items.first);
      final third = UserTemplateRepository();
      expect(third.items.map((t) => t.name), ['flyer', 'ملصق']);
      expect(File(c.path).existsSync(), isFalse);
    });
  });
}
