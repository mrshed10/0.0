import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../storage/app_paths.dart';
import 'overlay_items.dart';
import 'pdf_input.dart';
import 'pdf_page_service.dart';
import 'pdf_render_service.dart';
import 'pdf_stamp_service.dart';

/// Burns editor items into a PDF. Pages that carry a [RedactItem] are then
/// rasterized (true redaction): the page becomes a single image, so the text
/// under a redaction box is gone from the file and cannot be selected,
/// searched or copied.
class FlattenService {
  /// Resolution of rasterized (redacted) pages.
  static const redactDpi = 300.0;

  static Future<Uint8List> flatten(
    PdfInput input,
    List<OverlayItem> items, {
    Map<String, double> opacity = const {},
    Map<String, LayerBlend> blend = const {},
  }) async {
    // Redactions ignore layer opacity / blend: they must stay solid.
    final prepared = [
      for (final i in items)
        if (i is RedactItem) (i.copy()..layerId = '') else i,
    ];
    final bytes = await PdfStampService.applyOverlays(input, prepared, opacity: opacity, blend: blend);
    final pages = redactedPages(items);
    if (pages.isEmpty) return bytes;
    return rasterizePages(bytes, pages, password: input.password);
  }

  static Set<int> redactedPages(Iterable<OverlayItem> items) => {
    for (final i in items)
      if (i is RedactItem) i.page,
  };

  /// Replaces [pages] (1-based) of [pdf] with images of themselves.
  static Future<Uint8List> rasterizePages(
    Uint8List pdf,
    Set<int> pages, {
    String? password,
    double dpi = redactDpi,
  }) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final work = AppPaths.instance.work.path;
    final src = File(p.join(work, 'flat-$stamp.pdf'));
    await src.writeAsBytes(pdf, flush: true);
    final temps = <File>[src];
    try {
      final input = PdfInput(src.path, password: password);
      final doc = await PdfRenderService.open(input);
      final count = doc.pages.length;
      final replaced = <int, int>{};
      final sources = <PdfInput>[input];
      try {
        for (final n in pages.toList()..sort()) {
          if (n < 1 || n > count) continue;
          final page = doc.pages[n - 1];
          final r = await PdfRenderService.renderPage(page, dpi, maxPixels: 7000);
          if (r == null) throw StateError('render failed for page $n');
          final jpg = await PdfRenderService.encodeJpegFromBgra(r.pixels, r.width, r.height, 92);
          r.dispose();
          final f = File(p.join(work, 'flat-$stamp-$n.pdf'));
          await f.writeAsBytes(PdfStampService.imagePagePdf(jpg, Size(page.width, page.height)), flush: true);
          temps.add(f);
          replaced[n] = sources.length;
          sources.add(PdfInput(f.path));
        }
      } finally {
        await doc.dispose();
      }
      return await PdfPageService.compose(sources, [
        for (var n = 1; n <= count; n++)
          if (replaced[n] case final s?) PageEdit(1, source: s) else PageEdit(n),
      ]);
    } finally {
      for (final f in temps) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
  }
}
