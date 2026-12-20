/// Parses page range expressions like "1-3, 5, 8-10" (also accepts Arabic
/// digits and the Arabic comma "،"). Returns 1-based page numbers grouped by
/// range, or null if the expression is invalid for [pageCount].
List<List<int>>? parsePageRanges(String input, int pageCount) {
  var s = input.trim();
  if (s.isEmpty) return null;
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(arabicDigits[i], '$i');
  }
  s = s.replaceAll('،', ',').replaceAll('–', '-').replaceAll('—', '-');
  final groups = <List<int>>[];
  for (final part in s.split(',')) {
    final t = part.trim();
    if (t.isEmpty) continue;
    final m = RegExp(r'^(\d+)\s*(?:-\s*(\d+))?$').firstMatch(t);
    if (m == null) return null;
    final a = int.parse(m.group(1)!);
    final b = m.group(2) == null ? a : int.parse(m.group(2)!);
    if (a < 1 || b < 1 || a > pageCount || b > pageCount) return null;
    final step = a <= b ? 1 : -1;
    final list = <int>[];
    for (var n = a; step > 0 ? n <= b : n >= b; n += step) {
      list.add(n);
    }
    groups.add(list);
  }
  return groups.isEmpty ? null : groups;
}
