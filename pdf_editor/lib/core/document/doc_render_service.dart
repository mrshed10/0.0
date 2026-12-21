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
import '../pdf/pdf_input.dart';
import '../pdf/pdf_stamp_service.dart';
import '../pdf/text_layer.dart';
import '../storage/app_paths.dart';
import '../utils/format.dart';
import 'doc_model.dart';

/// Turns a [RichDoc] into an A4 PDF.
///
/// On Android the text is laid out natively (HarfBuzz + ICU BiDi, the same
/// engine as the annotation text) and paginated by `DocumentRenderer.kt`;
/// images are then placed as JPEG streams and page numbers stamped here.
/// Elsewhere (unit tests) a simpler Syncfusion layout is used.
class DocRenderService {
  static const _channel = MethodChannel('arabic_pdf/text_engine');

  @visibleForTesting
  static bool forceFallback = false;

  static Future<Uint8List> render(RichDoc doc) async {
    final images = await _prepareImages(doc);
    final native = !forceFallback && await NativeTextEngine().isAvailable();
    var bytes = native ? await _renderNative(doc, images) : await _renderFallback(doc, images);
    // The native renderer draws page numbers itself (one embedded font).
    if (doc.setup.pageNumbers && !native) bytes = await _pageNumbers(doc, bytes);
    return _withInfo(bytes, doc);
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

  static Future<Map<int, _PreparedImage>> _prepareImages(RichDoc doc) async {
    final out = <int, _PreparedImage>{};
    for (var i = 0; i < doc.blocks.length; i++) {
      final b = doc.blocks[i];
      if (b.type != BlockType.image || b.imagePath == null || !File(b.imagePath!).existsSync()) continue;
      final prepared = await compute(_encodeJpeg, await File(b.imagePath!).readAsBytes());
      if (prepared != null) out[i] = prepared;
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

  static Future<Uint8List> _renderNative(RichDoc doc, Map<int, _PreparedImage> images) async {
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
    final out = p.join(AppPaths.instance.work.path, 'doc-${DateTime.now().microsecondsSinceEpoch}.pdf');
    final res = await _channel.invokeMapMethod<String, Object?>('renderDocument', {
      'pageWidth': s.pageSize.width,
      'pageHeight': s.pageSize.height,
      'marginTop': s.marginTop,
      'marginBottom': s.marginBottom,
      'marginSide': s.marginSide,
      'lineHeight': s.lineHeight,
      'outPath': out,
      'blocks': blocks,
      if (s.pageNumbers)
        'pageNumbers': {
          'fontPath': FontManager.instance.byId(s.fontId).path,
          'size': math.max(8, s.fontSize - 2),
          'color': 0xFF616161,
          'arabicDigits': s.arabicDigits,
          'margin': math.max(14, s.marginBottom / 2 - 4),
          'position': switch (_numberPosition(s)) {
            StampPosition.bottomLeft => 'left',
            StampPosition.bottomRight => 'right',
            _ => 'center',
          },
        },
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
    try {
      return Uint8List.fromList(await pdf.save());
    } finally {
      pdf.dispose();
    }
  }

  // ---------------------------------------------------------- page numbers

  static StampPosition _numberPosition(PageSetup s) => switch (s.numberPosition) {
    NumberPosition.bottomCenter => StampPosition.bottomCenter,
    NumberPosition.bottomStart => s.rtl ? StampPosition.bottomRight : StampPosition.bottomLeft,
    NumberPosition.bottomEnd => s.rtl ? StampPosition.bottomLeft : StampPosition.bottomRight,
  };

  static Future<Uint8List> _pageNumbers(RichDoc doc, Uint8List bytes) async {
    final s = doc.setup;
    final tmp = File(p.join(AppPaths.instance.work.path, 'docnum-${DateTime.now().microsecondsSinceEpoch}.pdf'));
    await tmp.writeAsBytes(bytes);
    try {
      final position = _numberPosition(s);
      return await PdfStampService.addPageNumbers(
        PdfInput(tmp.path),
        PageNumberOptions(
          position: position,
          fontId: s.fontId,
          fontSize: math.max(8, s.fontSize - 2),
          color: const Color(0xFF616161),
          arabicDigits: s.arabicDigits,
          margin: math.max(14, math.min(s.marginSide, s.marginBottom / 2)),
        ),
      );
    } finally {
      await tmp.delete();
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
