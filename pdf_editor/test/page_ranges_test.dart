import 'package:arabic_pdf_editor/core/utils/format.dart';
import 'package:arabic_pdf_editor/core/utils/page_ranges.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses ranges, singles and Arabic digits', () {
    expect(parsePageRanges('1-3, 5', 10), [
      [1, 2, 3],
      [5],
    ]);
    expect(parsePageRanges('٢-٤،٧', 10), [
      [2, 3, 4],
      [7],
    ]);
    expect(parsePageRanges('5-3', 10), [
      [5, 4, 3],
    ]);
  });

  test('rejects invalid input', () {
    expect(parsePageRanges('', 10), isNull);
    expect(parsePageRanges('0', 10), isNull);
    expect(parsePageRanges('11', 10), isNull);
    expect(parsePageRanges('a-b', 10), isNull);
  });

  test('formats helpers', () {
    expect(toArabicIndicDigits('Page 12 / 30'), 'Page ١٢ / ٣٠');
    expect(formatBytes(1536), '1.5 KB');
    expect(sanitizeFileName('a/b:c?.pdf'), 'a_b_c_.pdf');
  });
}
