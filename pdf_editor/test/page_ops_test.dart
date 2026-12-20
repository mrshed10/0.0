import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/pdf/pdf_input.dart';
import 'package:arabic_pdf_editor/core/pdf/pdf_page_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Lossless page operations through PDFium. PDFium is fetched for the host
/// by pdfrx on first use; the tests are skipped if that is not possible.
void main() {
  late Directory tmp;
  var pdfiumReady = false;

  String makePdf(String name, int pages, {String? password}) {
    final doc = sf.PdfDocument();
    for (var i = 0; i < pages; i++) {
      doc.pages.add().graphics.drawString(
            '$name ${i + 1}',
            sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 24),
            bounds: const Rect.fromLTWH(40, 40, 300, 40),
          );
    }
    if (password != null) doc.security.userPassword = password;
    final path = '${tmp.path}/$name.pdf';
    File(path).writeAsBytesSync(doc.saveSync());
    doc.dispose();
    return path;
  }

  int count(List<int> bytes, {String? password}) {
    final d = sf.PdfDocument(inputBytes: bytes, password: password);
    final n = d.pages.count;
    d.dispose();
    return n;
  }

  setUpAll(() async {
    tmp = Directory.systemTemp.createTempSync('page_ops');
    try {
      await rx.pdfrxInitialize();
      pdfiumReady = true;
    } catch (e) {
      // ignore: avoid_print
      print('PDFium unavailable on this host: $e');
    }
  });

  tearDownAll(() => tmp.deleteSync(recursive: true));

  test('merge, extract, reorganize with rotation, unlock', () async {
    if (!pdfiumReady) return markTestSkipped('PDFium not available');
    final a = makePdf('A', 2);
    final b = makePdf('B', 3);
    final merged = await PdfPageService.merge([PdfInput(a), PdfInput(b)]);
    expect(count(merged), 5);

    final groups = await PdfPageService.extractGroups(PdfInput(b), [
      [1],
      [2, 3],
    ]);
    expect(groups.map(count).toList(), [1, 2]);

    final reorganized = await PdfPageService.reorganize(PdfInput(b), const [
      PageEdit(3, quarterTurns: 1),
      PageEdit(1),
    ]);
    final d = sf.PdfDocument(inputBytes: reorganized);
    expect(d.pages.count, 2);
    expect(d.pages[0].rotation, sf.PdfPageRotateAngle.rotateAngle90);
    d.dispose();

    final locked = makePdf('L', 2, password: '1234');
    expect(await PdfPageService.pageCount(PdfInput(locked, password: '1234')), 2);
    final unlocked = await PdfPageService.unlock(PdfInput(locked, password: '1234'));
    expect(count(unlocked), 2); // opens without a password
  });
}
