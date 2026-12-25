import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Central place for every directory the app writes to.
///
/// Everything lives inside the app sandbox so the app needs no storage
/// permission. Users export copies explicitly (share / save to device).
class AppPaths {
  AppPaths._(this.documents, this.support, this.cache);

  static late AppPaths instance;

  /// All directories under [root] (unit tests).
  static AppPaths initForTesting(Directory root) {
    instance = AppPaths._(root, root, root);
    for (final d in [instance.work, instance.assets, instance.library, instance.covers, instance.designTemplates]) {
      d.createSync(recursive: true);
    }
    return instance;
  }

  final Directory documents;
  final Directory support;
  final Directory cache;

  static Future<AppPaths> init() async {
    final docs = await getApplicationDocumentsDirectory();
    final support = await getApplicationSupportDirectory();
    final cache = await getTemporaryDirectory();
    instance = AppPaths._(docs, support, cache);
    for (final d in [
      instance.library,
      instance.covers,
      instance.fonts,
      instance.builtinFonts,
      instance.signatures,
      instance.exports,
      instance.work,
      instance.assets,
      instance.designTemplates,
    ]) {
      await d.create(recursive: true);
    }
    return instance;
  }

  /// PDFs imported into or produced by the app.
  Directory get library => Directory(p.join(documents.path, 'library'));

  /// PDFs and images inserted into notebook pages (named by id).
  Directory get notebookFiles => Directory(p.join(documents.path, 'notebook-files'));

  /// Generated and custom cover images.
  Directory get covers => Directory(p.join(support.path, 'covers'));

  /// User-imported fonts.
  Directory get fonts => Directory(p.join(support.path, 'fonts', 'user'));

  /// Bundled fonts copied out of the asset bundle (native engine needs a file).
  Directory get builtinFonts => Directory(p.join(support.path, 'fonts', 'builtin'));

  /// Saved signature PNGs.
  Directory get signatures => Directory(p.join(support.path, 'signatures'));

  /// Exported images and other non-PDF outputs.
  Directory get exports => Directory(p.join(documents.path, 'exports'));

  /// Images used by documents and editing projects (kept across sessions).
  Directory get assets => Directory(p.join(support.path, 'assets'));

  /// Design templates imported by the user (PDF or image + index.json).
  Directory get designTemplates => Directory(p.join(documents.path, 'design-templates'));

  /// Scratch space for intermediate files.
  Directory get work => Directory(p.join(cache.path, 'work'));

  /// Returns a path inside [dir] for [fileName] that does not exist yet,
  /// appending " (2)", " (3)"... when needed.
  static String uniquePath(Directory dir, String fileName) {
    final base = p.basenameWithoutExtension(fileName);
    final ext = p.extension(fileName);
    var candidate = p.join(dir.path, '$base$ext');
    var i = 2;
    while (File(candidate).existsSync()) {
      candidate = p.join(dir.path, '$base ($i)$ext');
      i++;
    }
    return candidate;
  }
}
