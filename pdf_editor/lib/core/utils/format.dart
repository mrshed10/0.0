import 'dart:io';
import 'dart:math' as math;

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  final i = math.min((math.log(bytes) / math.log(1024)).floor(), units.length - 1);
  final v = bytes / math.pow(1024, i);
  return '${v.toStringAsFixed(i == 0 ? 0 : 1)} ${units[i]}';
}

int fileSize(String path) {
  try {
    return File(path).lengthSync();
  } catch (_) {
    return 0;
  }
}

/// Converts Western digits to Arabic-Indic digits (٠١٢٣٤٥٦٧٨٩).
String toArabicIndicDigits(String input) {
  const arabic = ['٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩'];
  final b = StringBuffer();
  for (final c in input.codeUnits) {
    if (c >= 0x30 && c <= 0x39) {
      b.write(arabic[c - 0x30]);
    } else {
      b.writeCharCode(c);
    }
  }
  return b.toString();
}

/// Removes characters that are not allowed in file names.
String sanitizeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), '_').trim();
  return cleaned.isEmpty ? 'document' : cleaned;
}
