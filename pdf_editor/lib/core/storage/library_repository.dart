import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../pdf/pdf_render_service.dart';
import 'app_paths.dart';
import 'hive_store.dart';
import '../utils/safe_io.dart';

/// File formats the library can hold.
enum FileKind {
  pdf('.pdf'),
  docx('.docx'),
  xlsx('.xlsx'),
  pptx('.pptx');

  const FileKind(this.extension);
  final String extension;

  static FileKind? of(String path) {
    final ext = p.extension(path).toLowerCase();
    for (final k in values) {
      if (k.extension == ext) return k;
    }
    return null;
  }

  /// Old binary Office formats: the user must save them as DOCX/XLSX/PPTX.
  static bool isLegacyOffice(String path) => const {'.doc', '.xls', '.ppt'}.contains(p.extension(path).toLowerCase());
}

/// A file known to the app (opened recently or produced by a tool): a PDF or
/// a Word / Excel / PowerPoint document.
class LibraryItem {
  LibraryItem({
    required this.id,
    required this.path,
    required this.name,
    required this.addedAt,
    required this.openedAt,
    this.pageCount,
    this.coverPath,
    this.customCover = false,
    this.encrypted = false,
  });

  final String id;
  String path;
  String name;
  final DateTime addedAt;
  DateTime openedAt;
  int? pageCount;
  String? coverPath;
  bool customCover;
  bool encrypted;

  int get sizeBytes {
    try {
      return File(path).lengthSync();
    } catch (_) {
      return 0;
    }
  }

  bool get exists => File(path).existsSync();

  FileKind get kind => FileKind.of(path) ?? FileKind.pdf;
  bool get isPdf => kind == FileKind.pdf;

  Map<String, Object?> toMap() => {
    'id': id,
    'path': path,
    'name': name,
    'addedAt': addedAt.millisecondsSinceEpoch,
    'openedAt': openedAt.millisecondsSinceEpoch,
    'pageCount': pageCount,
    'coverPath': coverPath,
    'customCover': customCover,
    'encrypted': encrypted,
  };

  static LibraryItem fromMap(Map m) => LibraryItem(
    id: m['id'] as String,
    path: m['path'] as String,
    name: m['name'] as String,
    addedAt: DateTime.fromMillisecondsSinceEpoch(m['addedAt'] as int),
    openedAt: DateTime.fromMillisecondsSinceEpoch(m['openedAt'] as int),
    pageCount: m['pageCount'] as int?,
    coverPath: m['coverPath'] as String?,
    customCover: m['customCover'] as bool? ?? false,
    encrypted: m['encrypted'] as bool? ?? false,
  );
}

enum LibrarySort { recent, name }

/// The user's PDF library with automatically generated covers.
class LibraryRepository extends ChangeNotifier {
  LibraryRepository() {
    for (final m in HiveStore.recent.values) {
      final item = LibraryItem.fromMap(m);
      if (item.exists) _items[item.id] = item;
    }
  }

  final Map<String, LibraryItem> _items = {};
  LibrarySort sort = LibrarySort.recent;
  String query = '';

  /// Library screen filter; null shows every format.
  FileKind? kindFilter;

  /// PDFs only (the PDF tools pick from this list).
  List<LibraryItem> get items => _sorted(_items.values.where((i) => i.isPdf));

  /// Everything shown on the library screen, after the format filter.
  List<LibraryItem> get libraryItems => _sorted(_items.values.where((i) => kindFilter == null || i.kind == kindFilter));

  /// Number of files of each format (for the filter chips).
  Map<FileKind, int> get kindCounts {
    final m = <FileKind, int>{};
    for (final i in _items.values) {
      m[i.kind] = (m[i.kind] ?? 0) + 1;
    }
    return m;
  }

  void setKindFilter(FileKind? k) {
    kindFilter = k;
    notifyListeners();
  }

  List<LibraryItem> _sorted(Iterable<LibraryItem> source) {
    final list = source.where((i) => query.isEmpty || i.name.toLowerCase().contains(query.toLowerCase())).toList();
    if (sort == LibrarySort.recent) {
      list.sort((a, b) => b.openedAt.compareTo(a.openedAt));
    } else {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    return list;
  }

  LibraryItem? byPath(String path) {
    for (final i in _items.values) {
      if (p.equals(i.path, path)) return i;
    }
    return null;
  }

  void setSort(LibrarySort s) {
    sort = s;
    notifyListeners();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  Future<void> _persist(LibraryItem item) => HiveStore.recent.put(item.id, item.toMap());

  /// Adds [sourcePath] to the library. Files outside the library folder are
  /// copied in so they survive cache clean-ups. Returns the library item.
  Future<LibraryItem> add(String sourcePath, {bool copy = true, String? displayName}) async {
    var path = sourcePath;
    final libDir = AppPaths.instance.library.path;
    if (copy && !p.isWithin(libDir, sourcePath)) {
      // Re-opening the same document (same name and size) reuses the entry.
      final name = displayName ?? p.basename(sourcePath);
      final size = File(sourcePath).lengthSync();
      for (final i in _items.values) {
        if (i.name == name && i.sizeBytes == size) {
          await touch(i);
          return i;
        }
      }
      final target = AppPaths.uniquePath(AppPaths.instance.library, displayName ?? p.basename(sourcePath));
      await copyFileAtomic(File(sourcePath), target);
      path = target;
    }
    final existing = byPath(path);
    if (existing != null) {
      await touch(existing);
      return existing;
    }
    final now = DateTime.now();
    final item = LibraryItem(id: const Uuid().v4(), path: path, name: p.basename(path), addedAt: now, openedAt: now);
    _items[item.id] = item;
    await _persist(item);
    notifyListeners();
    // Cover generation runs in the background.
    refreshCover(item);
    return item;
  }

  /// Saves new bytes as a library PDF named [fileName] and registers it.
  Future<LibraryItem> addBytes(List<int> bytes, String fileName) async {
    final target = AppPaths.uniquePath(AppPaths.instance.library, fileName);
    await writeFileAtomic(File(target), bytes);
    return add(target, copy: false);
  }

  Future<void> touch(LibraryItem item) async {
    item.openedAt = DateTime.now();
    await _persist(item);
    notifyListeners();
  }

  /// Re-renders the first page as the cover unless the user chose a custom one.
  Future<void> refreshCover(LibraryItem item, {String? password}) async {
    if (item.customCover || !item.isPdf) return;
    final result = await PdfRenderService.generateCover(item.path, item.id, password: password);
    item.pageCount = result.pageCount ?? item.pageCount;
    item.encrypted = result.encrypted;
    if (result.coverPath != null) {
      // Evict the old image from Flutter's cache so the new one shows.
      if (item.coverPath != null) FileImage(File(item.coverPath!)).evict();
      item.coverPath = result.coverPath;
    }
    await _persist(item);
    notifyListeners();
  }

  Future<void> setCustomCover(LibraryItem item, String imagePath) async {
    final ext = p.extension(imagePath).isEmpty ? '.jpg' : p.extension(imagePath);
    final target = p.join(
      AppPaths.instance.covers.path,
      '${item.id}_custom_${DateTime.now().millisecondsSinceEpoch}$ext',
    );
    await File(imagePath).copy(target);
    _deleteCoverFile(item);
    item.coverPath = target;
    item.customCover = true;
    await _persist(item);
    notifyListeners();
  }

  Future<void> resetCover(LibraryItem item) async {
    _deleteCoverFile(item);
    item.customCover = false;
    item.coverPath = null;
    await _persist(item);
    notifyListeners();
    await refreshCover(item);
  }

  void _deleteCoverFile(LibraryItem item) {
    final c = item.coverPath;
    if (c == null) return;
    try {
      FileImage(File(c)).evict();
      File(c).deleteSync();
    } catch (_) {}
  }

  Future<void> rename(LibraryItem item, String newName) async {
    var name = newName.trim();
    final ext = item.kind.extension;
    if (!name.toLowerCase().endsWith(ext)) name = '$name$ext';
    final target = AppPaths.uniquePath(Directory(p.dirname(item.path)), name);
    await File(item.path).rename(target);
    item.path = target;
    item.name = p.basename(target);
    await _persist(item);
    notifyListeners();
  }

  /// Removes the entry; with [deleteFile] also deletes the PDF if the app owns it.
  Future<void> remove(LibraryItem item, {bool deleteFile = false}) async {
    _items.remove(item.id);
    await HiveStore.recent.delete(item.id);
    _deleteCoverFile(item);
    if (deleteFile && p.isWithin(AppPaths.instance.library.path, item.path)) {
      try {
        await File(item.path).delete();
      } catch (_) {}
    }
    notifyListeners();
  }

  /// Called after a file's content changed in place.
  Future<void> contentChanged(LibraryItem item) async {
    await touch(item);
    await refreshCover(item);
  }
}
