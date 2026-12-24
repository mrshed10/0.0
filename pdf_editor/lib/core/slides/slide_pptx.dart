import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../arabic/bidi.dart';
import '../arabic/text_spec.dart';
import '../fonts/font_manager.dart';
import '../office/ooxml.dart';
import '../pdf/pdf_stamp_service.dart';
import 'slide_model.dart';

/// Reads and writes PowerPoint (.pptx) files for the presentation editor.
///
/// Theme colours are written as scheme colours and the theme's fonts as the
/// major / minor fonts, so the deck keeps its theme in PowerPoint. Groups,
/// rotation, gradient and picture backgrounds, bullets and right-to-left
/// paragraphs survive the round trip.
abstract final class DeckPptx {
  static const emu = 12700;

  static const _nsA = 'http://schemas.openxmlformats.org/drawingml/2006/main';
  static const _nsR = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _nsP = 'http://schemas.openxmlformats.org/presentationml/2006/main';
  static const _ns = 'xmlns:a="$_nsA" xmlns:r="$_nsR" xmlns:p="$_nsP"';
  static const _relNs = 'http://schemas.openxmlformats.org/package/2006/relationships';
  static const _rt = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _xmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>\n';

  /// PowerPoint's names for the built-in fonts.
  static const _faces = {
    'amiri': 'Amiri',
    'naskh': 'Noto Naskh Arabic',
    'sans_ar': 'Noto Sans Arabic',
    'cairo': 'Cairo',
    'tajawal': 'Tajawal',
  };

  static String typeface(String fontId) {
    final known = _faces[fontId];
    if (known != null) return known;
    final f = FontManager.instance.byId(fontId);
    return f.id == fontId ? f.displayName : 'Arial';
  }

  /// The font id for a typeface name, or null when it is not one of ours.
  static String? fontIdFor(String? face) {
    if (face == null || face.isEmpty || face.startsWith('+')) return null;
    final f = face.toLowerCase();
    for (final e in _faces.entries) {
      if (e.value.toLowerCase() == f) return e.key;
    }
    if (f.contains('amiri')) return 'amiri';
    if (f.contains('naskh')) return 'naskh';
    if (f.contains('cairo')) return 'cairo';
    if (f.contains('tajawal')) return 'tajawal';
    for (final u in FontManager.instance.userFonts) {
      if (u.displayName.toLowerCase() == f) return u.id;
    }
    return null;
  }

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      // Control characters are not allowed in XML 1.0.
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static int _e(double pt) => (pt * emu).round();

  static String _hex(Color c) => (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  static const _schemeOf = {
    ThemeSlots.bg: 'bg1',
    ThemeSlots.bg2: 'bg2',
    ThemeSlots.text: 'tx1',
    ThemeSlots.text2: 'tx2',
    ThemeSlots.accent1: 'accent1',
    ThemeSlots.accent2: 'accent2',
    ThemeSlots.accent3: 'accent3',
    ThemeSlots.accent4: 'accent4',
  };

  static String _clr(SlideColor c, {double alpha = 1}) {
    final a = alpha < 1 ? '<a:alpha val="${(alpha * 100000).round()}"/>' : '';
    if (c.slot != null) return '<a:schemeClr val="${_schemeOf[c.slot] ?? 'tx1'}">$a</a:schemeClr>';
    final v = c.value!;
    final total = v.a * alpha;
    final aa = total < 1 ? '<a:alpha val="${(total * 100000).round()}"/>' : '';
    return '<a:srgbClr val="${_hex(v)}">$aa</a:srgbClr>';
  }

  static String _solid(SlideColor c, {double alpha = 1}) => '<a:solidFill>${_clr(c, alpha: alpha)}</a:solidFill>';

  // ================================================================ export

  static Future<Uint8List> export(Deck d) async {
    final files = <String, List<int>>{};
    void put(String name, String xml) => files[name] = utf8.encode(xml);
    final media = <String, String>{}; // source path -> ppt/media name
    final mediaBytes = <String, Uint8List>{};
    final sizes = <String, Size?>{};

    Future<String?> addMedia(String? path) async {
      if (path == null) return null;
      if (media.containsKey(path)) return media[path];
      final f = File(path);
      if (!f.existsSync()) return null;
      var bytes = await f.readAsBytes();
      final isJpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;
      final isPng = bytes.length > 8 && bytes[0] == 0x89 && bytes[1] == 0x50;
      if (!isJpeg && !isPng) bytes = await PdfStampService.imageBytesForPdf(bytes);
      final ext = bytes[0] == 0xFF ? 'jpeg' : 'png';
      final name = 'image${media.length + 1}.$ext';
      media[path] = name;
      mediaBytes[name] = bytes;
      sizes[path] = imageSize(bytes);
      return name;
    }

    final slideXml = <String>[];
    final slideRels = <String>[];
    for (final s in d.slides) {
      final rels = <String>[
        '<Relationship Id="rId1" Type="$_rt/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>',
      ];
      Future<String?> rel(String? path) async {
        final m = await addMedia(path);
        if (m == null) return null;
        final id = 'rId${rels.length + 1}';
        rels.add('<Relationship Id="$id" Type="$_rt/image" Target="../media/$m"/>');
        return id;
      }

      slideXml.add(await _slide(d, s, rel, sizes));
      slideRels.add('$_xmlHead<Relationships xmlns="$_relNs">${rels.join()}</Relationships>');
    }

    final exts = {for (final m in media.values) m.split('.').last};
    put('[Content_Types].xml', '''$_xmlHead<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
${[for (final x in exts) '<Default Extension="$x" ContentType="image/$x"/>'].join()}
<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
<Override PartName="/ppt/presProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presProps+xml"/>
<Override PartName="/ppt/viewProps.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.viewProps+xml"/>
<Override PartName="/ppt/tableStyles.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.tableStyles+xml"/>
${[for (var i = 1; i <= d.slides.length; i++) '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>'].join()}
<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
</Types>''');
    put('_rels/.rels', '''$_xmlHead<Relationships xmlns="$_relNs">
<Relationship Id="rId1" Type="$_rt/officeDocument" Target="ppt/presentation.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="$_rt/extended-properties" Target="docProps/app.xml"/>
</Relationships>''');
    final now = DateTime.now().toUtc().toIso8601String().split('.').first;
    put(
      'docProps/core.xml',
      '''$_xmlHead<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
<dc:title>${_esc(d.title)}</dc:title>
<dcterms:created xsi:type="dcterms:W3CDTF">${now}Z</dcterms:created>
<dcterms:modified xsi:type="dcterms:W3CDTF">${now}Z</dcterms:modified>
</cp:coreProperties>''',
    );
    put(
      'docProps/app.xml',
      '''$_xmlHead<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties"><Application>Arabic PDF Editor</Application><Slides>${d.slides.length}</Slides></Properties>''',
    );

    final sldIds = [for (var i = 0; i < d.slides.length; i++) '<p:sldId id="${256 + i}" r:id="rId${10 + i}"/>'].join();
    put('ppt/presentation.xml', '''$_xmlHead<p:presentation $_ns saveSubsetFonts="1"${d.rtl ? ' rtl="1"' : ''}>
<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
<p:sldIdLst>$sldIds</p:sldIdLst>
<p:sldSz cx="${_e(d.width)}" cy="${_e(d.height)}"/>
<p:notesSz cx="6858000" cy="9144000"/>
</p:presentation>''');
    put('ppt/_rels/presentation.xml.rels', '''$_xmlHead<Relationships xmlns="$_relNs">
<Relationship Id="rId1" Type="$_rt/slideMaster" Target="slideMasters/slideMaster1.xml"/>
<Relationship Id="rId2" Type="$_rt/theme" Target="theme/theme1.xml"/>
<Relationship Id="rId3" Type="$_rt/presProps" Target="presProps.xml"/>
<Relationship Id="rId4" Type="$_rt/viewProps" Target="viewProps.xml"/>
<Relationship Id="rId5" Type="$_rt/tableStyles" Target="tableStyles.xml"/>
${[for (var i = 0; i < d.slides.length; i++) '<Relationship Id="rId${10 + i}" Type="$_rt/slide" Target="slides/slide${i + 1}.xml"/>'].join()}
</Relationships>''');
    put('ppt/presProps.xml', '$_xmlHead<p:presentationPr $_ns/>');
    put('ppt/viewProps.xml', '$_xmlHead<p:viewPr $_ns><p:gridSpacing cx="76200" cy="76200"/></p:viewPr>');
    put(
      'ppt/tableStyles.xml',
      '$_xmlHead<a:tblStyleLst xmlns:a="$_nsA" def="{5C22544A-7EE6-4342-B048-85BDC9FD1C3A}"/>',
    );

    const emptyTree =
        '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>';
    final masterBg = d.theme.gradient
        ? _grad(const SlideColor.slot(ThemeSlots.bg), const SlideColor.slot(ThemeSlots.bg2), 90)
        : _solid(const SlideColor.slot(ThemeSlots.bg));
    final algn = d.rtl ? ' algn="r" rtl="1"' : '';
    put('ppt/slideMasters/slideMaster1.xml', '''$_xmlHead<p:sldMaster $_ns>
<p:cSld><p:bg><p:bgPr>$masterBg<a:effectLst/></p:bgPr></p:bg><p:spTree>$emptyTree</p:spTree></p:cSld>
<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>
<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
<p:txStyles>
<p:titleStyle><a:lvl1pPr$algn><a:defRPr sz="4000"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mj-lt"/><a:cs typeface="+mj-cs"/></a:defRPr></a:lvl1pPr></p:titleStyle>
<p:bodyStyle><a:lvl1pPr$algn><a:defRPr sz="2400"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/><a:cs typeface="+mn-cs"/></a:defRPr></a:lvl1pPr></p:bodyStyle>
<p:otherStyle><a:lvl1pPr$algn><a:defRPr sz="1800"><a:solidFill><a:schemeClr val="tx1"/></a:solidFill><a:latin typeface="+mn-lt"/><a:cs typeface="+mn-cs"/></a:defRPr></a:lvl1pPr></p:otherStyle>
</p:txStyles>
</p:sldMaster>''');
    put('ppt/slideMasters/_rels/slideMaster1.xml.rels', '''$_xmlHead<Relationships xmlns="$_relNs">
<Relationship Id="rId1" Type="$_rt/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
<Relationship Id="rId2" Type="$_rt/theme" Target="../theme/theme1.xml"/>
</Relationships>''');
    put('ppt/slideLayouts/slideLayout1.xml', '''$_xmlHead<p:sldLayout $_ns type="blank" preserve="1">
<p:cSld name="Blank"><p:spTree>$emptyTree</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sldLayout>''');
    put('ppt/slideLayouts/_rels/slideLayout1.xml.rels', '''$_xmlHead<Relationships xmlns="$_relNs">
<Relationship Id="rId1" Type="$_rt/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
</Relationships>''');
    put('ppt/theme/theme1.xml', _themeXml(d.theme));
    for (final (i, xml) in slideXml.indexed) {
      put('ppt/slides/slide${i + 1}.xml', xml);
      put('ppt/slides/_rels/slide${i + 1}.xml.rels', slideRels[i]);
    }
    for (final e in mediaBytes.entries) {
      files['ppt/media/${e.key}'] = e.value;
    }

    final a = Archive();
    // [Content_Types].xml goes first, as Office writes it.
    for (final name in ['[Content_Types].xml', ...files.keys.where((k) => k != '[Content_Types].xml')]) {
      a.addFile(ArchiveFile.bytes(name, files[name]!));
    }
    return Uint8List.fromList(ZipEncoder().encode(a));
  }

  static String _grad(SlideColor a, SlideColor b, double angle) =>
      '<a:gradFill rotWithShape="1"><a:gsLst><a:gs pos="0">${_clr(a)}</a:gs><a:gs pos="100000">${_clr(b)}</a:gs></a:gsLst>'
      '<a:lin ang="${((angle % 360) * 60000).round()}" scaled="0"/></a:gradFill>';

  static String _themeXml(DeckTheme t) {
    String c(String slot) => '<a:srgbClr val="${_hex(t.color(slot))}"/>';
    Color mix(Color a, Color b) => Color.lerp(a, b, 0.5)!;
    final a5 = _hex(mix(t.color(ThemeSlots.accent1), t.color(ThemeSlots.accent3)));
    final a6 = _hex(mix(t.color(ThemeSlots.accent2), t.color(ThemeSlots.accent4)));
    final major = _esc(typeface(t.titleFont)), minor = _esc(typeface(t.bodyFont));
    const fills =
        '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>';
    const lines =
        '<a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>';
    const effects =
        '<a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle>';
    return '''$_xmlHead<a:theme xmlns:a="$_nsA" name="Arabic PDF Editor ${t.id}">
<a:themeElements>
<a:clrScheme name="${t.id}"><a:dk1>${c(ThemeSlots.text)}</a:dk1><a:lt1>${c(ThemeSlots.bg)}</a:lt1><a:dk2>${c(ThemeSlots.text2)}</a:dk2><a:lt2>${c(ThemeSlots.bg2)}</a:lt2>
<a:accent1>${c(ThemeSlots.accent1)}</a:accent1><a:accent2>${c(ThemeSlots.accent2)}</a:accent2><a:accent3>${c(ThemeSlots.accent3)}</a:accent3><a:accent4>${c(ThemeSlots.accent4)}</a:accent4>
<a:accent5><a:srgbClr val="$a5"/></a:accent5><a:accent6><a:srgbClr val="$a6"/></a:accent6><a:hlink>${c(ThemeSlots.accent1)}</a:hlink><a:folHlink>${c(ThemeSlots.accent2)}</a:folHlink></a:clrScheme>
<a:fontScheme name="${t.id}"><a:majorFont><a:latin typeface="$major"/><a:ea typeface=""/><a:cs typeface="$major"/></a:majorFont><a:minorFont><a:latin typeface="$minor"/><a:ea typeface=""/><a:cs typeface="$minor"/></a:minorFont></a:fontScheme>
<a:fmtScheme name="${t.id}"><a:fillStyleLst>$fills</a:fillStyleLst><a:lnStyleLst>$lines</a:lnStyleLst><a:effectStyleLst>$effects</a:effectStyleLst><a:bgFillStyleLst>$fills</a:bgFillStyleLst></a:fmtScheme>
</a:themeElements>
<a:objectDefaults/><a:extraClrSchemeLst/>
</a:theme>''';
  }

  static Future<String> _slide(Deck d, Slide s, Future<String?> Function(String?) rel, Map<String, Size?> sizes) async {
    final buf = StringBuffer();
    var nextId = 2;
    final bg = s.background;
    String? bgXml;
    switch (bg.kind) {
      case BgKind.theme:
        bgXml = null;
      case BgKind.solid:
        bgXml = _solid(bg.color);
      case BgKind.gradient:
        bgXml = _grad(bg.color, bg.color2, bg.angle);
      case BgKind.image:
        final id = await rel(bg.imagePath);
        if (id == null) {
          bgXml = _solid(bg.color);
        } else {
          // Cover the slide: crop the picture to the slide's proportions.
          final sz = sizes[bg.imagePath];
          var crop = '';
          if (sz != null && !sz.isEmpty) {
            final cover = _coverCrop(sz, d.size);
            crop = '<a:srcRect l="${cover.$1}" t="${cover.$2}" r="${cover.$1}" b="${cover.$2}"/>';
          }
          bgXml =
              '<a:blipFill dpi="0" rotWithShape="1"><a:blip r:embed="$id"/>$crop<a:stretch><a:fillRect/></a:stretch></a:blipFill>';
        }
    }
    buf.write('$_xmlHead<p:sld $_ns><p:cSld>');
    if (bgXml != null) buf.write('<p:bg><p:bgPr>$bgXml<a:effectLst/></p:bgPr></p:bg>');
    buf.write(
      '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
      '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>',
    );
    if (bg.kind == BgKind.image && bg.dim > 0) {
      buf.write(
        '<p:sp><p:nvSpPr><p:cNvPr id="${nextId++}" name="Dim"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr>'
        '<a:xfrm><a:off x="0" y="0"/><a:ext cx="${_e(d.width)}" cy="${_e(d.height)}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        '<a:solidFill><a:srgbClr val="000000"><a:alpha val="${(bg.dim * 100000).round()}"/></a:srgbClr></a:solidFill><a:ln><a:noFill/></a:ln></p:spPr></p:sp>',
      );
    }
    // Consecutive elements of one group go into one group shape.
    var i = 0;
    final els = [
      for (final e in s.elements)
        if (!(e.isPlaceholder && e.text.trim().isEmpty)) e,
    ];
    while (i < els.length) {
      final g = els[i].group;
      var j = i + 1;
      if (g != null) {
        while (j < els.length && els[j].group == g) {
          j++;
        }
      }
      if (g != null && j - i > 1) {
        Rect? b;
        for (final e in els.sublist(i, j)) {
          b = b == null ? e.frame : b.expandToInclude(e.frame);
        }
        final xf =
            '<a:off x="${_e(b!.left)}" y="${_e(b.top)}"/><a:ext cx="${_e(b.width)}" cy="${_e(b.height)}"/>'
            '<a:chOff x="${_e(b.left)}" y="${_e(b.top)}"/><a:chExt cx="${_e(b.width)}" cy="${_e(b.height)}"/>';
        buf.write(
          '<p:grpSp><p:nvGrpSpPr><p:cNvPr id="${nextId++}" name="Group ${nextId - 1}"/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
          '<p:grpSpPr><a:xfrm>$xf</a:xfrm></p:grpSpPr>',
        );
        for (final e in els.sublist(i, j)) {
          buf.write(await _el(d, e, nextId++, rel));
        }
        buf.write('</p:grpSp>');
      } else {
        for (final e in els.sublist(i, j)) {
          buf.write(await _el(d, e, nextId++, rel));
        }
      }
      i = j;
    }
    buf.write('</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>');
    return buf.toString();
  }

  /// srcRect insets (1/1000 %) that crop [img] to the proportions of [box].
  static (int, int) _coverCrop(Size img, Size box) {
    final ri = img.width / img.height, rb = box.width / box.height;
    if (ri > rb) {
      final keep = rb / ri;
      return (((1 - keep) / 2 * 100000).round(), 0);
    }
    final keep = ri / rb;
    return (0, ((1 - keep) / 2 * 100000).round());
  }

  static String _xfrm(SlideEl e, {bool flipV = false}) {
    final rot = e.rotation == 0 ? '' : ' rot="${((e.rotation % 360) * 60000).round()}"';
    final fv = flipV ? ' flipV="1"' : '';
    final f = e.frame;
    return '<a:xfrm$rot$fv><a:off x="${_e(f.left)}" y="${_e(f.top)}"/><a:ext cx="${_e(math.max(0, f.width))}" cy="${_e(math.max(0, f.height))}"/></a:xfrm>';
  }

  static String _ln(SlideEl e, {String extra = '', SlideColor? fallback}) {
    final c = e.stroke ?? fallback;
    if (c == null || (e.strokeWidth <= 0 && fallback == null)) return '<a:ln><a:noFill/></a:ln>';
    final w = e.strokeWidth <= 0 ? 2.0 : e.strokeWidth;
    return '<a:ln w="${_e(w)}">${_solid(c, alpha: e.opacity)}<a:round/>$extra</a:ln>';
  }

  static String _roleName(SlideEl e, int id) => switch (e.role) {
    PhRole.title => 'Title $id',
    PhRole.subtitle => 'Subtitle $id',
    PhRole.headA || PhRole.headB => 'Heading $id',
    PhRole.body || PhRole.bodyA || PhRole.bodyB => 'Content $id',
    null => switch (e.kind) {
      ElKind.text => 'TextBox $id',
      ElKind.image => 'Picture $id',
      ElKind.shape => 'Shape $id',
    },
  };

  static Future<String> _el(Deck d, SlideEl e, int id, Future<String?> Function(String?) rel) async {
    final name = _roleName(e, id);
    switch (e.kind) {
      case ElKind.image:
        final rid = await rel(e.imagePath);
        if (rid == null) return '';
        final alpha = e.opacity < 1 ? '<a:alphaModFix amt="${(e.opacity * 100000).round()}"/>' : '';
        return '<p:pic><p:nvPicPr><p:cNvPr id="$id" name="$name"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
            '<p:blipFill><a:blip r:embed="$rid">$alpha</a:blip><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
            '<p:spPr>${_xfrm(e)}<a:prstGeom prst="rect"><a:avLst/></a:prstGeom>${e.stroke != null && e.strokeWidth > 0 ? _ln(e) : ''}</p:spPr></p:pic>';
      case ElKind.shape when e.isLinear:
        final tail = e.shape == ShapeType.arrow ? '<a:tailEnd type="triangle" w="med" len="med"/>' : '';
        return '<p:cxnSp><p:nvCxnSpPr><p:cNvPr id="$id" name="$name"/><p:cNvCxnSpPr/><p:nvPr/></p:nvCxnSpPr>'
            '<p:spPr>${_xfrm(e, flipV: e.flip)}<a:prstGeom prst="${e.shape == ShapeType.arrow ? 'straightConnector1' : 'line'}"><a:avLst/></a:prstGeom>'
            '${_ln(e, extra: tail, fallback: e.color)}</p:spPr></p:cxnSp>';
      case ElKind.shape || ElKind.text:
        final prst = e.kind == ElKind.text
            ? 'rect'
            : switch (e.shape) {
                ShapeType.roundRect => 'roundRect',
                ShapeType.ellipse => 'ellipse',
                ShapeType.triangle => 'triangle',
                ShapeType.diamond => 'diamond',
                _ => 'rect',
              };
        final fill = e.fill == null ? '<a:noFill/>' : _solid(e.fill!, alpha: e.opacity);
        final txBox = e.kind == ElKind.text ? ' txBox="1"' : '';
        return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr$txBox/><p:nvPr/></p:nvSpPr>'
            '<p:spPr>${_xfrm(e)}<a:prstGeom prst="$prst"><a:avLst/></a:prstGeom>$fill${_ln(e)}</p:spPr>'
            '${_txBody(d, e)}</p:sp>';
    }
  }

  static String _txBody(Deck d, SlideEl e) {
    final ins = _e(SlideEl.inset);
    final anchor = switch (e.vAlign) {
      VAlign.top => 't',
      VAlign.middle => 'ctr',
      VAlign.bottom => 'b',
    };
    final buf = StringBuffer(
      '<p:txBody><a:bodyPr wrap="square" lIns="$ins" tIns="$ins" rIns="$ins" bIns="$ins" anchor="$anchor" rtlCol="0"><a:noAutofit/></a:bodyPr><a:lstStyle/>',
    );
    final face = _esc(typeface(e.fontFor(d.theme)));
    final sz = (e.fontSize * 100).round();
    final rPr =
        '<a:rPr lang="${d.rtl ? 'ar-SA' : 'en-US'}" sz="$sz"${e.bold ? ' b="1"' : ''} dirty="0">${_solid(e.color, alpha: e.opacity)}'
        '<a:latin typeface="$face"/><a:cs typeface="$face"/></a:rPr>';
    final lines = e.text.isEmpty ? [''] : e.text.split('\n');
    for (final line in lines) {
      final rtl = switch (e.dir) {
        TextDir.rtl => true,
        TextDir.ltr => false,
        TextDir.auto => (Bidi.firstStrong(line) ?? (d.rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl,
      };
      final algn = switch (e.align) {
        TextAlignX.center => 'ctr',
        TextAlignX.start => rtl ? 'r' : 'l',
        TextAlignX.end => rtl ? 'l' : 'r',
      };
      final bullet = e.bullets && line.trim().isNotEmpty
          ? '<a:buFont typeface="Arial"/><a:buChar char="•"/>'
          : '<a:buNone/>';
      final marg = e.bullets ? ' marL="285750" indent="-285750"' : '';
      final lh = '<a:lnSpc><a:spcPct val="${(e.lineHeight * 100000).round()}"/></a:lnSpc>';
      buf.write('<a:p><a:pPr$marg algn="$algn" rtl="${rtl ? 1 : 0}">$lh$bullet</a:pPr>');
      if (line.isNotEmpty) buf.write('<a:r>$rPr<a:t>${_esc(line)}</a:t></a:r>');
      buf.write('<a:endParaRPr lang="${d.rtl ? 'ar-SA' : 'en-US'}" sz="$sz" dirty="0"/></a:p>');
    }
    buf.write('</p:txBody>');
    return buf.toString();
  }

  /// Pixel size of a PNG or JPEG.
  static Size? imageSize(Uint8List b) {
    if (b.length > 24 && b[0] == 0x89 && b[1] == 0x50) {
      final bd = ByteData.sublistView(b);
      return Size(bd.getUint32(16).toDouble(), bd.getUint32(20).toDouble());
    }
    if (b.length > 4 && b[0] == 0xFF && b[1] == 0xD8) {
      var i = 2;
      while (i + 9 < b.length) {
        if (b[i] != 0xFF) {
          i++;
          continue;
        }
        final m = b[i + 1];
        if (m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC) {
          final h = b[i + 5] << 8 | b[i + 6];
          final w = b[i + 7] << 8 | b[i + 8];
          return Size(w.toDouble(), h.toDouble());
        }
        final len = b[i + 2] << 8 | b[i + 3];
        i += 2 + len;
      }
    }
    return null;
  }

  // ================================================================ import

  static Future<Deck> read(
    Uint8List bytes, {
    required String id,
    required String title,
    required String Function() newId,
    required Future<String> Function(String name, Uint8List bytes) saveImage,
  }) => _Reader(newId, saveImage).read(bytes, id, title);
}

class _Xf {
  const _Xf(this.sx, this.sy, this.tx, this.ty);
  static const identity = _Xf(1 / DeckPptx.emu, 1 / DeckPptx.emu, 0, 0);
  final double sx, sy, tx, ty;
  Rect map(double x, double y, double w, double h) => Rect.fromLTWH(tx + x * sx, ty + y * sy, w * sx, h * sy);
}

class _Reader {
  _Reader(this.newId, this.saveImage);
  final String Function() newId;
  final Future<String> Function(String name, Uint8List bytes) saveImage;

  late OoxmlPackage _pkg;
  final _scheme = <String, Color>{};
  final _imageCache = <String, String>{};
  late DeckTheme _theme;

  static const _slotOf = {
    'bg1': ThemeSlots.bg,
    'lt1': ThemeSlots.bg,
    'bg2': ThemeSlots.bg2,
    'lt2': ThemeSlots.bg2,
    'tx1': ThemeSlots.text,
    'dk1': ThemeSlots.text,
    'tx2': ThemeSlots.text2,
    'dk2': ThemeSlots.text2,
    'accent1': ThemeSlots.accent1,
    'accent2': ThemeSlots.accent2,
    'accent3': ThemeSlots.accent3,
    'accent4': ThemeSlots.accent4,
  };
  static const _images = {'.png', '.jpg', '.jpeg', '.gif', '.bmp', '.webp'};

  Future<Deck> read(Uint8List bytes, String id, String title) async {
    _pkg = OoxmlPackage.decode(bytes);
    final pres = _pkg.xml('ppt/presentation.xml');
    if (pres == null) throw const OfficeFormatException('missing ppt/presentation.xml');
    final sz = pres.el('sldSz');
    final w = (double.tryParse(sz?.at('cx') ?? '') ?? 9144000) / DeckPptx.emu;
    final h = (double.tryParse(sz?.at('cy') ?? '') ?? 6858000) / DeckPptx.emu;
    final rels = _pkg.rels('ppt/presentation.xml');
    final slides = [
      for (final s in pres.el('sldIdLst')?.els('sldId') ?? const <XmlElement>[])
        if (rels[s.rid ?? ''] != null) rels[s.rid]!,
    ];
    if (slides.isEmpty) throw const OfficeFormatException('no slides');
    _theme = DeckTheme.preset('office');
    final first = _relOfType(slides.first, 'slideLayout');
    final master = first == null ? null : _relOfType(first, 'slideMaster');
    if (master != null) _readTheme(master);
    var rtl = pres.at('rtl') == '1';
    final deck = Deck(id: id, title: title, updated: DateTime.now(), width: w, height: h, theme: _theme, rtl: rtl);
    var arabic = 0, latin = 0;
    for (final path in slides) {
      final x = _pkg.xml(path);
      if (x == null) continue;
      final s = await _slide(path, x, deck);
      deck.slides.add(s);
      for (final e in s.elements) {
        if (e.text.isEmpty) continue;
        mostlyArabic(e.text) ? arabic++ : latin++;
      }
    }
    if (!rtl && arabic > latin) rtl = true;
    deck.rtl = rtl;
    return deck;
  }

  String? _relOfType(String part, String type) {
    final dir = p.posix.dirname(part);
    final root = _pkg.xml(p.posix.join(dir, '_rels', '${p.posix.basename(part)}.rels'));
    for (final r in root?.els('Relationship') ?? const <XmlElement>[]) {
      if ((r.at('Type') ?? '').endsWith('/$type')) {
        final t = r.at('Target')!;
        return t.startsWith('/') ? t.substring(1) : p.posix.normalize(p.posix.join(dir, t));
      }
    }
    return null;
  }

  void _readTheme(String masterPath) {
    final themePath = _relOfType(masterPath, 'theme');
    final theme = themePath == null ? null : _pkg.xml(themePath);
    final scheme = theme?.all('clrScheme').firstOrNull;
    for (final c in scheme?.childElements ?? const <XmlElement>[]) {
      final v = c.el('srgbClr')?.at('val') ?? c.el('sysClr')?.at('lastClr');
      final n = hexColor(v);
      if (n != null) _scheme[c.localName] = Color(n);
    }
    final name = theme?.at('name') ?? '';
    final ours = name.startsWith('Arabic PDF Editor ') ? name.substring(18) : 'custom';
    final colors = <String, Color>{};
    for (final (k, slot) in [
      ('lt1', ThemeSlots.bg),
      ('lt2', ThemeSlots.bg2),
      ('dk1', ThemeSlots.text),
      ('dk2', ThemeSlots.text2),
      ('accent1', ThemeSlots.accent1),
      ('accent2', ThemeSlots.accent2),
      ('accent3', ThemeSlots.accent3),
      ('accent4', ThemeSlots.accent4),
    ]) {
      colors[slot] = _scheme[k] ?? _theme.color(slot);
    }
    final fonts = theme?.all('fontScheme').firstOrNull;
    String? face(String which) {
      final f = fonts?.el(which);
      final cs = f?.el('cs')?.at('typeface');
      return (cs == null || cs.isEmpty) ? f?.el('latin')?.at('typeface') : cs;
    }

    final master = _pkg.xml(masterPath);
    final grad = master?.el('cSld')?.el('bg')?.el('bgPr')?.el('gradFill') != null;
    _theme = DeckTheme(
      id: ours,
      colors: colors,
      titleFont: DeckPptx.fontIdFor(face('majorFont')) ?? 'cairo',
      bodyFont: DeckPptx.fontIdFor(face('minorFont')) ?? 'naskh',
      gradient: grad,
    );
  }

  // ------------------------------------------------------------ colour

  /// A colour element's parent (solidFill, gs, fontRef…) as a slide colour.
  SlideColor? _color(XmlElement? parent) {
    if (parent == null) return null;
    final srgb = parent.el('srgbClr');
    if (srgb != null) {
      final n = hexColor(srgb.at('val'));
      if (n == null) return null;
      return SlideColor.fixed(_alpha(Color(n), srgb));
    }
    final sc = parent.el('schemeClr');
    if (sc != null) {
      final v = sc.at('val') ?? 'tx1';
      final mods = sc.childElements.where((c) => c.localName != 'alpha').isNotEmpty;
      final slot = _slotOf[v];
      if (slot != null && !mods && sc.el('alpha') == null) return SlideColor.slot(slot);
      final key = switch (v) {
        'tx1' => 'dk1',
        'bg1' => 'lt1',
        'tx2' => 'dk2',
        'bg2' => 'lt2',
        'phClr' => 'accent1',
        _ => v,
      };
      final base = _scheme[key];
      if (base == null) return slot == null ? null : SlideColor.slot(slot);
      return SlideColor.fixed(_alpha(_mods(base, sc), sc));
    }
    final sys = parent.el('sysClr')?.at('lastClr');
    final n = hexColor(sys);
    return n == null ? null : SlideColor.fixed(Color(n));
  }

  Color _alpha(Color c, XmlElement node) {
    final a = double.tryParse(node.el('alpha')?.at('val') ?? '');
    return a == null ? c : c.withValues(alpha: (a / 100000).clamp(0.0, 1.0));
  }

  /// lumMod / lumOff / tint / shade, applied roughly.
  Color _mods(Color base, XmlElement node) {
    double v(String n, double d) => (double.tryParse(node.el(n)?.at('val') ?? '') ?? d) / 100000;
    final mod = v('lumMod', 100000), off = v('lumOff', 0);
    var c = base;
    if (mod != 1 || off != 0) {
      double ch(double x) => (x * mod + off).clamp(0.0, 1.0);
      c = Color.from(alpha: 1, red: ch(c.r), green: ch(c.g), blue: ch(c.b));
    }
    if (node.el('tint') != null) c = Color.lerp(const Color(0xFFFFFFFF), c, v('tint', 100000))!;
    if (node.el('shade') != null) c = Color.lerp(const Color(0xFF000000), c, v('shade', 100000))!;
    return c;
  }

  // ------------------------------------------------------------ slides

  Future<Slide> _slide(String path, XmlElement slide, Deck deck) async {
    final layoutPath = _relOfType(path, 'slideLayout');
    final layout = layoutPath == null ? null : _pkg.xml(layoutPath);
    final masterPath = layoutPath == null ? null : _relOfType(layoutPath, 'slideMaster');
    final master = masterPath == null ? null : _pkg.xml(masterPath);
    final s = Slide(id: newId());
    // Background: the slide's own, else the layout's, else the theme's.
    final sources = [(slide, path), (layout, layoutPath), (master, masterPath)];
    for (final (i, (src, srcPath)) in sources.indexed) {
      final bg = src?.el('cSld')?.el('bg');
      if (bg == null) continue;
      final pr = bg.el('bgPr');
      if (i == 2 && pr?.el('blipFill') == null) break; // master colour = the theme's
      if (pr == null) break;
      await _background(s.background, pr, srcPath!);
      break;
    }
    final tree = slide.el('cSld')?.el('spTree');
    if (tree != null) {
      final ctx = _Ctx(_pkg.rels(path), [layout, master]);
      await _tree(tree, _Xf.identity, ctx, s, null);
    }
    // A picture background's dark veil comes back as the dim setting.
    if (s.background.kind == BgKind.image && s.elements.isNotEmpty) {
      final f = s.elements.first;
      if (f.kind == ElKind.shape &&
          f.text.isEmpty &&
          f.frame.left.abs() < 1 &&
          f.frame.top.abs() < 1 &&
          (f.frame.width - deck.width).abs() < 1 &&
          f.fill?.value != null &&
          (f.fill!.value!.toARGB32() & 0xFFFFFF) == 0) {
        s.background.dim = f.fill!.value!.a;
        s.elements.removeAt(0);
      }
    }
    return s;
  }

  Future<void> _background(SlideBackground b, XmlElement pr, String part) async {
    final solid = pr.el('solidFill');
    final grad = pr.el('gradFill');
    final blip = pr.el('blipFill');
    if (solid != null) {
      b
        ..kind = BgKind.solid
        ..color = _color(solid) ?? const SlideColor.slot(ThemeSlots.bg);
    } else if (grad != null) {
      final stops = grad.el('gsLst')?.els('gs').toList() ?? const [];
      b
        ..kind = BgKind.gradient
        ..color = (stops.isEmpty ? null : _color(stops.first)) ?? const SlideColor.slot(ThemeSlots.bg)
        ..color2 = (stops.isEmpty ? null : _color(stops.last)) ?? const SlideColor.slot(ThemeSlots.bg2)
        ..angle = (double.tryParse(grad.el('lin')?.at('ang') ?? '') ?? 5400000) / 60000;
    } else if (blip != null) {
      final path = await _image(blip.el('blip')?.at('embed'), _pkg.rels(part));
      if (path != null) {
        b
          ..kind = BgKind.image
          ..imagePath = path;
      }
    }
  }

  Future<String?> _image(String? rid, Map<String, String> rels) async {
    final target = rid == null ? null : rels[rid];
    if (target == null) return null;
    if (_imageCache.containsKey(target)) return _imageCache[target];
    if (!_images.contains(p.posix.extension(target).toLowerCase())) return null;
    final data = _pkg.bytes(target);
    if (data == null) return null;
    return _imageCache[target] = await saveImage(p.posix.basename(target), data);
  }

  Future<void> _tree(XmlElement tree, _Xf xf, _Ctx ctx, Slide s, String? group) async {
    for (final e in tree.childElements) {
      switch (e.localName) {
        case 'sp':
          _shape(e, xf, ctx, s, group);
        case 'cxnSp':
          _shape(e, xf, ctx, s, group, connector: true);
        case 'pic':
          final rect = _xfrm(e.el('spPr')?.el('xfrm'), xf);
          final blip = e.el('blipFill')?.el('blip');
          final path = await _image(blip?.at('embed'), ctx.rels);
          if (rect == null || path == null) break;
          final amt = double.tryParse(blip?.el('alphaModFix')?.at('amt') ?? '');
          final ln = e.el('spPr')?.el('ln');
          s.elements.add(
            SlideEl(
              id: newId(),
              kind: ElKind.image,
              frame: rect,
              rotation: _rot(e.el('spPr')?.el('xfrm')),
              imagePath: path,
              group: group,
              opacity: amt == null ? 1 : (amt / 100000).clamp(0.05, 1.0),
              stroke: ln?.el('noFill') != null ? null : _color(ln?.el('solidFill')),
              strokeWidth: ln?.el('solidFill') == null
                  ? 0
                  : (double.tryParse(ln?.at('w') ?? '') ?? 12700) / DeckPptx.emu,
            ),
          );
        case 'graphicFrame':
          _table(e, xf, s, group);
        case 'grpSp':
          final g = e.el('grpSpPr')?.el('xfrm');
          final off = g?.el('off'), ext = g?.el('ext'), chOff = g?.el('chOff'), chExt = g?.el('chExt');
          // Nested groups join the outer one.
          final gid = group ?? newId();
          if (off == null || ext == null || chOff == null || chExt == null) {
            await _tree(e, xf, ctx, s, gid);
            break;
          }
          double d(XmlElement? n, String a) => double.tryParse(n?.at(a) ?? '') ?? 0;
          final cw = d(chExt, 'cx'), ch = d(chExt, 'cy');
          final kx = cw == 0 ? 1.0 : d(ext, 'cx') / cw, ky = ch == 0 ? 1.0 : d(ext, 'cy') / ch;
          final inner = _Xf(
            xf.sx * kx,
            xf.sy * ky,
            xf.tx + xf.sx * (d(off, 'x') - d(chOff, 'x') * kx),
            xf.ty + xf.sy * (d(off, 'y') - d(chOff, 'y') * ky),
          );
          await _tree(e, inner, ctx, s, gid);
      }
    }
  }

  Rect? _xfrm(XmlElement? xfrm, _Xf xf) {
    final off = xfrm?.el('off'), ext = xfrm?.el('ext');
    if (off == null || ext == null) return null;
    double d(XmlElement n, String a) => double.tryParse(n.at(a) ?? '') ?? 0;
    return xf.map(d(off, 'x'), d(off, 'y'), d(ext, 'cx'), d(ext, 'cy'));
  }

  double _rot(XmlElement? xfrm) => (double.tryParse(xfrm?.at('rot') ?? '') ?? 0) / 60000;

  /// Placeholder geometry and text defaults inherited from the layout / master.
  XmlElement? _inherited(XmlElement ph, _Ctx ctx) {
    final idx = ph.at('idx'), type = ph.at('type') ?? 'body';
    for (final parent in ctx.inherited) {
      for (final cand in parent?.all('sp') ?? const <XmlElement>[]) {
        final cph = cand.el('nvSpPr')?.el('nvPr')?.el('ph');
        if (cph == null) continue;
        final same = (idx != null && cph.at('idx') == idx) || (cph.at('type') ?? 'body') == type;
        if (same && cand.el('spPr')?.el('xfrm') != null) return cand;
      }
    }
    return null;
  }

  void _shape(XmlElement sp, _Xf xf, _Ctx ctx, Slide s, String? group, {bool connector = false}) {
    final spPr = sp.el('spPr');
    final nv = sp.el(connector ? 'nvCxnSpPr' : 'nvSpPr');
    final ph = nv?.el('nvPr')?.el('ph');
    var xfrm = spPr?.el('xfrm');
    XmlElement? inherited;
    if (ph != null) inherited = _inherited(ph, ctx);
    var rect = _xfrm(xfrm, xf);
    if (rect == null && inherited != null) {
      xfrm = inherited.el('spPr')?.el('xfrm');
      rect = _xfrm(xfrm, _Xf.identity);
    }
    if (rect == null) return;
    final geom = spPr?.el('prstGeom')?.at('prst') ?? (connector ? 'line' : 'rect');
    final style = sp.el('style');
    final ln = spPr?.el('ln');
    var stroke = ln?.el('noFill') != null ? null : _color(ln?.el('solidFill'));
    if (ln?.el('noFill') == null && stroke == null && style?.el('lnRef') != null) {
      if ((style!.el('lnRef')!.at('idx') ?? '0') != '0') stroke = _color(style.el('lnRef'));
    }
    var strokeW = (double.tryParse(ln?.at('w') ?? '') ?? 12700) / DeckPptx.emu;
    final linear = connector || geom == 'line' || geom.startsWith('straightConnector') || geom.contains('Connector');
    final name = nv?.el('cNvPr')?.at('name') ?? '';
    if (linear) {
      bool has(String end) => (ln?.el(end)?.at('type') ?? 'none') != 'none';
      final tail = has('tailEnd'), head = has('headEnd');
      final flipV = xfrm?.at('flipV') == '1', flipH = xfrm?.at('flipH') == '1';
      // The path runs top-left to bottom-right; flips mirror it. Our arrows
      // point at the bottom-right corner (or top-right when flipped), so a
      // head at a left corner is reached by turning the line around.
      final anti = flipV != flipH;
      var atStart = flipH;
      if (head && !tail) atStart = !atStart;
      var rot = _rot(xfrm);
      if ((tail || head) && atStart) rot = (rot + 180) % 360;
      s.elements.add(
        SlideEl(
          id: newId(),
          kind: ElKind.shape,
          shape: tail || head ? ShapeType.arrow : ShapeType.line,
          frame: rect,
          rotation: rot,
          stroke: stroke ?? const SlideColor.slot(ThemeSlots.text),
          strokeWidth: strokeW,
          group: group,
          flip: anti,
        ),
      );
      return;
    }
    var fill = spPr?.el('noFill') != null
        ? null
        : _color(spPr?.el('solidFill')) ?? _color(spPr?.el('gradFill')?.el('gsLst')?.els('gs').firstOrNull);
    if (spPr?.el('noFill') == null && fill == null && spPr?.el('solidFill') == null && style?.el('fillRef') != null) {
      if ((style!.el('fillRef')!.at('idx') ?? '0') != '0') fill = _color(style.el('fillRef'));
    }
    final txBox = nv?.el('cNvSpPr')?.at('txBox') == '1';
    final shape = switch (geom) {
      'roundRect' => ShapeType.roundRect,
      'ellipse' => ShapeType.ellipse,
      'triangle' => ShapeType.triangle,
      'diamond' => ShapeType.diamond,
      _ => ShapeType.rect,
    };
    final isText = txBox || ph != null || (shape == ShapeType.rect && fill == null && stroke == null);
    if (stroke == null) strokeW = 0;
    final phType = ph == null ? null : (ph.at('type') ?? 'body');
    final role = switch (phType) {
      'title' || 'ctrTitle' => PhRole.title,
      'subTitle' => PhRole.subtitle,
      null =>
        name.startsWith('Title ')
            ? PhRole.title
            : name.startsWith('Subtitle ')
            ? PhRole.subtitle
            : null,
      _ => null,
    };
    final e = SlideEl(
      id: newId(),
      kind: isText ? ElKind.text : ElKind.shape,
      shape: shape,
      frame: rect,
      rotation: _rot(xfrm),
      fill: fill,
      stroke: stroke,
      strokeWidth: strokeW,
      group: group,
      role: role,
    );
    final body = sp.el('txBody');
    if (body != null) _text(body, e, phType, style, inherited);
    if (e.kind == ElKind.text && e.text.trim().isEmpty && fill == null && stroke == null) return;
    // Our own files mark placeholders by name only; keep a role only for
    // text that is there.
    if (e.text.trim().isEmpty) e.role = null;
    s.elements.add(e);
  }

  void _text(XmlElement body, SlideEl e, String? phType, XmlElement? style, XmlElement? inherited) {
    final bodyPr = body.el('bodyPr');
    e.vAlign = switch (bodyPr?.at('anchor') ??
        inherited?.el('txBody')?.el('bodyPr')?.at('anchor') ??
        (phType == 'ctrTitle' || phType == 'title' ? 'ctr' : 't')) {
      'ctr' => VAlign.middle,
      'b' => VAlign.bottom,
      _ => VAlign.top,
    };
    final placeholderBullets = phType == 'body' || phType == 'obj';
    final fallback = switch (phType) {
      'ctrTitle' => 40.0,
      'title' => 32.0,
      'subTitle' => 20.0,
      'body' || 'obj' => 20.0,
      _ => 18.0,
    };
    final lines = <String>[];
    double? size;
    var allBold = true, anyRun = false, rtl = false, bullets = false;
    SlideColor? color;
    String? algn, face;
    double? lh;
    for (final para in body.els('p')) {
      final pPr = para.el('pPr');
      algn ??= pPr?.at('algn');
      if (pPr?.at('rtl') == '1') rtl = true;
      final pct = double.tryParse(pPr?.el('lnSpc')?.el('spcPct')?.at('val') ?? '');
      if (pct != null) lh ??= pct / 100000;
      final buf = StringBuffer();
      for (final r in para.childElements) {
        if (r.localName == 'r' || r.localName == 'fld') {
          final rPr = r.el('rPr');
          final txt = r.el('t')?.innerText ?? '';
          if (txt.isEmpty) continue;
          anyRun = true;
          size ??= (double.tryParse(rPr?.at('sz') ?? '') ?? 0) / 100;
          if (rPr?.at('b') != '1') allBold = false;
          color ??= _color(rPr?.el('solidFill'));
          face ??= rPr?.el('cs')?.at('typeface') ?? rPr?.el('latin')?.at('typeface');
          buf.write(txt);
        } else if (r.localName == 'br') {
          buf.write('\n');
        }
      }
      final text = buf.toString();
      final hasBullet =
          pPr?.el('buNone') == null &&
          (pPr?.el('buChar') != null || pPr?.el('buAutoNum') != null || placeholderBullets);
      if (hasBullet && text.trim().isNotEmpty) bullets = true;
      final level = int.tryParse(pPr?.at('lvl') ?? '') ?? 0;
      lines.add('${'   ' * level}$text');
    }
    while (lines.isNotEmpty && lines.last.trim().isEmpty) {
      lines.removeLast();
    }
    if (!anyRun) return;
    e.text = lines.join('\n');
    e.fontSize = (size == null || size == 0) ? fallback : size;
    e.bold = allBold;
    e.bullets = bullets;
    e.lineHeight = (lh ?? 1.0).clamp(0.8, 3.0);
    e.color = color ?? _color(style?.el('fontRef')) ?? const SlideColor.slot(ThemeSlots.text);
    e.fontId = DeckPptx.fontIdFor(face);
    rtl = rtl || mostlyArabic(e.text);
    e.dir = rtl ? TextDir.rtl : TextDir.ltr;
    e.align = switch (algn) {
      'ctr' => TextAlignX.center,
      'r' => rtl ? TextAlignX.start : TextAlignX.end,
      'l' => rtl ? TextAlignX.end : TextAlignX.start,
      _ => phType == 'ctrTitle' || phType == 'subTitle' ? TextAlignX.center : TextAlignX.start,
    };
  }

  void _table(XmlElement frame, _Xf xf, Slide s, String? group) {
    final tbl = frame.all('tbl').firstOrNull;
    final rect = _xfrm(frame.el('xfrm'), xf);
    if (tbl == null || rect == null) return;
    final cols = [
      for (final g in tbl.el('tblGrid')?.els('gridCol') ?? const <XmlElement>[])
        (double.tryParse(g.at('w') ?? '') ?? 0) * xf.sx,
    ];
    final gid = group ?? newId();
    var y = rect.top;
    for (final tr in tbl.els('tr')) {
      final h = (double.tryParse(tr.at('h') ?? '') ?? 370840) * xf.sy;
      var x = rect.left;
      for (final (i, tc) in tr.els('tc').indexed) {
        final w = i < cols.length ? cols[i] : 0.0;
        final e = SlideEl(
          id: newId(),
          kind: ElKind.text,
          frame: Rect.fromLTWH(x, y, w, h),
          fill: _color(tc.el('tcPr')?.el('solidFill')),
          stroke: const SlideColor.fixed(Color(0xFF9E9E9E)),
          strokeWidth: 0.6,
          group: gid,
          vAlign: VAlign.middle,
        );
        final body = tc.el('txBody');
        if (body != null) _text(body, e, null, null, null);
        if (e.text.isNotEmpty && e.fontSize > 14) e.fontSize = 14;
        s.elements.add(e);
        x += w;
      }
      y += h;
    }
  }
}

class _Ctx {
  _Ctx(this.rels, this.inherited);
  final Map<String, String> rels;
  final List<XmlElement?> inherited;
}
