import 'dart:io';

/// Writes [bytes] to [file] so that a failure (e.g. storage full) never
/// leaves a half-written or truncated file: the data goes to a sibling
/// ".part" file first and replaces [file] only once it is complete.
/// On failure the part file is removed, [file] is untouched and the error
/// is rethrown.
Future<void> writeFileAtomic(File file, List<int> bytes) async {
  final part = File('${file.path}.part');
  try {
    await part.writeAsBytes(bytes, flush: true);
    await part.rename(file.path);
  } catch (_) {
    await _remove(part);
    rethrow;
  }
}

/// Copies [source] to [target] with the same guarantee as [writeFileAtomic].
Future<void> copyFileAtomic(File source, String target) async {
  final part = File('$target.part');
  try {
    await source.copy(part.path);
    await part.rename(target);
  } catch (_) {
    await _remove(part);
    rethrow;
  }
}

Future<void> _remove(File f) async {
  try {
    if (f.existsSync()) await f.delete();
  } catch (_) {}
}
