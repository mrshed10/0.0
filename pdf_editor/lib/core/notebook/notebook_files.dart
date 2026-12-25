import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../pdf/pdf_input.dart';
import '../pdf/pdf_render_service.dart';
import '../storage/app_paths.dart';
import '../utils/safe_io.dart';
import 'note_ink.dart';

/// The PDFs and pictures inserted into notebook pages. Each is copied into
/// the app's own folder under a new name (so the original can move or go),
/// atomically: a failed copy never leaves half a file behind.
class NotebookFiles {
  NotebookFiles._();

  static const _uuid = Uuid();

  static Directory get dir => AppPaths.instance.notebookFiles;

  static File file(String name) => File(p.join(dir.path, name));

  static Future<String> _name(String extension) async {
    await dir.create(recursive: true);
    return '${_uuid.v4()}${extension.toLowerCase()}';
  }

  /// Copies [source] in; returns its name here.
  static Future<String> importFile(String source) async {
    final name = await _name(p.extension(source).isEmpty ? '.bin' : p.extension(source));
    await copyFileAtomic(File(source), file(name).path);
    return name;
  }

  static Future<String> importBytes(Uint8List bytes, String extension) async {
    final name = await _name(extension);
    await writeFileAtomic(file(name), bytes);
    return name;
  }

  /// Copies the PDF at [source] in and reads its page sizes. Fails (and
  /// keeps nothing) if it cannot be opened, e.g. it needs a password.
  static Future<NoteAttachment> importPdf(String source, {required String id}) async {
    final doc = await PdfRenderService.open(PdfInput(source));
    final List<Size> sizes;
    try {
      sizes = [for (final page in doc.pages) Size(page.width, page.height)];
    } finally {
      await doc.dispose();
    }
    if (sizes.isEmpty) throw const DamagedPdfException('no pages');
    final name = await importFile(source);
    return NoteAttachment(id: id, file: name, name: p.basename(source), pages: sizes);
  }

  /// Deletes every file no page in [pages] uses. Run when nothing can bring
  /// one back (the editor's undo history is gone).
  static Future<int> prune(Iterable<Set<String>> pages) async {
    final Directory dir;
    try {
      dir = NotebookFiles.dir;
    } catch (_) {
      // No app folders (a test without them): nothing to prune.
      return 0;
    }
    if (!dir.existsSync()) return 0;
    final used = {for (final s in pages) ...s};
    var n = 0;
    for (final f in dir.listSync().whereType<File>()) {
      final name = p.basename(f.path);
      // A copy still being written.
      if (name.endsWith('.part')) continue;
      if (used.contains(name)) continue;
      try {
        f.deleteSync();
        n++;
      } catch (_) {}
    }
    return n;
  }
}
