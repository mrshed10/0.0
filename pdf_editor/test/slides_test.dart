import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/slides/slide_model.dart';
import 'package:arabic_pdf_editor/core/slides/slide_ops.dart';
import 'package:arabic_pdf_editor/core/slides/slide_pdf.dart';
import 'package:arabic_pdf_editor/core/slides/slide_pptx.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:xml/xml.dart';

AppFont _font(String id, String family, String file) =>
    AppFont(id: id, displayName: family, family: family, path: File('assets/fonts/$file').absolute.path, builtin: true);

var _n = 0;
String _id() => 'e${_n++}';

SlideEl _box(double x, double y, double w, double h, {String? group}) =>
    SlideEl(id: _id(), kind: ElKind.shape, frame: Rect.fromLTWH(x, y, w, h), group: group);

late Directory _tmp;

String _png(int w, int h, {int r = 200}) {
  final im = img.Image(width: w, height: h);
  img.fill(im, color: img.ColorRgb8(r, 80, 40));
  final f = File('${_tmp.path}/p${_n++}.png')..writeAsBytesSync(img.encodePng(im));
  return f.path;
}

/// A deck that uses every feature the exporters know.
Deck _sample() {
  final d = Deck(id: 'd', title: 'عرض تجريبي', updated: DateTime(2026), theme: DeckTheme.preset('ocean'));
  final s1 = SlideOps.newSlide(SlideLayout.title, d, _id);
  s1.elements[0].text = 'خطة المشروع 2026';
  s1.elements[1].text = 'فريق التطوير';
  final s2 = SlideOps.newSlide(SlideLayout.comparison, d, _id)
    ..background = SlideBackground(
      kind: BgKind.gradient,
      color: const SlideColor.slot(ThemeSlots.accent1),
      color2: const SlideColor.fixed(Color(0xFF102030)),
      angle: 45,
    );
  final roles = {for (final e in s2.elements) e.role: e};
  roles[PhRole.title]!.text = 'مقارنة';
  roles[PhRole.headA]!.text = 'الحالي';
  roles[PhRole.bodyA]!.text = 'بطيء\nمكلف';
  roles[PhRole.headB]!.text = 'المقترح';
  roles[PhRole.bodyB]!.text = 'سريع\nOffline';
  final g = _id();
  s2.elements.addAll([
    SlideEl(
      id: _id(),
      kind: ElKind.shape,
      shape: ShapeType.roundRect,
      frame: const Rect.fromLTWH(100, 420, 200, 80),
      fill: const SlideColor.slot(ThemeSlots.accent2),
      stroke: const SlideColor.fixed(Color(0xFFFFFFFF)),
      strokeWidth: 2,
      text: 'زر',
      align: TextAlignX.center,
      vAlign: VAlign.middle,
      group: g,
      rotation: 15,
    ),
    SlideEl(
      id: _id(),
      kind: ElKind.shape,
      shape: ShapeType.arrow,
      frame: const Rect.fromLTWH(320, 440, 120, 40),
      stroke: const SlideColor.slot(ThemeSlots.accent3),
      strokeWidth: 3,
      group: g,
      flip: true,
    ),
  ]);
  final s3 = Slide(
    id: _id(),
    background: SlideBackground(kind: BgKind.image, imagePath: _png(400, 100), dim: 0.4),
    elements: [
      SlideEl(
        id: _id(),
        kind: ElKind.image,
        frame: const Rect.fromLTWH(60, 60, 200, 150),
        imagePath: _png(40, 30, r: 20),
        opacity: 0.5,
      ),
      SlideEl(
        id: _id(),
        kind: ElKind.shape,
        shape: ShapeType.ellipse,
        frame: const Rect.fromLTWH(400, 100, 120, 120),
        fill: const SlideColor.fixed(Color(0xFF00AA55)),
      ),
      SlideEl(
        id: _id(),
        kind: ElKind.shape,
        shape: ShapeType.triangle,
        frame: const Rect.fromLTWH(560, 100, 120, 120),
        fill: const SlideColor.slot(ThemeSlots.accent4),
      ),
      SlideEl(
        id: _id(),
        kind: ElKind.shape,
        shape: ShapeType.diamond,
        frame: const Rect.fromLTWH(700, 100, 120, 120),
        stroke: const SlideColor.slot(ThemeSlots.text),
        strokeWidth: 1.5,
      ),
      SlideEl(
        id: _id(),
        kind: ElKind.text,
        frame: const Rect.fromLTWH(60, 300, 500, 120),
        text: 'Bullet one\nالبند الثاني',
        bullets: true,
        fontId: 'amiri',
        fontSize: 24,
        bold: true,
      ),
    ],
  );
  d.slides.addAll([s1, s2, s3]);
  return d;
}

void main() {
  setUpAll(() {
    FontManager.instance.debugSetFonts([
      _font(FontManager.defaultFontId, 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf'),
      _font('amiri', 'Amiri', 'Amiri-Regular.ttf'),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    _tmp = Directory.systemTemp.createTempSync('slides');
    AppPaths.initForTesting(_tmp);
  });

  Map<String, List<int>> unzip(List<int> bytes) => {
    for (final f in ZipDecoder().decodeBytes(bytes))
      if (f.isFile) f.name: f.content as List<int>,
  };

  group('model', () {
    test('round trips through a map', () {
      final d = _sample();
      final back = Deck.fromMap(jsonDecode(jsonEncode(d.toMap())) as Map);
      expect(jsonEncode(back.toMap()), jsonEncode(d.toMap()));
      expect(back.theme.id, 'ocean');
      expect(back.slides[1].background.kind, BgKind.gradient);
      expect(back.slides[1].elements.last.flip, isTrue);
    });

    test('slide sizes', () {
      final d = Deck(id: 'x', title: '', updated: DateTime(2026));
      expect(d.ratio, SlideRatio.wide);
      d.slides.add(SlideOps.newSlide(SlideLayout.titleContent, d, _id));
      SlideOps.resize(d, Deck.standardSize);
      expect(d.ratio, SlideRatio.standard);
      final body = d.slides.first.elements.firstWhere((e) => e.role == PhRole.body);
      expect(body.frame.right, lessThanOrEqualTo(720));
      SlideOps.resize(d, const Size(500, 700));
      expect(d.ratio, SlideRatio.custom);
    });

    test('layouts place the first comparison column on the reading side', () {
      final d = Deck(id: 'x', title: '', updated: DateTime(2026));
      final rtl = SlideOps.placeholders(SlideLayout.comparison, d.size, true, _id);
      final ltr = SlideOps.placeholders(SlideLayout.comparison, d.size, false, _id);
      double x(List<SlideEl> l, PhRole r) => l.firstWhere((e) => e.role == r).frame.left;
      expect(x(rtl, PhRole.headA), greaterThan(x(rtl, PhRole.headB)));
      expect(x(ltr, PhRole.headA), lessThan(x(ltr, PhRole.headB)));
      expect(SlideOps.placeholders(SlideLayout.blank, d.size, true, _id), isEmpty);
      expect(SlideOps.placeholders(SlideLayout.title, d.size, true, _id).map((e) => e.role), [
        PhRole.title,
        PhRole.subtitle,
      ]);
    });

    test('changing the layout keeps text', () {
      final d = Deck(id: 'x', title: '', updated: DateTime(2026));
      final s = SlideOps.newSlide(SlideLayout.comparison, d, _id);
      for (final e in s.elements) {
        e.text = e.role!.name;
      }
      s.elements.add(_box(1, 1, 10, 10));
      SlideOps.applyLayout(s, SlideLayout.titleContent, d, _id);
      expect(s.layout, SlideLayout.titleContent);
      expect(s.elements.where((e) => e.role == PhRole.title).single.text, 'title');
      expect(s.elements.where((e) => e.role == PhRole.body).single.text, '');
      // headA, bodyA, headB, bodyB kept as plain text boxes, plus the shape.
      expect(s.elements.where((e) => e.role == null).length, 5);
      SlideOps.applyLayout(s, SlideLayout.blank, d, _id);
      expect(s.elements.where((e) => e.role != null), isEmpty);
      expect(s.elements.map((e) => e.text), contains('title'));
    });
  });

  group('arrange', () {
    test('z-order moves one step, to the front and to the back', () {
      final a = _box(0, 0, 10, 10), b = _box(0, 0, 10, 10), c = _box(0, 0, 10, 10), e = _box(0, 0, 10, 10);
      final s = Slide(id: 's', elements: [a, b, c, e]);
      SlideOps.zMove(s, {a.id}, ZMove.forward);
      expect(s.elements, [b, a, c, e]);
      SlideOps.zMove(s, {a.id}, ZMove.front);
      expect(s.elements, [b, c, e, a]);
      SlideOps.zMove(s, {a.id}, ZMove.backward);
      expect(s.elements, [b, c, a, e]);
      SlideOps.zMove(s, {a.id}, ZMove.back);
      expect(s.elements, [a, b, c, e]);
      SlideOps.zMove(s, {a.id}, ZMove.backward);
      expect(s.elements, [a, b, c, e]);
    });

    test('groups move through the stack as a block and can be stepped over', () {
      final a = _box(0, 0, 10, 10), b = _box(0, 0, 10, 10), c = _box(0, 0, 10, 10), e = _box(0, 0, 10, 10);
      final s = Slide(id: 's', elements: [a, b, c, e]);
      final g = SlideOps.group(s, {a.id, c.id}, _id);
      expect(g, isNotNull);
      expect(s.elements, [b, a, c, e]);
      expect(SlideOps.withGroups(s, {a.id}), {a.id, c.id});
      SlideOps.zMove(s, {e.id}, ZMove.backward);
      expect(s.elements, [b, e, a, c]);
      SlideOps.zMove(s, {b.id}, ZMove.forward);
      expect(s.elements, [e, b, a, c]);
      SlideOps.zMove(s, {b.id}, ZMove.forward);
      expect(s.elements, [e, a, c, b]);
      SlideOps.ungroup(s, {c.id});
      expect(s.elements.where((x) => x.group != null), isEmpty);
      expect(SlideOps.group(s, {a.id}, _id), isNull);
    });

    test('align to the slide, to each other, and distribute', () {
      final a = _box(10, 10, 100, 50), b = _box(300, 200, 50, 50), c = _box(120, 90, 20, 20);
      final s = Slide(id: 's', elements: [a, b, c]);
      const size = Size(960, 540);
      SlideOps.align(s, {a.id}, AlignOp.hCenter, size);
      expect(a.frame.center.dx, 480);
      SlideOps.align(s, {a.id}, AlignOp.bottom, size);
      expect(a.frame.bottom, 540);
      SlideOps.align(s, {a.id, b.id}, AlignOp.left, size);
      expect(b.frame.left, a.frame.left);
      SlideOps.align(s, {a.id, b.id, c.id}, AlignOp.top, size);
      expect({a.frame.top, b.frame.top, c.frame.top}.length, 1);
      a.frame = const Rect.fromLTWH(0, 0, 100, 10);
      b.frame = const Rect.fromLTWH(500, 0, 100, 10);
      c.frame = const Rect.fromLTWH(110, 0, 20, 10);
      expect(SlideOps.distribute(s, {a.id, b.id, c.id}, horizontal: true), isTrue);
      expect(c.frame.left, closeTo(290, 0.001));
      expect(SlideOps.distribute(s, {a.id, b.id}, horizontal: true), isFalse);
    });

    test('a group aligns as one unit', () {
      final a = _box(0, 0, 100, 100), b = _box(200, 0, 100, 100);
      final s = Slide(id: 's', elements: [a, b]);
      SlideOps.group(s, {a.id, b.id}, _id);
      SlideOps.align(s, {a.id}, AlignOp.right, const Size(960, 540));
      expect(b.frame.right, 960);
      expect(a.frame.left, 660);
    });

    test('hit test respects rotation, stacking and thin lines', () {
      final a = _box(100, 100, 200, 20)..rotation = 90;
      final line = SlideEl(
        id: _id(),
        kind: ElKind.shape,
        shape: ShapeType.line,
        frame: const Rect.fromLTWH(0, 0, 100, 100),
      );
      final s = Slide(id: 's', elements: [a, line]);
      expect(SlideOps.hit(s, const Offset(200, 190)), a);
      expect(SlideOps.hit(s, const Offset(120, 110), slop: 2), isNull);
      expect(SlideOps.hit(s, const Offset(50, 50)), line);
      expect(SlideOps.hit(s, const Offset(80, 10)), isNull);
      expect(a.visualBounds.width, closeTo(20, 0.001));
    });

    test('duplicating keeps groups separate from the originals', () {
      final a = _box(0, 0, 10, 10), b = _box(20, 0, 10, 10);
      final s = Slide(id: 's', elements: [a, b]);
      final g = SlideOps.group(s, {a.id, b.id}, _id);
      final copies = SlideOps.duplicate(s, {a.id}, _id);
      expect(copies.length, 2);
      final made = SlideOps.pick(s, copies);
      expect(made.map((e) => e.group).toSet().single, isNot(g));
      expect(made.first.frame.left, 14);
      final cs = SlideOps.copySlide(s, _id);
      expect(cs.elements.map((e) => e.id).toSet().intersection(s.elements.map((e) => e.id).toSet()), isEmpty);
    });

    test('group resize maps every member into the new box', () {
      final a = _box(0, 0, 50, 50), b = _box(50, 50, 50, 50);
      SlideOps.scaleInto([a, b], const Rect.fromLTWH(0, 0, 100, 100), const Rect.fromLTWH(100, 100, 200, 100));
      expect(a.frame, const Rect.fromLTWH(100, 100, 100, 50));
      expect(b.frame, const Rect.fromLTWH(200, 150, 100, 50));
    });
  });

  group('pdf', () {
    test('one page per slide at the slide size, with the text', () async {
      final d = _sample();
      final bytes = await SlidePdf.render(d);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      expect(pdf.pages.count, 3);
      expect(pdf.pages[0].size.width, closeTo(960, 1));
      expect(pdf.pages[0].size.height, closeTo(540, 1));
      final text = sf.PdfTextExtractor(pdf).extractText();
      expect(text, contains('2026'));
      expect(text, contains('Offline'));
      expect(text, contains('Bullet one'));
      pdf.dispose();
      // Only some slides; a 4:3 deck gives 4:3 pages.
      SlideOps.resize(d, Deck.standardSize);
      final two = sf.PdfDocument(inputBytes: await SlidePdf.render(d, slides: [2]));
      expect(two.pages.count, 1);
      expect(two.pages[0].size.width, closeTo(720, 1));
      two.dispose();
    });

    test('gradients step one 8-bit level per band', () async {
      const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
      expect(SlidePdf.gradientBands(white, black, 540), 256);
      // Close colours need few bands; equal ones still draw.
      expect(SlidePdf.gradientBands(const Color(0xFF0B2545), const Color(0xFF1E5A8C), 540), 0x8C - 0x45 + 1);
      expect(SlidePdf.gradientBands(white, white, 540), 2);
      // Never narrower than a quarter point.
      expect(SlidePdf.gradientBands(white, black, 20), 80);

      // A white-to-black slide for checking the rendered steps.
      final d = Deck(id: 'g', title: '', updated: DateTime(2026));
      d.slides.add(
        Slide(
          id: 'g',
          background: SlideBackground(
            kind: BgKind.gradient,
            color: const SlideColor.fixed(white),
            color2: const SlideColor.fixed(black),
          ),
        ),
      );
      final bytes = await SlidePdf.render(d);
      const out = String.fromEnvironment('GRADIENT_PDF');
      if (out.isNotEmpty) File(out).writeAsBytesSync(bytes);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      expect(pdf.pages.count, 1);
      pdf.dispose();
    });

    test('empty placeholders print nothing', () async {
      final d = Deck(id: 'x', title: '', updated: DateTime(2026));
      d.slides.add(SlideOps.newSlide(SlideLayout.titleContent, d, _id));
      final pdf = sf.PdfDocument(inputBytes: await SlidePdf.render(d));
      expect(sf.PdfTextExtractor(pdf).extractText().trim(), isEmpty);
      pdf.dispose();
    });
  });

  group('pptx', () {
    test('writes a well-formed package with the theme, groups and backgrounds', () async {
      final d = _sample();
      final files = unzip(await DeckPptx.export(d));
      for (final name in files.keys.where((n) => n.endsWith('.xml') || n.endsWith('.rels'))) {
        expect(() => XmlDocument.parse(utf8.decode(files[name]!)), returnsNormally, reason: name);
      }
      String x(String n) => utf8.decode(files[n]!);
      expect(files.keys, containsAll(['ppt/slides/slide1.xml', 'ppt/slides/slide3.xml', 'ppt/theme/theme1.xml']));
      expect(x('ppt/presentation.xml'), contains('cx="12192000" cy="6858000"'));
      expect(x('ppt/theme/theme1.xml'), contains('<a:lt1><a:srgbClr val="0B2545"/>'));
      expect(x('ppt/slideMasters/slideMaster1.xml'), contains('<a:gradFill'));
      final s2 = x('ppt/slides/slide2.xml');
      expect(s2, contains('<p:grpSp>'));
      expect(s2, contains('rot="900000"'));
      expect(s2, contains('<a:tailEnd type="triangle"'));
      expect(s2, contains('<a:lin ang="2700000"'));
      expect(s2, contains('<a:schemeClr val="accent1">'));
      expect(s2, contains('rtl="1"'));
      expect(s2, contains('<a:buChar char="•"/>'));
      final s3 = x('ppt/slides/slide3.xml');
      expect(s3, contains('<a:blipFill dpi="0"'));
      expect(s3, contains('<a:srcRect l="27778" t="0" r="27778" b="0"/>'));
      expect(s3, contains('<a:alphaModFix amt="50000"/>'));
      expect(s3, contains('prst="triangle"'));
      expect(s3, contains('typeface="Amiri"'));
      expect(x('[Content_Types].xml'), contains('Extension="png"'));
      expect(files.keys.where((k) => k.startsWith('ppt/media/')).length, 2);
      // Empty placeholders are left out.
      final empty = Deck(id: 'e', title: '', updated: DateTime(2026));
      empty.slides.add(SlideOps.newSlide(SlideLayout.title, empty, _id));
      expect(utf8.decode(unzip(await DeckPptx.export(empty))['ppt/slides/slide1.xml']!), isNot(contains('<p:sp>')));
    });

    test('reads its own file back', () async {
      final d = _sample();
      final bytes = await DeckPptx.export(d);
      var saved = 0;
      final back = await DeckPptx.read(
        bytes,
        id: 'r',
        title: 'r',
        newId: _id,
        saveImage: (name, b) async {
          saved++;
          final f = File('${_tmp.path}/in_$saved$name')..writeAsBytesSync(b);
          return f.path;
        },
      );
      expect(back.slides.length, 3);
      expect(back.size, d.size);
      expect(back.theme.id, 'ocean');
      expect(back.theme.gradient, isTrue);
      expect(back.theme.color(ThemeSlots.accent1), d.theme.color(ThemeSlots.accent1));
      expect(back.rtl, isTrue);
      // Slide 1: theme background, title kept as a title.
      expect(back.slides[0].background.kind, BgKind.theme);
      final t = back.slides[0].elements.first;
      expect(t.text, 'خطة المشروع 2026');
      expect(t.role, PhRole.title);
      expect(t.bold, isTrue);
      expect(t.fontSize, 44);
      expect(t.align, TextAlignX.center);
      expect(t.vAlign, VAlign.bottom);
      expect(t.color, const SlideColor.slot(ThemeSlots.text));
      // Slide 2: gradient, the group with rotation and the arrow.
      final s2 = back.slides[1];
      expect(s2.background.kind, BgKind.gradient);
      expect(s2.background.color, const SlideColor.slot(ThemeSlots.accent1));
      expect(s2.background.color2, const SlideColor.fixed(Color(0xFF102030)));
      expect(s2.background.angle, 45);
      final btn = s2.elements.firstWhere((e) => e.text == 'زر');
      expect(btn.kind, ElKind.shape);
      expect(btn.shape, ShapeType.roundRect);
      expect(btn.rotation, closeTo(15, 0.01));
      expect(btn.fill, const SlideColor.slot(ThemeSlots.accent2));
      expect(btn.frame.left, closeTo(100, 0.01));
      final arrow = s2.elements.firstWhere((e) => e.shape == ShapeType.arrow);
      expect(arrow.flip, isTrue);
      expect(arrow.group, btn.group);
      expect(arrow.group, isNotNull);
      final bodyA = s2.elements.firstWhere((e) => e.text.startsWith('بطيء'));
      expect(bodyA.bullets, isTrue);
      expect(bodyA.text, 'بطيء\nمكلف');
      // Slide 3: picture background with its veil, picture opacity, fonts.
      final s3 = back.slides[2];
      expect(s3.background.kind, BgKind.image);
      expect(s3.background.dim, closeTo(0.4, 0.01));
      expect(s3.elements.first.kind, ElKind.image);
      expect(s3.elements.first.opacity, closeTo(0.5, 0.01));
      expect(s3.elements.map((e) => e.shape), containsAll([ShapeType.ellipse, ShapeType.triangle, ShapeType.diamond]));
      final bullets = s3.elements.last;
      expect(bullets.fontId, 'amiri');
      expect(bullets.bullets, isTrue);
      expect(bullets.text, 'Bullet one\nالبند الثاني');
      expect(saved, 2);
    });

    test('reads PowerPoint-style shapes: placeholders, style colours, connectors with heads', () async {
      final d = Deck(id: 'x', title: '', updated: DateTime(2026));
      d.slides.add(Slide(id: 's'));
      final files = unzip(await DeckPptx.export(d));
      const ns =
          'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"';
      files['ppt/slides/slide1.xml'] = utf8.encode('''<p:sld $ns><p:cSld><p:spTree>
<p:sp><p:nvSpPr><p:cNvPr id="2" name="t"/><p:cNvSpPr/><p:nvPr><p:ph type="title"/></p:nvPr></p:nvSpPr><p:spPr><a:xfrm><a:off x="127000" y="127000"/><a:ext cx="1270000" cy="635000"/></a:xfrm></p:spPr>
<p:txBody><a:bodyPr/><a:p><a:r><a:rPr lang="en-US"/><a:t>Hello</a:t></a:r></a:p></p:txBody></p:sp>
<p:sp><p:nvSpPr><p:cNvPr id="3" name="s"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="127000" cy="127000"/></a:xfrm><a:prstGeom prst="ellipse"/></p:spPr>
<p:style><a:lnRef idx="2"><a:schemeClr val="accent1"><a:shade val="50000"/></a:schemeClr></a:lnRef><a:fillRef idx="1"><a:schemeClr val="accent1"/></a:fillRef><a:effectRef idx="0"><a:schemeClr val="accent1"/></a:effectRef><a:fontRef idx="minor"><a:schemeClr val="lt1"/></a:fontRef></p:style></p:sp>
<p:cxnSp><p:nvCxnSpPr><p:cNvPr id="4" name="c"/><p:cNvCxnSpPr/><p:nvPr/></p:nvCxnSpPr><p:spPr><a:xfrm flipH="1"><a:off x="0" y="0"/><a:ext cx="127000" cy="254000"/></a:xfrm><a:prstGeom prst="straightConnector1"/><a:ln w="25400"><a:solidFill><a:srgbClr val="FF0000"/></a:solidFill><a:tailEnd type="arrow"/></a:ln></p:spPr></p:cxnSp>
</p:spTree></p:cSld></p:sld>''');
      final a = Archive();
      files.forEach((k, v) => a.addFile(ArchiveFile.bytes(k, v)));
      final back = await DeckPptx.read(
        Uint8List.fromList(ZipEncoder().encode(a)),
        id: 'r',
        title: 'r',
        newId: _id,
        saveImage: (n, b) async => n,
      );
      final els = back.slides.single.elements;
      expect(els.length, 3);
      expect(els[0].role, PhRole.title);
      expect(els[0].text, 'Hello');
      expect(els[0].fontSize, 32);
      expect(els[0].vAlign, VAlign.middle);
      expect(els[1].shape, ShapeType.ellipse);
      expect(els[1].fill, const SlideColor.slot(ThemeSlots.accent1));
      expect(els[1].stroke?.value, isNotNull);
      expect(els[2].shape, ShapeType.arrow);
      expect(els[2].stroke, const SlideColor.fixed(Color(0xFFFF0000)));
      // Mirrored left to right with the head at the path's end (bottom-left):
      // our arrow runs bottom-left to top-right, turned around.
      expect(els[2].flip, isTrue);
      expect(els[2].rotation, 180);
      final (from, to) = els[2].lineEnds;
      final c = els[2].frame.center;
      expect(rotateAround(to, c, 180).dx, lessThan(rotateAround(from, c, 180).dx));
      expect(rotateAround(to, c, 180).dy, greaterThan(rotateAround(from, c, 180).dy));
    });

    test('reads image sizes from PNG and JPEG headers', () {
      final im = img.Image(width: 37, height: 21);
      expect(DeckPptx.imageSize(Uint8List.fromList(img.encodePng(im))), const Size(37, 21));
      expect(DeckPptx.imageSize(Uint8List.fromList(img.encodeJpg(im))), const Size(37, 21));
      expect(DeckPptx.imageSize(Uint8List.fromList([1, 2, 3])), isNull);
    });
  });
}
