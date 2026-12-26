import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'package:path/path.dart' as p;

import '../storage/app_paths.dart';
import '../utils/safe_io.dart';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Summary read from a backup's manifest.
class BackupInfo {
  const BackupInfo({required this.created, required this.files, required this.bytes, required this.appVersion});
  final DateTime created;
  final int files;
  final int bytes;
  final String appVersion;
}

/// Full local backup of the user's data as one .zip file.
///
/// The zip never leaves the device by itself: the user chooses where to save
/// or share it (Downloads, Google Drive, Dropbox… through Android's own file
/// picker). Restoring is staged and applied at the next launch, before the
/// database opens, so nothing is replaced while it is in use.
class BackupService {
  BackupService._();
  static final instance = BackupService._();

  static const format = 1;
  static const appId = 'arabic-pdf-editor';
  static const manifestName = 'manifest.json';

  /// Hive's folder (Hive.initFlutter('arabic_pdf_db') → documents/arabic_pdf_db).
  static const hiveDirName = 'arabic_pdf_db';

  /// Most files one backup may hold.
  static const maxEntries = 100000;

  /// Ceiling on what a backup may unpack to, whatever its own size.
  static const maxTotalBytes = 20 * 1024 * 1024 * 1024;

  /// What a backup may unpack to beyond its own size. Pictures and PDFs are
  /// stored as they are and only the database is compressed, so a real
  /// backup unpacks to little more than its size; a zip bomb (tiny file,
  /// gigabytes inside) is refused before anything is written.
  static int allowedUnpacked(int zipBytes) => math.min(maxTotalBytes, zipBytes * 10 + 256 * 1024 * 1024);

  /// Throws when [archive] holds too many files or unpacks too large. The
  /// zip reader never inflates an entry past its declared size, so the
  /// declared sizes bound what restoring writes.
  @visibleForTesting
  static void checkLimits(Archive archive, int zipBytes) {
    if (archive.length > maxEntries) throw const BackupException('too many files');
    final allowed = allowedUnpacked(zipBytes);
    var total = 0;
    for (final f in archive) {
      if (f.size < 0) throw const BackupException('bad entry size');
      total += f.size;
      if (total > allowed) throw const BackupException('too large');
    }
  }

  AppPaths get _paths => AppPaths.instance;

  /// Folders under the documents directory ("d/…" in the zip).
  List<String> get _docAreas => ['library', 'design-templates', 'notebook-files', hiveDirName];

  /// Folders under the support directory ("s/…" in the zip).
  List<String> get _supportAreas => [p.join('fonts', 'user'), 'signatures', 'assets', 'covers', 'ocr'];

  File get _pending => File(p.join(_paths.support.path, 'restore_pending.zip'));
  File get _remap => File(p.join(_paths.support.path, 'restore_remap.json'));
  Directory get _staging => Directory(p.join(_paths.support.path, 'restore_staging'));

  bool get hasPendingRestore => _pending.existsSync();

  Iterable<(String zipName, File file)> _files() sync* {
    for (final (prefix, root, areas) in [
      ('d', _paths.documents.path, _docAreas),
      ('s', _paths.support.path, _supportAreas),
    ]) {
      for (final area in areas) {
        final dir = Directory(p.join(root, area));
        if (!dir.existsSync()) continue;
        for (final e in dir.listSync(recursive: true, followLinks: false)) {
          if (e is! File || e.path.endsWith('.lock') || e.path.endsWith('.part')) continue;
          final rel = p.relative(e.path, from: root);
          yield ('$prefix/${p.split(rel).join('/')}', e);
        }
      }
    }
  }

  /// Writes the backup zip to [out]. Open Hive boxes must be flushed first.
  Future<BackupInfo> create(File out, {required String appVersion, void Function(int, int)? onProgress}) async {
    final files = _files().toList();
    var bytes = 0;
    for (final (_, f) in files) {
      bytes += f.lengthSync();
    }
    final info = BackupInfo(created: DateTime.now(), files: files.length, bytes: bytes, appVersion: appVersion);
    final manifest = {
      'app': appId,
      'format': format,
      'version': appVersion,
      'created': info.created.toIso8601String(),
      'files': files.length,
      'bytes': bytes,
      'documents': _paths.documents.path,
      'support': _paths.support.path,
    };
    if (out.existsSync()) out.deleteSync();
    final zip = ZipFileEncoder()..create(out.path, level: ZipFileEncoder.store);
    try {
      zip.addArchiveFile(ArchiveFile.bytes(manifestName, utf8.encode(jsonEncode(manifest))));
      for (final (i, (name, f)) in files.indexed) {
        // PDFs and images are already compressed; the database compresses well.
        final level = name.startsWith('d/$hiveDirName/') ? ZipFileEncoder.gzip : ZipFileEncoder.store;
        await zip.addFile(f, name, level);
        onProgress?.call(i + 1, files.length);
      }
      await zip.close();
    } catch (_) {
      // Storage full or a file vanished: never leave a half-written backup.
      try {
        await zip.close();
      } catch (_) {}
      try {
        if (out.existsSync()) out.deleteSync();
      } catch (_) {}
      rethrow;
    }
    return info;
  }

  /// Reads and checks a backup without extracting it.
  Future<BackupInfo> inspect(File zipFile) async {
    final input = InputFileStream(zipFile.path);
    try {
      final Archive archive;
      try {
        archive = ZipDecoder().decodeStream(input);
      } catch (_) {
        throw const BackupException('not a zip file');
      }
      final m = archive.findFile(manifestName);
      if (m == null) throw const BackupException('missing manifest');
      final Map<String, dynamic> map;
      try {
        map = jsonDecode(utf8.decode(m.readBytes()!)) as Map<String, dynamic>;
      } catch (_) {
        throw const BackupException('bad manifest');
      }
      if (map['app'] != appId) throw const BackupException('not a backup of this app');
      if ((map['format'] as num? ?? 99) > format) throw const BackupException('backup from a newer version');
      checkLimits(archive, zipFile.lengthSync());
      return BackupInfo(
        created: DateTime.tryParse('${map['created']}') ?? DateTime.now(),
        files: (map['files'] as num?)?.toInt() ?? 0,
        bytes: (map['bytes'] as num?)?.toInt() ?? 0,
        appVersion: '${map['version'] ?? ''}',
      );
    } finally {
      await input.close();
    }
  }

  /// Copies a checked backup aside; [applyPending] restores it next launch.
  Future<void> stageRestore(File zipFile) async {
    await inspect(zipFile);
    await copyFileAtomic(zipFile, _pending.path);
  }

  Future<void> cancelPending() async {
    if (_pending.existsSync()) await _pending.delete();
  }

  /// Called from main() before Hive opens. Extracts the staged backup to a
  /// staging folder first, then swaps the folders, so a broken zip never
  /// leaves the user without data. Returns true when a restore was applied.
  Future<bool> applyPending() async {
    if (!_pending.existsSync()) return false;
    try {
      if (_staging.existsSync()) await _staging.delete(recursive: true);
      await _staging.create(recursive: true);
      final input = InputFileStream(_pending.path);
      Map<String, dynamic>? manifest;
      try {
        final archive = ZipDecoder().decodeStream(input);
        checkLimits(archive, _pending.lengthSync());
        for (final f in archive) {
          if (!f.isFile) continue;
          if (f.name == manifestName) {
            manifest = jsonDecode(utf8.decode(f.readBytes()!)) as Map<String, dynamic>;
            continue;
          }
          final target = _safeTarget(f.name);
          if (target == null) continue;
          await Directory(p.dirname(target)).create(recursive: true);
          final out = OutputFileStream(target);
          f.writeContent(out);
          await out.close();
        }
      } finally {
        await input.close();
      }
      if (manifest == null || manifest['app'] != appId) throw const BackupException('bad manifest');

      // Swap: every backed-up area is replaced, including empty ones.
      for (final (prefix, root, areas) in [
        ('d', _paths.documents.path, _docAreas),
        ('s', _paths.support.path, _supportAreas),
      ]) {
        for (final area in areas) {
          final dest = Directory(p.join(root, area));
          if (dest.existsSync()) await dest.delete(recursive: true);
          final src = Directory(p.join(_staging.path, prefix, area));
          if (src.existsSync()) {
            await dest.parent.create(recursive: true);
            await _move(src, dest);
          } else {
            await dest.create(recursive: true);
          }
        }
      }
      final oldDocs = '${manifest['documents'] ?? ''}';
      final oldSupport = '${manifest['support'] ?? ''}';
      if (oldDocs != _paths.documents.path || oldSupport != _paths.support.path) {
        await _remap.writeAsString(jsonEncode({'documents': oldDocs, 'support': oldSupport}));
      }
      return true;
    } catch (e) {
      debugPrint('restore failed: $e');
      return false;
    } finally {
      if (_staging.existsSync()) await _staging.delete(recursive: true);
      if (_pending.existsSync()) await _pending.delete();
    }
  }

  /// Zip entries must stay inside the staging folder ("zip slip" guard).
  String? _safeTarget(String name) {
    final norm = p.posix.normalize(name);
    if (p.posix.isAbsolute(norm) || norm.startsWith('..') || norm.contains('\\')) return null;
    if (!norm.startsWith('d/') && !norm.startsWith('s/')) return null;
    final target = p.joinAll([_staging.path, ...p.posix.split(norm)]);
    return p.isWithin(_staging.path, target) ? target : null;
  }

  static Future<void> _move(Directory src, Directory dest) async {
    try {
      await src.rename(dest.path);
    } on FileSystemException {
      await dest.create(recursive: true);
      for (final e in src.listSync(recursive: true)) {
        final rel = p.relative(e.path, from: src.path);
        if (e is Directory) {
          await Directory(p.join(dest.path, rel)).create(recursive: true);
        } else if (e is File) {
          await Directory(p.dirname(p.join(dest.path, rel))).create(recursive: true);
          await e.copy(p.join(dest.path, rel));
        }
      }
    }
  }

  /// Called after Hive opens: a backup made on another device (or another
  /// Android user) stored absolute paths under different folders. Rewrites
  /// them in every box.
  Future<void> remapPaths(Iterable<Box> boxes) async {
    if (!_remap.existsSync()) return;
    final m = jsonDecode(await _remap.readAsString()) as Map<String, dynamic>;
    final pairs = [
      ('${m['documents']}', _paths.documents.path),
      ('${m['support']}', _paths.support.path),
    ].where((e) => e.$1.isNotEmpty && e.$1 != e.$2).toList();
    // Longest prefix first, in case one root contains the other.
    pairs.sort((a, b) => b.$1.length.compareTo(a.$1.length));
    var changed = false;
    Object? fix(Object? v) {
      if (v is String) {
        for (final (from, to) in pairs) {
          if (v == from || v.startsWith('$from/')) {
            changed = true;
            return '$to${v.substring(from.length)}';
          }
        }
        return v;
      }
      if (v is Map) return {for (final e in v.entries) e.key: fix(e.value)};
      if (v is List) return [for (final e in v) fix(e)];
      return v;
    }

    for (final box in boxes) {
      for (final key in box.keys.toList()) {
        changed = false;
        final f = fix(box.get(key));
        if (changed) await box.put(key, f);
      }
    }
    await _remap.delete();
  }
}
