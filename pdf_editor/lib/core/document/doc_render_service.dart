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
  static Future<int> pageCount(RichDoc doc) async {
    final images = await _prepareImages(doc);
    if (!forceFallback && await NativeTextEngine().isAvailable()) {
      final res = await _channel.invokeMapMethod<String, Object?>('renderDocument', {
        ..._nativeArgs(doc, images),
        'measure': true,
      });
      return (res?['pages'] as int?) ?? 1;
    }
    final pdf = sf.PdfDocument(inputBytes: await _renderFallback(doc, images));
    try {
      return pdf.pages.count;
    } finally {
      pdf.dispose();
    }
  }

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
    return {
      'text': text,
      'fontPath': path,
      'fakeBold': synth,
      'size': st.size ?? bs.size,
      'color': (st.color ?? bs.color).toARGB32(),
      'italic': st.italic || bs.italic,
      'underline': st.underline,
      'strike': st.strike,
      if (st.highlight != null) 'highlight': st.highlight!.toARGB32(),
    };
  }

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
    final blocks = <Map<String, Object?>>[];
    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      final bs = BlockStyle.of(b.type, s);
      final dir = resolvedDir(b, s);
      final common = {
        'type': b.type.isText ? 'text' : b.type.name,
        'align': b.align.name,
        'dir': dir.name,
        'spaceBefore': bs.spaceBefore,
        'spaceAfter': bs.spaceAfter,
      };
      if (b.type == BlockType.image) {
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
      } else if (b.type.isText) {
        blocks.add({
          ...common,
          'indent': bs.indent,
          'prefix': prefixes[i],
          'quote': b.type == BlockType.quote,
          'keepWithNext': b.type.isHeading,
          'base': _run(RunStyle.plain, ' ', bs, s),
          'runs': [for (final r in b.runs) _run(r.style, r.text, bs, s)],
        });
      } else {
        blocks.add({...common, 'spaceBefore': 0.0, 'spaceAfter': 0.0});
      }
    }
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
    final res = await _channel.invokeMapMethod<String, Object?>('renderDocument', {
      ..._nativeArgs(doc, images),
      'outPath': out,
    });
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
        // Map placements (indexes into the sent list) back to doc blocks.
        final sentIndex = <int>[];
        for (var i = 0; i < doc.blocks.length; i++) {
          final b = doc.blocks[i];
          if (b.type == BlockType.image && images[i] == null) continue;
          sentIndex.add(i);
        }
        for (final m in (res?['images'] as List? ?? const [])) {
          final pl = (m as Map).cast<String, Object?>();
          final im = images[sentIndex[pl['block'] as int]];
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
        return Uint8List.fromList(await pdf.save());
      } finally {
        pdf.dispose();
        session.dispose();
      }
    } finally {
      if (file.existsSync()) await file.delete();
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
  /// unavailable, e.g. in host unit tests.
  static Future<Uint8List> _renderFallback(RichDoc doc, Map<int, _PreparedImage> images) async {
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

    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      final bs = BlockStyle.of(b.type, s);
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
          final x = switch (b.align) {
            BlockAlign.center => s.marginSide + (s.contentWidth - box.width) / 2,
            BlockAlign.end => rtl ? s.marginSide : s.pageSize.width - s.marginSide - box.width,
            _ => rtl ? s.pageSize.width - s.marginSide - box.width : s.marginSide,
          };
          page.graphics.drawImage(sf.PdfBitmap(im.bytes), Rect.fromLTWH(x, y, box.width, box.height));
          y += box.height + s.fontSize * 0.6;
          continue;
        default:
          break;
      }
      final text = b.plainText.isEmpty ? ' ' : b.plainText;
      final first = b.runs.isEmpty ? RunStyle.plain : b.runs.first.style;
      final font = fm.byId(first.fontId ?? s.fontId);
      var path = fm.resolvePath(font, first.bold || bs.bold).$1;
      final cov = FontNameReader.coverage(fontBytes(path));
      if (text.runes.any((r) => r > 0x20 && !cov.contains(r))) path = fallbackPath;
      final size = first.size ?? bs.size;
      final pdfFont = sf.PdfTrueTypeFont(fontBytes(path), size);
      final color = first.color ?? bs.color;
      final format = sf.PdfStringFormat(
        textDirection: rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight,
        alignment: switch (b.align) {
          BlockAlign.center => sf.PdfTextAlignment.center,
          BlockAlign.justify => sf.PdfTextAlignment.justify,
          BlockAlign.end => rtl ? sf.PdfTextAlignment.left : sf.PdfTextAlignment.right,
          BlockAlign.start => rtl ? sf.PdfTextAlignment.right : sf.PdfTextAlignment.left,
        },
        lineSpacing: size * (s.lineHeight - 1),
      );
      final width = s.contentWidth - bs.indent - floatW;
      final x = (rtl ? s.marginSide : s.marginSide + bs.indent) + (floatLeft ? floatW : 0);
      final lineH = pdfFont.height * s.lineHeight;
      if (y + lineH * (b.type.isHeading ? 3 : 1) > contentBottom && !atTop()) newPage();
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
        brush: sf.PdfSolidBrush(sf.PdfColor((color.r * 255).round(), (color.g * 255).round(), (color.b * 255).round())),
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
      y += bs.spaceAfter;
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
