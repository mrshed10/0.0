import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../arabic/bidi.dart';
import '../arabic/native_text_engine.dart';
import '../arabic/text_spec.dart';
import '../arabic/text_engine.dart' show StampSession;
import '../fonts/font_manager.dart';
import '../fonts/font_name_reader.dart';
import '../pdf/text_layer.dart';
import '../storage/app_paths.dart';
import '../utils/format.dart';
import 'doc_model.dart';
import 'doc_text_tools.dart';
import 'page_decor.dart';

/// Turns a [RichDoc] into a PDF of the chosen paper size.
///
/// On Android the text is laid out natively (HarfBuzz + ICU BiDi, the same
/// engine as the annotation text) and paginated by `DocumentRenderer.kt`;
/// images are then placed as JPEG streams here. Paper color, border,
/// watermark, header, footer and page numbers are drawn by the renderer.
/// Elsewhere (unit tests) a simpler Syncfusion layout is used.
class DocRenderService {
  static const _channel = MethodChannel('arabic_pdf/text_engine');

  @visibleForTesting
  static bool forceFallback = false;

  static Future<Uint8List> render(RichDoc doc) async {
    doc.setup.fitMargins();
    final images = await _prepareImages(doc);
    final native = !forceFallback && await NativeTextEngine().isAvailable();
    final bytes = native ? await _renderNative(doc, images) : await _renderFallback(doc, images);
    return _withInfo(bytes, doc);
  }

  /// Number of pages the document fills, for the live count in the editor.
  /// Natively this only lays the text out (no PDF is written).
  static Future<int> pageCount(RichDoc doc) async => (await measure(doc)).pages;

  /// Page count and the page of every heading in the table of contents
  /// (by block id).
  static Future<DocMeasure> measure(RichDoc doc) async {
    final images = await _prepareImages(doc);
    final toc = DocText.toc(doc);
    if (!forceFallback && await NativeTextEngine().isAvailable()) {
      final res = await _channel.invokeMapMethod<String, Object?>('renderDocument', {
        ..._nativeArgs(doc, images),
        'measure': true,
      });
      final pages = (res?['tocPages'] as Map?) ?? const {};
      return DocMeasure((res?['pages'] as int?) ?? 1, {
        for (final (i, e) in toc.indexed)
          if (pages['$i'] != null) e.blockId: pages['$i'] as int,
      });
    }
    final headingPages = <String, int>{};
    final pdf = sf.PdfDocument(inputBytes: await _renderFallback(doc, images, headingPages: headingPages));
    try {
      return DocMeasure(pdf.pages.count, headingPages);
    } finally {
      pdf.dispose();
    }
  }

  /// Footnote marks in reading order: id → "1", "2"… (or "١"…).
  static Map<String, String> noteMarks(RichDoc doc) {
    final digits = doc.setup.rtl && doc.setup.arabicDigits;
    return {
      for (final (i, id) in DocText.noteOrder(doc).indexed)
        if (doc.notes.containsKey(id)) id: DocText.noteMark(i + 1, arabicDigits: digits),
    };
  }

  /// Default look of a hyperlink.
  static const linkColor = Color(0xFF1565C0);

  // ------------------------------------------------------------ resolving

  static TextDir resolvedDir(DocBlock b, PageSetup s) =>
      b.dir != TextDir.auto ? b.dir : (Bidi.firstStrong(b.plainText) ?? (s.rtl ? TextDir.rtl : TextDir.ltr));

  /// List markers: "•" or "1." (Arabic-Indic digits in RTL when enabled).
  static List<String?> prefixes(RichDoc doc) {
    final out = <String?>[];
    var n = 0;
    for (final b in doc.blocks) {
      if (b.type == BlockType.numbered) {
        n++;
        final rtl = resolvedDir(b, doc.setup) == TextDir.rtl;
        final label = '$n.';
        out.add(rtl && doc.setup.arabicDigits ? toArabicIndicDigits(label) : label);
      } else {
        n = 0;
        out.add(b.type == BlockType.bullet ? '•' : null);
      }
    }
    return out;
  }

  static Map<String, Object?> _run(RunStyle st, String text, BlockStyle bs, PageSetup s) {
    final fm = FontManager.instance;
    final (path, synth) = fm.resolvePath(fm.byId(st.fontId ?? s.fontId), st.bold || bs.bold);
    final target = st.link == null ? null : normalizeLink(st.link!);
    final link = target != null;
    return {
      'text': text,
      'fontPath': path,
      'fakeBold': synth,
      'size': st.size ?? bs.size,
      'color': (st.color ?? (link ? linkColor : bs.color)).toARGB32(),
      'italic': st.italic || bs.italic,
      'underline': st.underline || link,
      'strike': st.strike,
      if (st.highlight != null) 'highlight': st.highlight!.toARGB32(),
      if (st.script != TextScript.normal) 'script': st.script.name,
      if (st.note != null) ...{'script': 'sup', 'note': st.note},
      'link': ?target,
    };
  }

  /// Schemes a link may use.
  static const linkSchemes = {'https', 'http', 'mailto', 'tel'};

  /// Schemes opened straight away from the editor; anything else allowed
  /// (plain http) asks first.
  static const directLinkSchemes = {'https', 'mailto', 'tel'};

  /// "example.com" → "https://example.com"; e-mail and phone get their scheme.
  ///
  /// Links come from imported Word files too, so anything but a web,
  /// e-mail or phone link (javascript:, file:, intent:, content:…) gives
  /// null: it is neither opened nor written into an exported file.
  static String? normalizeLink(String raw) {
    final t = raw.trim();
    if (t.isEmpty) return null;
    final scheme = RegExp(r'^([a-zA-Z][a-zA-Z0-9+.-]*):').firstMatch(t)?.group(1)?.toLowerCase();
    if (scheme != null) {
      if (linkSchemes.contains(scheme)) return t;
      // "example.com:8080/x" is a host and a port, not a scheme.
      if (!RegExp(r'^[a-zA-Z0-9.-]+:\d+(/|$)').hasMatch(t)) return null;
    }
    if (RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) return 'mailto:$t';
    if (RegExp(r'^\+?[0-9 ()-]{6,}$').hasMatch(t)) return 'tel:${t.replaceAll(RegExp(r'[ ()-]'), '')}';
    return 'https://$t';
  }

  /// Runs as sent to a renderer: footnote references print their number.
  static List<TextRun> _printRuns(DocBlock b, Map<String, String> marks) => [
    for (final r in b.runs)
      if (r.style.note == null) r else if (marks[r.style.note] != null) TextRun(marks[r.style.note]!, r.style),
  ];

  // --------------------------------------------------------------- images

  // Encoded pictures by path + size + date, so the live page count does not
  // re-encode them on every keystroke.
  static final _imageCache = <String, _PreparedImage>{};

  static Future<Map<int, _PreparedImage>> _prepareImages(RichDoc doc) async {
    final out = <int, _PreparedImage>{};
    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      if (b.type != BlockType.image || b.imagePath == null) continue;
      final f = File(b.imagePath!);
      if (!f.existsSync()) continue;
      final st = f.statSync();
      final key = '${f.path}|${st.size}|${st.modified.millisecondsSinceEpoch}';
      var prepared = _imageCache[key];
      if (prepared == null) {
        prepared = await compute(_encodeJpeg, await f.readAsBytes());
        if (prepared == null) continue;
        if (_imageCache.length >= 24) _imageCache.remove(_imageCache.keys.first);
        _imageCache[key] = prepared;
      }
      out[i] = prepared;
    }
    return out;
  }

  static _PreparedImage? _encodeJpeg(Uint8List bytes) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var im = img.bakeOrientation(decoded);
    const maxSide = 2000;
    if (im.width > maxSide || im.height > maxSide) {
      im = im.width >= im.height ? img.copyResize(im, width: maxSide) : img.copyResize(im, height: maxSide);
    }
    // Transparent images (signatures, logos) stay PNG so they sit on the
    // page without a white box; photos become compact JPEGs.
    if (im.hasAlpha && _usesAlpha(im)) return _PreparedImage(img.encodePng(im, level: 6), im.width, im.height);
    if (im.hasAlpha) im = im.convert(numChannels: 3);
    return _PreparedImage(img.encodeJpg(im, quality: 85), im.width, im.height);
  }

  static bool _usesAlpha(img.Image im) {
    for (final px in im) {
      if (px.a < px.maxChannelValue) return true;
    }
    return false;
  }

  static Size _imageBox(DocBlock b, _PreparedImage im, PageSetup s) {
    final w = s.contentWidth * b.imageWidth.clamp(0.1, 1.0);
    return Size(w, w * im.height / im.width);
  }

  // --------------------------------------------------------------- native

  static Map<String, Object?> _nativeArgs(RichDoc doc, Map<int, _PreparedImage> images) {
    final s = doc.setup;
    final prefixes = DocRenderService.prefixes(doc);
    final marks = noteMarks(doc);
    final toc = DocText.toc(doc);
    final tocIndex = {for (final (i, e) in toc.indexed) e.blockId: i};
    final blocks = <Map<String, Object?>>[];
    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      final bs = BlockStyle.forBlock(b, s);
      final dir = resolvedDir(b, s);
      final common = {
        'src': i,
        'type': b.type.isText ? 'text' : b.type.name,
        'align': b.align.name,
        'dir': dir.name,
        'spaceBefore': bs.spaceBefore,
        'spaceAfter': bs.spaceAfter,
      };
      switch (b.type) {
        case BlockType.image:
          final im = images[i];
          if (im == null) continue;
          final box = _imageBox(b, im, s);
          blocks.add({
            ...common,
            'width': box.width,
            'height': box.height,
            'spaceAfter': s.fontSize * 0.6,
            if (b.wrap != ImageWrap.none) 'wrap': b.wrap.name,
          });
        case BlockType.table:
          final t = b.table;
          if (t == null || t.rows.isEmpty) continue;
          blocks.add({
            ...common,
            'rows': [for (final r in t.rows) List.of(r)],
            'header': t.header,
            'borderColor': t.borderColor.toARGB32(),
            'headerShade': t.headerShade.toARGB32(),
            'base': _run(RunStyle.plain, ' ', bs, s),
            'bold': _run(const RunStyle(bold: true), ' ', bs, s),
          });
        case BlockType.shape:
          final sh = b.shape ?? ShapeData();
          blocks.add({
            ...common,
            'kind': sh.kind.name,
            'width': s.contentWidth * b.imageWidth.clamp(0.05, 1.0),
            'height': sh.isLine ? math.max(12.0, sh.strokeWidth * 8) : sh.height,
            if (sh.fill != null) 'fill': sh.fill!.toARGB32(),
            'stroke': sh.stroke.toARGB32(),
            'strokeWidth': sh.strokeWidth,
          });
        case BlockType.toc:
          final title = b.plainText.trim();
          if (title.isNotEmpty) {
            final ts = BlockStyle.of(BlockType.heading2, s);
            blocks.add({
              ...common,
              'type': 'text',
              'src': -1,
              'keepWithNext': true,
              'spaceBefore': 0.0,
              'spaceAfter': ts.spaceAfter,
              'base': _run(RunStyle.plain, ' ', ts, s),
              'runs': [for (final r in b.runs) _run(r.style, r.text, ts, s)],
            });
          }
          blocks.add({
            ...common,
            'spaceBefore': 0.0,
            'size': bs.size,
            'arabicDigits': dir == TextDir.rtl && s.arabicDigits,
            'base': _run(RunStyle.plain, ' ', bs, s),
            'bold': _run(const RunStyle(bold: true), ' ', bs, s),
            'entries': [
              for (final (j, e) in toc.indexed) {'index': j, 'level': e.level, 'text': e.text},
            ],
          });
        case BlockType.divider || BlockType.pageBreak:
          blocks.add({...common, 'spaceBefore': 0.0, 'spaceAfter': 0.0});
        default:
          blocks.add({
            ...common,
            'indent': bs.indent,
            'prefix': prefixes[i],
            'quote': b.type == BlockType.quote,
            'keepWithNext': b.type.isHeading,
            if (b.lineHeight != null) 'lineHeight': b.lineHeight,
            if (b.shade != null) 'shade': b.shade!.toARGB32(),
            if (b.boxBorder != null) 'boxBorder': b.boxBorder!.toARGB32(),
            if (b.type == BlockType.textBox)
              'box': {
                'width': s.contentWidth * b.imageWidth.clamp(0.15, 1.0),
                if (b.wrap != ImageWrap.none) 'wrap': b.wrap.name,
              },
            if (tocIndex[b.id] != null) 'toc': tocIndex[b.id],
            'base': _run(RunStyle.plain, ' ', bs, s),
            'runs': [for (final r in _printRuns(b, marks)) _run(r.style, r.text, bs, s)],
          });
      }
    }
    final noteStyle = BlockStyle(size: math.max(7, s.fontSize * 0.8), color: const Color(0xFF212121));
    final fontPath = FontManager.instance.byId(s.fontId).path;
    final slots = PageDecor.slots(s);
    return {
      'pageWidth': s.pageSize.width,
      'pageHeight': s.pageSize.height,
      'marginTop': s.marginTop,
      'marginBottom': s.marginBottom,
      'marginSide': s.marginSide,
      'lineHeight': s.lineHeight,
      'blocks': blocks,
      if (s.pageColor != null) 'background': s.pageColor!.withValues(alpha: 1).toARGB32(),
      if (s.hasBorder)
        'border': {
          'style': s.borderStyle.name,
          'color': s.borderColor.toARGB32(),
          'width': s.borderWidth,
          'inset': s.borderInsetMm * PageSetup.mm,
        },
      if (s.hasWatermark)
        'watermark': {
          'text': s.watermark.trim(),
          'fontPath': fontPath,
          'size': s.watermarkSize,
          'color': s.watermarkColor.withValues(alpha: s.watermarkOpacity.clamp(0.03, 1.0)).toARGB32(),
          'angle': s.watermarkAngle,
          'rtl': (Bidi.firstStrong(s.watermark) ?? (s.rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl,
        },
      if (marks.isNotEmpty) ...{
        'noteBase': _run(RunStyle.plain, ' ', noteStyle, s),
        'footnotes': {
          for (final e in marks.entries)
            e.key: {
              'mark': e.value,
              'text': doc.notes[e.key] ?? '',
              'rtl': (Bidi.firstStrong(doc.notes[e.key] ?? '') ?? (s.rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl,
            },
        },
      },
      if (slots.isNotEmpty)
        'decor': {
          'fontPath': fontPath,
          'size': PageDecor.size(s),
          'color': s.decorColor.toARGB32(),
          'arabicDigits': s.arabicDigits,
          'skipFirst': s.skipFirstPage,
          'topCenter': PageDecor.bandCenter(s, true),
          'bottomCenter': PageDecor.bandCenter(s, false),
          'slots': [for (final e in slots) e.toMap()],
        },
    };
  }

  static Future<Uint8List> _renderNative(RichDoc doc, Map<int, _PreparedImage> images) async {
    final out = p.join(AppPaths.instance.work.path, 'doc-${DateTime.now().microsecondsSinceEpoch}.pdf');
    final args = _nativeArgs(doc, images);
    final sent = [for (final b in args['blocks'] as List) (b as Map)['src'] as int];
    final res = await _channel.invokeMapMethod<String, Object?>('renderDocument', {...args, 'outPath': out});
    final file = File(out);
    try {
      // Hide the glyphs' broken Unicode mapping; a text layer is added below.
      final pdf = sf.PdfDocument(inputBytes: TextLayer.suppress(await file.readAsBytes()));
      final session = StampSession();
      try {
        pdf.fileStructure.incrementalUpdate = false;
        // Invisible, correctly ordered text over every line: copy/search/export.
        final lines = NativeLine.pagesFrom(res?['lines']);
        for (var i = 0; i < lines.length && i < pdf.pages.count; i++) {
          TextLayer.draw(pdf.pages[i].graphics, lines[i], Offset.zero, session);
        }
        // Placements are indexes into the sent list; map them to doc blocks.
        for (final m in (res?['images'] as List? ?? const [])) {
          final pl = (m as Map).cast<String, Object?>();
          final im = images[sent[pl['block'] as int]];
          if (im == null) continue;
          final page = pdf.pages[(pl['page'] as int) - 1];
          page.graphics.drawImage(
            sf.PdfBitmap(im.bytes),
            Rect.fromLTWH(
              (pl['x'] as num).toDouble(),
              (pl['y'] as num).toDouble(),
              (pl['w'] as num).toDouble(),
              (pl['h'] as num).toDouble(),
            ),
          );
        }
        _addLinks(pdf, res?['links']);
        return Uint8List.fromList(await pdf.save());
      } finally {
        pdf.dispose();
        session.dispose();
      }
    } finally {
      if (file.existsSync()) await file.delete();
    }
  }

  /// Web links and table-of-contents jumps reported by the renderer.
  static void _addLinks(sf.PdfDocument pdf, Object? links) {
    for (final m in (links as List? ?? const [])) {
      final l = (m as Map).cast<String, Object?>();
      final page = (l['page'] as int) - 1;
      if (page < 0 || page >= pdf.pages.count) continue;
      final rect = Rect.fromLTWH(
        (l['x'] as num).toDouble(),
        (l['y'] as num).toDouble(),
        (l['w'] as num).toDouble(),
        (l['h'] as num).toDouble(),
      );
      final url = l['url'] as String?;
      if (url != null) {
        pdf.pages[page].annotations.add(sf.PdfUriAnnotation(bounds: rect, uri: url)..border.width = 0);
        continue;
      }
      final to = (l['toPage'] as int?) ?? 0;
      if (to < 1 || to > pdf.pages.count) continue;
      final link = sf.PdfDocumentLinkAnnotation(
        rect,
        sf.PdfDestination(pdf.pages[to - 1], Offset(0, math.max(0, (l['toY'] as num? ?? 0).toDouble() - 6))),
      )..border.width = 0;
      pdf.pages[page].annotations.add(link);
    }
  }

  /// Sets title/creator last: Syncfusion drops the Info dictionary when a
  /// loaded document is modified and rewritten.
  static Future<Uint8List> _withInfo(Uint8List bytes, RichDoc doc) async {
    final pdf = sf.PdfDocument(inputBytes: bytes);
    try {
      pdf.documentInformation
        ..title = doc.title
        ..creator = 'Arabic PDF Editor'
        ..creationDate = DateTime.now();
      return Uint8List.fromList(await pdf.save());
    } finally {
      pdf.dispose();
    }
  }

  // ------------------------------------------------------------- fallback

  /// Simplified layout (one style per block) used when the native engine is
  /// unavailable, e.g. in host unit tests. Footnotes are listed at the end.
  static Future<Uint8List> _renderFallback(
    RichDoc doc,
    Map<int, _PreparedImage> images, {
    Map<String, int>? headingPages,
  }) async {
    final hasToc = doc.blocks.any((b) => b.type == BlockType.toc);
    var known = <String, int>{};
    if (hasToc) {
      // First pass: where the headings land.
      final first = sf.PdfDocument(inputBytes: await _fallbackPass(doc, images, known, const {}));
      first.dispose();
    }
    final found = <String, int>{};
    final bytes = await _fallbackPass(doc, images, found, known);
    headingPages?.addAll(found);
    return bytes;
  }

  static Future<Uint8List> _fallbackPass(
    RichDoc doc,
    Map<int, _PreparedImage> images,
    Map<String, int> found,
    Map<String, int> tocPages,
  ) async {
    final s = doc.setup;
    final pdf = sf.PdfDocument();
    pdf.pageSettings
      ..orientation = s.landscape ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait
      ..size = s.pageSize
      ..margins.all = 0;
    final fm = FontManager.instance;
    final fallbackPath = fm.byId('amiri').path;
    final fonts = <String, Uint8List>{};
    Uint8List fontBytes(String path) => fonts.putIfAbsent(path, () => File(path).readAsBytesSync());
    final prefixes = DocRenderService.prefixes(doc);
    final marks = noteMarks(doc);
    final contentBottom = s.pageSize.height - s.marginBottom;
    // Paper color, watermark and border go under the content of every page,
    // including the ones Syncfusion adds while paginating long text.
    final decorFontPath = _fallbackFont(fm.byId(s.fontId).path, '${s.watermark}${s.header}${s.footer}', fontBytes);
    pdf.pages.pageAdded = (_, args) => _fallbackBackground(args.page, s, fontBytes(decorFontPath));
    var page = pdf.pages.add();
    var y = s.marginTop;
    // Picture with text beside it (see ImageWrap).
    var floatW = 0.0, floatBottom = 0.0;
    var floatLeft = false;
    bool atTop() => y <= s.marginTop + 0.01;
    void newPage() {
      page = pdf.pages.add();
      y = s.marginTop;
      floatW = 0;
    }

    sf.PdfTrueTypeFont fontFor(String text, RunStyle st, BlockStyle bs, {double? size}) {
      final font = fm.byId(st.fontId ?? s.fontId);
      var path = fm.resolvePath(font, st.bold || bs.bold).$1;
      final cov = FontNameReader.coverage(fontBytes(path));
      if (text.runes.any((r) => r > 0x20 && !cov.contains(r))) path = fallbackPath;
      return sf.PdfTrueTypeFont(fontBytes(path), size ?? st.size ?? bs.size);
    }

    sf.PdfStringFormat fmt(bool rtl, BlockAlign a, {double lineSpacing = 0}) => sf.PdfStringFormat(
      textDirection: rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight,
      alignment: switch (a) {
        BlockAlign.center => sf.PdfTextAlignment.center,
        BlockAlign.justify => sf.PdfTextAlignment.justify,
        BlockAlign.end => rtl ? sf.PdfTextAlignment.left : sf.PdfTextAlignment.right,
        BlockAlign.start => rtl ? sf.PdfTextAlignment.right : sf.PdfTextAlignment.left,
      },
      lineSpacing: lineSpacing,
    );

    double boxX(BlockAlign a, bool rtl, double w) => switch (a) {
      BlockAlign.center => s.marginSide + (s.contentWidth - w) / 2,
      BlockAlign.end => rtl ? s.marginSide : s.pageSize.width - s.marginSide - w,
      _ => rtl ? s.pageSize.width - s.marginSide - w : s.marginSide,
    };

    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      final bs = BlockStyle.forBlock(b, s);
      final rtl = resolvedDir(b, s) == TextDir.rtl;
      if (!b.type.isText && floatW > 0) {
        y = math.max(y, floatBottom);
        floatW = 0;
      }
      if (!atTop()) y += bs.spaceBefore;
      if (floatW > 0 && y >= floatBottom) floatW = 0;
      switch (b.type) {
        case BlockType.pageBreak:
          if (!atTop()) newPage();
          continue;
        case BlockType.divider:
          if (y + 12 > contentBottom) newPage();
          page.graphics.drawLine(
            sf.PdfPen(sf.PdfColor(176, 190, 197), width: 0.8),
            Offset(s.marginSide, y + 6),
            Offset(s.pageSize.width - s.marginSide, y + 6),
          );
          y += 12;
          continue;
        case BlockType.image:
          final im = images[i];
          if (im == null) continue;
          var box = _imageBox(b, im, s);
          final maxH = contentBottom - s.marginTop;
          if (box.height > maxH) box = Size(box.width * maxH / box.height, maxH);
          if (y + box.height > contentBottom && !atTop()) newPage();
          if (b.wrap != ImageWrap.none) {
            floatLeft = b.wrap == ImageWrap.textRight;
            final fx = floatLeft ? s.marginSide : s.pageSize.width - s.marginSide - box.width;
            page.graphics.drawImage(sf.PdfBitmap(im.bytes), Rect.fromLTWH(fx, y, box.width, box.height));
            floatW = box.width + 10;
            floatBottom = y + box.height + s.fontSize * 0.6;
            continue;
          }
          final x = boxX(b.align, rtl, box.width);
          page.graphics.drawImage(sf.PdfBitmap(im.bytes), Rect.fromLTWH(x, y, box.width, box.height));
          y += box.height + s.fontSize * 0.6;
          continue;
        case BlockType.shape:
          final sh = b.shape ?? ShapeData();
          final w = s.contentWidth * b.imageWidth.clamp(0.05, 1.0);
          final h = sh.isLine ? math.max(12.0, sh.strokeWidth * 8) : sh.height;
          if (y + h > contentBottom && !atTop()) newPage();
          final x = boxX(b.align, rtl, w);
          final pen = sf.PdfPen(_pdfColor(sh.stroke), width: sh.strokeWidth);
          final brush = sh.fill == null || sh.isLine ? null : sf.PdfSolidBrush(_pdfColor(sh.fill!));
          final r = Rect.fromLTWH(x, y, w, h);
          final g = page.graphics;
          switch (sh.kind) {
            case DocShapeKind.ellipse:
              g.drawEllipse(r, pen: pen, brush: brush);
            case DocShapeKind.line || DocShapeKind.arrow:
              g.drawLine(pen, Offset(r.left, r.center.dy), Offset(r.right, r.center.dy));
            case DocShapeKind.triangle:
              g.drawPolygon([r.topCenter, r.bottomRight, r.bottomLeft], pen: pen, brush: brush);
            case DocShapeKind.diamond:
              g.drawPolygon([r.topCenter, r.centerRight, r.bottomCenter, r.centerLeft], pen: pen, brush: brush);
            case DocShapeKind.star:
              g.drawPolygon(
                [
                  for (var k = 0; k < 10; k++)
                    Offset(
                      r.center.dx + r.width / 2 * (k.isEven ? 1 : 0.42) * math.cos((-90 + k * 36) * math.pi / 180),
                      r.center.dy + r.height / 2 * (k.isEven ? 1 : 0.42) * math.sin((-90 + k * 36) * math.pi / 180),
                    ),
                ],
                pen: pen,
                brush: brush,
              );
            default:
              g.drawRectangle(bounds: r, pen: pen, brush: brush);
          }
          y += h + bs.spaceAfter;
          continue;
        case BlockType.table:
          final t = b.table;
          if (t == null || t.rows.isEmpty) continue;
          final cols = math.max(1, t.columns);
          final colW = s.contentWidth / cols;
          final pen = sf.PdfPen(_pdfColor(t.borderColor), width: 0.7);
          double drawRow(int r) {
            final bold = t.header && r == 0;
            final texts = [for (var c = 0; c < cols; c++) c < t.rows[r].length ? t.rows[r][c] : ''];
            final font = fontFor(texts.join(), RunStyle(bold: bold), bs);
            var h = 0.0;
            for (final tx in texts) {
              h = math.max(h, font.measureString(tx.isEmpty ? ' ' : tx, layoutArea: Size(colW - 8, 0)).height);
            }
            h += 8;
            if (y + h > contentBottom && !atTop()) {
              newPage();
              if (t.header && r > 0) drawRow(0);
            }
            if (bold) {
              page.graphics.drawRectangle(
                brush: sf.PdfSolidBrush(_pdfColor(t.headerShade)),
                bounds: Rect.fromLTWH(s.marginSide, y, s.contentWidth, h),
              );
            }
            for (var c = 0; c < cols; c++) {
              final cx = rtl ? s.marginSide + (cols - 1 - c) * colW : s.marginSide + c * colW;
              page.graphics.drawRectangle(pen: pen, bounds: Rect.fromLTWH(cx, y, colW, h));
              final cellRtl = (Bidi.firstStrong(texts[c]) ?? (rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl;
              page.graphics.drawString(
                texts[c],
                font,
                brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
                bounds: Rect.fromLTWH(cx + 4, y + 4, colW - 8, h - 8),
                format: fmt(cellRtl, BlockAlign.start),
              );
            }
            y += h;
            return h;
          }
          for (var r = 0; r < t.rows.length; r++) {
            drawRow(r);
          }
          y += bs.spaceAfter;
          continue;
        case BlockType.toc:
          final title = b.plainText.trim();
          final entries = DocText.toc(doc);
          if (title.isNotEmpty) {
            final ts = BlockStyle.of(BlockType.heading2, s);
            final f = fontFor(title, const RunStyle(bold: true), ts);
            page.graphics.drawString(
              title,
              f,
              bounds: Rect.fromLTWH(s.marginSide, y, s.contentWidth, f.height * 1.3),
              format: fmt(rtl, BlockAlign.start),
            );
            y += f.height * 1.3 + ts.spaceAfter;
          }
          for (final e in entries) {
            final f = fontFor(e.text, RunStyle(bold: e.level == 1), bs);
            final rowH = f.height * 1.4;
            if (y + rowH > contentBottom && !atTop()) newPage();
            final indent = (e.level - 1) * bs.size * 1.5;
            final numW = bs.size * 3;
            final n = '${tocPages[e.blockId] ?? 0}';
            final num = rtl && s.arabicDigits ? toArabicIndicDigits(n) : n;
            page.graphics.drawString(
              e.text,
              f,
              bounds: rtl
                  ? Rect.fromLTWH(s.marginSide + numW, y, s.contentWidth - numW - indent, rowH)
                  : Rect.fromLTWH(s.marginSide + indent, y, s.contentWidth - numW - indent, rowH),
              format: fmt(rtl, BlockAlign.start),
            );
            page.graphics.drawString(
              num,
              f,
              bounds: rtl
                  ? Rect.fromLTWH(s.marginSide, y, numW, rowH)
                  : Rect.fromLTWH(s.pageSize.width - s.marginSide - numW, y, numW, rowH),
              format: fmt(rtl, BlockAlign.end),
            );
            y += rowH;
          }
          y += bs.spaceAfter;
          continue;
        default:
          break;
      }
      final runs = _printRuns(b, marks);
      final plain = runs.map((r) => r.text).join();
      final text = plain.isEmpty ? ' ' : plain;
      final first = runs.isEmpty ? RunStyle.plain : runs.first.style;
      final pdfFont = fontFor(text, first, bs);
      final size = first.size ?? bs.size;
      final color = first.color ?? (first.link != null ? linkColor : bs.color);
      final lh = b.lineHeight ?? s.lineHeight;
      final format = fmt(rtl, b.align, lineSpacing: size * (lh - 1));
      final lineH = pdfFont.height * lh;
      if (b.type.outlineLevel > 0) found[b.id] = pdf.pages.indexOf(page) + 1;
      if (b.type == BlockType.textBox) {
        // Framed box kept on one page.
        final boxW = s.contentWidth * b.imageWidth.clamp(0.15, 1.0);
        final inner = pdfFont.measureString(text, layoutArea: Size(boxW - 12, 0), format: format);
        final boxH = inner.height + 12;
        if (y + boxH > contentBottom && !atTop()) newPage();
        final bx = switch (b.wrap) {
          ImageWrap.textRight => s.marginSide,
          ImageWrap.textLeft => s.pageSize.width - s.marginSide - boxW,
          ImageWrap.none => boxX(b.align, rtl, boxW),
        };
        page.graphics.drawRectangle(
          pen: b.boxBorder == null ? null : sf.PdfPen(_pdfColor(b.boxBorder!), width: 0.8),
          brush: b.shade == null ? null : sf.PdfSolidBrush(_pdfColor(b.shade!)),
          bounds: Rect.fromLTWH(bx, y, boxW, boxH),
        );
        page.graphics.drawString(
          text,
          pdfFont,
          brush: sf.PdfSolidBrush(_pdfColor(color)),
          bounds: Rect.fromLTWH(bx + 6, y + 6, boxW - 12, boxH - 12),
          format: format,
        );
        if (b.wrap != ImageWrap.none) {
          floatLeft = b.wrap == ImageWrap.textRight;
          floatW = boxW + 10;
          floatBottom = y + boxH + bs.spaceAfter;
        } else {
          y += boxH + bs.spaceAfter;
        }
        continue;
      }
      final pad = b.boxed ? 4.0 : 0.0;
      final width = s.contentWidth - bs.indent - floatW - 2 * pad;
      final x = (rtl ? s.marginSide : s.marginSide + bs.indent) + (floatLeft ? floatW : 0) + pad;
      if (y + lineH * (b.type.isHeading ? 3 : 1) > contentBottom && !atTop()) newPage();
      if (b.type.outlineLevel > 0) found[b.id] = pdf.pages.indexOf(page) + 1;
      if (b.boxed) {
        final h = pdfFont.measureString(text, layoutArea: Size(width, 0), format: format).height + 2 * pad;
        page.graphics.drawRectangle(
          pen: b.boxBorder == null ? null : sf.PdfPen(_pdfColor(b.boxBorder!), width: 0.8),
          brush: b.shade == null ? null : sf.PdfSolidBrush(_pdfColor(b.shade!)),
          bounds: Rect.fromLTWH(x - pad, y, width + 2 * pad, math.min(h, contentBottom - y)),
        );
        y += pad;
      }
      final prefix = prefixes[i];
      if (prefix != null) {
        page.graphics.drawString(
          prefix,
          pdfFont,
          brush: sf.PdfSolidBrush(sf.PdfColor(0, 0, 0)),
          bounds: Rect.fromLTWH(rtl ? x + width + 4 : x - bs.indent, y, bs.indent - 4, lineH),
          format: sf.PdfStringFormat(
            textDirection: rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight,
            alignment: sf.PdfTextAlignment.center,
          ),
        );
      }
      final element = sf.PdfTextElement(
        text: text,
        font: pdfFont,
        brush: sf.PdfSolidBrush(_pdfColor(color)),
        format: format,
      );
      final result = element.draw(
        page: page,
        bounds: Rect.fromLTWH(x, y, width, 0),
        format: sf.PdfLayoutFormat(
          layoutType: sf.PdfLayoutType.paginate,
          breakType: sf.PdfLayoutBreakType.fitPage,
          paginateBounds: Rect.fromLTWH(x, s.marginTop, width, contentBottom - s.marginTop),
        ),
      );
      if (result != null) {
        page = result.page;
        y = result.bounds.bottom;
      }
      for (final r in b.runs) {
        final u = r.style.link;
        final target = u == null ? null : normalizeLink(u);
        if (target != null && result != null) {
          page.annotations.add(
            sf.PdfUriAnnotation(bounds: Rect.fromLTWH(x, result.bounds.top, width, result.bounds.height), uri: target)
              ..border.width = 0,
          );
          break;
        }
      }
      y += pad + bs.spaceAfter;
    }
    // Footnotes: listed after the text.
    if (marks.isNotEmpty) {
      final noteSize = math.max(7.0, s.fontSize * 0.8);
      if (y + 30 > contentBottom) newPage();
      y += 8;
      final rtl = s.rtl;
      page.graphics.drawLine(
        sf.PdfPen(sf.PdfColor(158, 158, 158), width: 0.6),
        Offset(rtl ? s.pageSize.width - s.marginSide - s.contentWidth / 3 : s.marginSide, y),
        Offset(rtl ? s.pageSize.width - s.marginSide : s.marginSide + s.contentWidth / 3, y),
      );
      y += 6;
      for (final e in marks.entries) {
        final text = '${e.value}. ${doc.notes[e.key] ?? ''}';
        final f = fontFor(text, RunStyle.plain, BlockStyle(size: noteSize), size: noteSize);
        final noteRtl = (Bidi.firstStrong(doc.notes[e.key] ?? '') ?? (rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl;
        final res = sf.PdfTextElement(text: text, font: f, format: fmt(noteRtl, BlockAlign.start)).draw(
          page: page,
          bounds: Rect.fromLTWH(s.marginSide, y, s.contentWidth, 0),
          format: sf.PdfLayoutFormat(
            layoutType: sf.PdfLayoutType.paginate,
            paginateBounds: Rect.fromLTWH(s.marginSide, s.marginTop, s.contentWidth, contentBottom - s.marginTop),
          ),
        );
        if (res != null) {
          page = res.page;
          y = res.bounds.bottom + 2;
        }
      }
    }
    _fallbackSlots(pdf, s, fontBytes(decorFontPath));
    try {
      return Uint8List.fromList(await pdf.save());
    } finally {
      pdf.dispose();
    }
  }

  // ----------------------------------------------------- fallback decor

  static String _fallbackFont(String path, String text, Uint8List Function(String) bytes) {
    final cov = FontNameReader.coverage(bytes(path));
    if (text.runes.any((r) => r > 0x20 && !cov.contains(r))) return FontManager.instance.byId('amiri').path;
    return path;
  }

  static sf.PdfColor _pdfColor(Color c) => sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());

  static void _fallbackBackground(sf.PdfPage page, PageSetup s, Uint8List font) {
    final g = page.graphics;
    final size = s.pageSize;
    if (s.pageColor != null) {
      g.drawRectangle(brush: sf.PdfSolidBrush(_pdfColor(s.pageColor!)), bounds: Offset.zero & size);
    }
    if (s.hasWatermark) {
      final text = s.watermark.trim();
      var fontSize = s.watermarkSize;
      var pdfFont = sf.PdfTrueTypeFont(font, fontSize);
      final rad = s.watermarkAngle * math.pi / 180;
      final cos = math.cos(rad).abs(), sin = math.sin(rad).abs();
      final room =
          0.85 *
          math.min(cos > 0.01 ? size.width / cos : double.infinity, sin > 0.01 ? size.height / sin : double.infinity);
      final natural = pdfFont.measureString(text).width;
      if (natural > room) {
        fontSize *= room / natural;
        pdfFont = sf.PdfTrueTypeFont(font, fontSize);
      }
      final box = pdfFont.measureString(text);
      final rtl = (Bidi.firstStrong(text) ?? (s.rtl ? TextDir.rtl : TextDir.ltr)) == TextDir.rtl;
      final st = g.save();
      g.setTransparency(s.watermarkOpacity.clamp(0.03, 1.0));
      g.translateTransform(size.width / 2, size.height / 2);
      g.rotateTransform(s.watermarkAngle);
      g.drawString(
        text,
        pdfFont,
        brush: sf.PdfSolidBrush(_pdfColor(s.watermarkColor)),
        bounds: Rect.fromLTWH(-box.width / 2 - 2, -box.height / 2, box.width + 4, box.height),
        format: sf.PdfStringFormat(
          textDirection: rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight,
          alignment: sf.PdfTextAlignment.center,
        ),
      );
      g.restore(st);
    }
    if (s.hasBorder) {
      final inset = s.borderInsetMm * PageSetup.mm;
      final pen = sf.PdfPen(_pdfColor(s.borderColor), width: s.borderWidth);
      if (s.borderStyle == PageBorderStyle.dashed) pen.dashStyle = sf.PdfDashStyle.dash;
      g.drawRectangle(pen: pen, bounds: Rect.fromLTRB(inset, inset, size.width - inset, size.height - inset));
      if (s.borderStyle == PageBorderStyle.double) {
        final gap = inset + s.borderWidth * 2.5;
        g.drawRectangle(pen: pen, bounds: Rect.fromLTRB(gap, gap, size.width - gap, size.height - gap));
      }
    }
  }

  static void _fallbackSlots(sf.PdfDocument pdf, PageSetup s, Uint8List font) {
    final slots = PageDecor.slots(s);
    if (slots.isEmpty) return;
    final pdfFont = sf.PdfTrueTypeFont(font, PageDecor.size(s));
    final brush = sf.PdfSolidBrush(_pdfColor(s.decorColor));
    final total = pdf.pages.count;
    final h = pdfFont.height * 1.2;
    for (var i = 0; i < total; i++) {
      if (i == 0 && s.skipFirstPage) continue;
      final g = pdf.pages[i].graphics;
      for (final slot in slots) {
        final cy = PageDecor.bandCenter(s, slot.top);
        g.drawString(
          slot.forPage(i + 1, total, arabicDigits: s.arabicDigits),
          pdfFont,
          brush: brush,
          bounds: Rect.fromLTWH(s.marginSide, cy - h / 2, s.contentWidth, h),
          format: sf.PdfStringFormat(
            textDirection: slot.rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight,
            alignment: switch (slot.side) {
              SlotSide.left => sf.PdfTextAlignment.left,
              SlotSide.center => sf.PdfTextAlignment.center,
              SlotSide.right => sf.PdfTextAlignment.right,
            },
            lineAlignment: sf.PdfVerticalAlignment.middle,
          ),
        );
      }
    }
  }
}

class _PreparedImage {
  const _PreparedImage(this.bytes, this.width, this.height);

  /// JPEG, or PNG when the image has transparency.
  final Uint8List bytes;
  final int width;
  final int height;
}

/// Result of laying a document out without writing it.
class DocMeasure {
  const DocMeasure(this.pages, this.headingPages);
  final int pages;

  /// Page of each heading listed in the table of contents, by block id.
  final Map<String, int> headingPages;
}
