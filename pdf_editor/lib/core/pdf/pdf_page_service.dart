import 'dart:typed_data';

import 'package:pdfrx/pdfrx.dart' as rx;

import 'pdf_input.dart';
import 'pdf_render_service.dart';

/// A page in a reorganized document: source page number (1-based) and the
/// extra clockwise rotation in quarter turns.
class PageEdit {
  const PageEdit(this.pageNumber, {this.quarterTurns = 0});
  final int pageNumber;
  final int quarterTurns;

  PageEdit rotated(int delta) => PageEdit(pageNumber, quarterTurns: (quarterTurns + delta) % 4);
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

  static Future<Uint8List> reorganize(PdfInput input, List<PageEdit> edits) async {
    final doc = await PdfRenderService.open(input);
    try {
      return await _assemble([for (final e in edits) _rotate(doc.pages[e.pageNumber - 1], e.quarterTurns)]);
    } finally {
      await doc.dispose();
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
