import 'dart:typed_data';
import 'dart:ui';

import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'page_geometry.dart';
import 'pdf_input.dart';
import 'pdf_render_service.dart';

/// A page in a reorganized document.
class PageEdit {
  const PageEdit(
    this.pageNumber, {
    this.quarterTurns = 0,
    this.source = 0,
    this.blankSize,
    this.blankColor,
    this.crop,
    this.key = 0,
  });

  /// 1-based page number in [source].
  final int pageNumber;

  /// Extra clockwise rotation in quarter turns.
  final int quarterTurns;

  /// Index of the source document (0 = the document being organized).
  final int source;

  /// When set, a new blank page of this size (points) instead of a source page.
  final Size? blankSize;

  /// Background of a blank page (null = white).
  final Color? blankColor;

  /// Visible area, normalized (0..1) to the page as displayed (after
  /// rotation). Null = the whole page.
  final Rect? crop;

  /// Stable identity for the UI (survives reordering).
  final int key;

  bool get isBlank => blankSize != null;

  PageEdit copyWith({int? quarterTurns, Rect? crop, bool clearCrop = false, int? key}) => PageEdit(
    pageNumber,
    quarterTurns: quarterTurns ?? this.quarterTurns,
    source: source,
    blankSize: blankSize,
    blankColor: blankColor,
    crop: clearCrop ? null : (crop ?? this.crop),
    key: key ?? this.key,
  );

  /// Rotates the page; the crop rotates with it so it keeps the same area.
  PageEdit rotated(int delta) {
    final q = delta % 4;
    var c = crop;
    if (c != null) {
      for (var i = 0; i < q; i++) {
        // Clockwise quarter turn of normalized coordinates: (x, y) -> (1 - y, x).
        c = Rect.fromLTRB(1 - c!.bottom, c.left, 1 - c.top, c.right);
      }
    }
    return PageEdit(
      pageNumber,
      quarterTurns: (quarterTurns + q) % 4,
      source: source,
      blankSize: blankSize,
      blankColor: blankColor,
      crop: c,
      key: key,
    );
  }
}

/// Page-level operations done losslessly with PDFium (via pdfrx): pages are
/// copied as-is, so text, fonts, links and quality are preserved.
class PdfPageService {
  static Future<int> pageCount(PdfInput input) async {
    final doc = await PdfRenderService.open(input);
    try {
      return doc.pages.length;
    } finally {
      await doc.dispose();
    }
  }

  static rx.PdfPage _rotate(rx.PdfPage page, int quarterTurns) {
    final q = quarterTurns % 4;
    if (q == 0) return page;
    return page.rotatedBy(rx.PdfPageRotation.values[q]);
  }

  /// Builds a new document from pages of already-open documents.
  static Future<Uint8List> _assemble(List<rx.PdfPage> pages) async {
    final out = await rx.PdfDocument.createNew(sourceName: 'assembled-${DateTime.now().microsecondsSinceEpoch}');
    try {
      out.pages = pages;
      return await out.encodePdf();
    } finally {
      await out.dispose();
    }
  }

  static Future<Uint8List> merge(List<PdfInput> inputs) async {
    final docs = <rx.PdfDocument>[];
    try {
      for (final i in inputs) {
        docs.add(await PdfRenderService.open(i));
      }
      return await _assemble([for (final d in docs) ...d.pages]);
    } finally {
      for (final d in docs) {
        await d.dispose();
      }
    }
  }

  /// One output document per group of 1-based page numbers.
  static Future<List<Uint8List>> extractGroups(PdfInput input, List<List<int>> groups) async {
    final doc = await PdfRenderService.open(input);
    try {
      final results = <Uint8List>[];
      for (final g in groups) {
        results.add(await _assemble([for (final n in g) doc.pages[n - 1]]));
      }
      return results;
    } finally {
      await doc.dispose();
    }
  }

  static Future<Uint8List> reorganize(PdfInput input, List<PageEdit> edits) => compose([input], edits);

  /// Builds a document from pages of several [sources], blank pages,
  /// rotations and crops. Uncropped pages are copied losslessly; cropped
  /// pages are re-drawn as vector content clipped to the crop.
  static Future<Uint8List> compose(List<PdfInput> sources, List<PageEdit> edits) async {
    final docs = <rx.PdfDocument>[];
    try {
      for (final s in sources) {
        docs.add(await PdfRenderService.open(s));
      }
      final blanks = [for (final e in edits) ?e.blankSize];
      if (blanks.isNotEmpty) {
        docs.add(
          await rx.PdfDocument.openData(
            blankDocument(
              blanks,
              backgrounds: [
                for (final e in edits)
                  if (e.isBlank) e.blankColor ?? const Color(0xFFFFFFFF),
              ],
            ),
            sourceName: 'blank-${DateTime.now().microsecondsSinceEpoch}',
          ),
        );
      }
      var blankIndex = 0;
      final pages = <rx.PdfPage>[
        for (final e in edits)
          _rotate(e.isBlank ? docs.last.pages[blankIndex++] : docs[e.source].pages[e.pageNumber - 1], e.quarterTurns),
      ];
      final assembled = await _assemble(pages);
      if (!edits.any((e) => e.crop != null)) return assembled;
      return await _applyCrops(assembled, edits);
    } finally {
      for (final d in docs) {
        await d.dispose();
      }
    }
  }

  /// A new document of empty pages of [sizes] (points), filled with
  /// [background] unless it is white.
  static Uint8List blankDocument(
    List<Size> sizes, {
    Color background = const Color(0xFFFFFFFF),
    List<Color>? backgrounds,
  }) {
    final doc = sf.PdfDocument();
    try {
      for (var i = 0; i < sizes.length; i++) {
        final s = sizes[i];
        final c = backgrounds?[i] ?? background;
        final section = doc.sections!.add();
        section.pageSettings
          ..size = s
          ..margins.all = 0
          ..orientation = s.width > s.height ? sf.PdfPageOrientation.landscape : sf.PdfPageOrientation.portrait;
        final page = section.pages.add();
        if (c.toARGB32() != 0xFFFFFFFF) {
          final g = page.graphics;
          if (c.a < 1) g.setTransparency(c.a);
          g.drawRectangle(
            brush: sf.PdfSolidBrush(sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round())),
            bounds: Rect.fromLTWH(0, 0, s.width, s.height),
          );
        }
      }
      return Uint8List.fromList(doc.saveSync());
    } finally {
      doc.dispose();
    }
  }

  static Future<Uint8List> _applyCrops(Uint8List assembled, List<PageEdit> edits) async {
    final cropped = <int>[];
    final src = sf.PdfDocument(inputBytes: assembled);
    final out = sf.PdfDocument();
    Uint8List croppedBytes;
    try {
      for (var i = 0; i < edits.length; i++) {
        final c = edits[i].crop;
        if (c == null) continue;
        final page = src.pages[i];
        final geo = PageGeometry(page);
        final d = geo.displaySize;
        final shown = Rect.fromLTRB(c.left * d.width, c.top * d.height, c.right * d.width, c.bottom * d.height);
        final r = geo.rectToUnrotated(shown);
        final section = out.sections!.add();
        section.pageSettings
          ..size = r.size
          ..margins.all = 0
          ..rotate = page.rotation;
        final target = section.pages.add();
        target.graphics.drawPdfTemplate(page.createTemplate(), Offset(-r.left, -r.top));
        cropped.add(i);
      }
      croppedBytes = Uint8List.fromList(out.saveSync());
    } finally {
      src.dispose();
      out.dispose();
    }
    final a = await rx.PdfDocument.openData(
      assembled,
      sourceName: 'assembled-${DateTime.now().microsecondsSinceEpoch}',
    );
    final b = await rx.PdfDocument.openData(
      croppedBytes,
      sourceName: 'cropped-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      final pages = List<rx.PdfPage>.of(a.pages);
      for (var k = 0; k < cropped.length; k++) {
        pages[cropped[k]] = b.pages[k];
      }
      return await _assemble(pages);
    } finally {
      await a.dispose();
      await b.dispose();
    }
  }

  /// Saves a copy without the password (the correct password is required).
  static Future<Uint8List> unlock(PdfInput input) async {
    final doc = await PdfRenderService.open(input);
    try {
      return await doc.encodePdf(removeSecurity: true);
    } finally {
      await doc.dispose();
    }
  }
}
