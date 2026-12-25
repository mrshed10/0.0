import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/backup/backup_service.dart';
import 'package:arabic_pdf_editor/core/notebook/note_ink.dart';
import 'package:arabic_pdf_editor/core/notebook/note_pdf.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_files.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_repository.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/core/storage/hive_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import 'notebook_fixtures.dart';

/// Backups carry the notebook's inserted pictures and PDFs, and a page
/// restored on another install still finds them.
void main() {
  late Directory tmp;

  setUpAll(() async {
    await loadNotebookFonts();
    tmp = Directory.systemTemp.createTempSync('notebook_backup');
  });
  tearDownAll(() => tmp.deleteSync(recursive: true));

  Future<void> openBoxes(Directory root) async {
    Hive.init('${root.path}/${BackupService.hiveDirName}');
    await Hive.openBox<Map>(HiveStore.notebooksBox);
    await Hive.openBox<Map>(HiveStore.notePagesBox);
  }

  Uint8List slides() {
    final d = sf.PdfDocument();
    d.pages.add().graphics.drawString(
      'Inserted slide text',
      sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 18),
      bounds: const Rect.fromLTWH(20, 20, 400, 30),
    );
    final out = Uint8List.fromList(d.saveSync());
    d.dispose();
    return out;
  }

  test('inserted pictures and PDFs survive backup and restore on another install', () async {
    // Install A: a page with a picture and an inserted PDF.
    final a = Directory('${tmp.path}/devA')..createSync();
    AppPaths.initForTesting(a);
    await openBoxes(a);
    final repo = NotebookRepository();
    final nb = repo.create(title: 'دفتر', sectionTitle: 'قسم', rtl: true);
    final page = repo.page(nb.sections.first.pages.first.id)!..text = 'ملاحظات المحاضرة';
    final pdfBytes = slides();
    final pdfName = await NotebookFiles.importBytes(pdfBytes, '.pdf');
    final picBytes = Uint8List.fromList(List.generate(64, (i) => i));
    final picName = await NotebookFiles.importBytes(picBytes, '.png');
    // Something no page uses: a backup is no reason to keep it.
    final stray = await NotebookFiles.importBytes(Uint8List.fromList([1, 2, 3]), '.png');
    page.drawing
      ..attachments.add(NoteAttachment(id: 'att', file: pdfName, name: 'slides.pdf', pages: const [Size(595, 842)]))
      ..boxes.add(
        NoteImage(id: 'img', surface: NoteSurface.text, rect: const Rect.fromLTWH(60, 200, 100, 60), file: picName),
      )
      ..strokes.add(
        NoteStroke(
          id: 's',
          surface: NoteSurface.pdf('att', 0),
          points: const [Offset(30, 60), Offset(200, 60)],
          color: const Color(0xFFD32F2F),
          width: 2,
        ),
      );
    await repo.savePage(page);
    expect(await repo.pruneFiles(), 1, reason: 'the stray file goes');
    expect(NotebookFiles.file(stray).existsSync(), isFalse);
    await Hive.box<Map>(HiveStore.notePagesBox).flush();
    await Hive.box<Map>(HiveStore.notebooksBox).flush();
    final zip = File('${tmp.path}/backup.zip');
    final info = await BackupService.instance.create(zip, appVersion: '4.4.0');
    await Hive.close();
    expect(info.files, greaterThanOrEqualTo(3));

    // Install B: different folders, nothing of A's.
    final b = Directory('${tmp.path}/devB')..createSync();
    AppPaths.initForTesting(b);
    expect(NotebookFiles.dir.existsSync(), isFalse);
    await BackupService.instance.stageRestore(zip);
    expect(await BackupService.instance.applyPending(), isTrue);
    await openBoxes(b);
    await BackupService.instance.remapPaths([
      Hive.box<Map>(HiveStore.notebooksBox),
      Hive.box<Map>(HiveStore.notePagesBox),
    ]);
    final repoB = NotebookRepository();
    final back = repoB.page(page.id)!;
    expect(back.text, 'ملاحظات المحاضرة');
    expect(back.drawing.attachments.single.file, pdfName);
    expect((back.drawing.boxes.single as NoteImage).file, picName);
    // The files are there, under B's folder, byte for byte.
    expect(NotebookFiles.file(pdfName).path, startsWith(b.path));
    expect(NotebookFiles.file(pdfName).readAsBytesSync(), pdfBytes);
    expect(NotebookFiles.file(picName).readAsBytesSync(), picBytes);
    // Nothing restored looks unused.
    expect(await repoB.pruneFiles(), 0);

    // And the page exports with the inserted PDF in place.
    final out = await NotePdf.render(back, pdfs: (f) => NotebookFiles.file(f).readAsBytesSync());
    final doc = sf.PdfDocument(inputBytes: out);
    expect(doc.pages.count, 2);
    expect(sf.PdfTextExtractor(doc).extractText(startPageIndex: 1, endPageIndex: 1), contains('Inserted slide text'));
    doc.dispose();
    await Hive.close();
  });
}
