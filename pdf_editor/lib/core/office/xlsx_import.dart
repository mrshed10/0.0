import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:xml/xml.dart';

import '../arabic/text_spec.dart';
import '../pdf/overlay_items.dart';
import 'ooxml.dart';

/// One worksheet as plain display strings.
class SheetData {
  SheetData(this.name, this.rows, this.colWidths, {this.rtl = false});
  final String name;

  /// Rows of cell text (ragged; trailing empties trimmed).
  final List<List<String>> rows;

  /// Excel column widths in characters (default 8.43).
  final List<double> colWidths;

  /// The sheet view is right-to-left.
  final bool rtl;

  int get columnCount => rows.fold(0, (m, r) => math.max(m, r.length));
}

/// Reads `.xlsx` cell values locally (shared / inline strings, numbers,
/// booleans, dates and percentages shown the way Excel formats them).
class XlsxImporter {
  static const maxRows = 1500;
  static const maxCols = 40;

  /// True when a sheet was cut at [maxRows] / [maxCols].
  bool truncated = false;

  List<SheetData> parse(Uint8List bytes) {
    final pkg = OoxmlPackage.decode(bytes);
    final wb = pkg.xml('xl/workbook.xml');
    if (wb == null) throw const OfficeFormatException('missing xl/workbook.xml');
    final rels = pkg.rels('xl/workbook.xml');
    final shared = [
      for (final si in pkg.xml('xl/sharedStrings.xml')?.els('si') ?? const <Never>[])
        si.all('t').where((t) => t.parentElement?.localName != 'rPh').map((t) => t.innerText).join(),
    ];
    final styles = _Styles(pkg);
    final date1904 = wb.el('workbookPr')?.at('date1904') == '1';
    final sheets = <SheetData>[];
    for (final s in wb.el('sheets')?.els('sheet') ?? const <Never>[]) {
      if (s.at('state') == 'hidden' || s.at('state') == 'veryHidden') continue;
      final target = rels[s.rid ?? ''];
      final ws = target == null ? null : pkg.xml(target);
      if (ws == null) continue;
      sheets.add(_sheet(s.at('name') ?? 'Sheet', ws, shared, styles, date1904));
    }
    if (sheets.isEmpty) throw const OfficeFormatException('no sheets');
    return sheets;
  }

  SheetData _sheet(String name, XmlElement ws, List<String> shared, _Styles styles, bool date1904) {
    final widths = <int, double>{};
    for (final c in ws.el('cols')?.els('col') ?? const <XmlElement>[]) {
      final min = int.tryParse(c.at('min') ?? '') ?? 1;
      final max = math.min(int.tryParse(c.at('max') ?? '') ?? min, maxCols);
      final w = double.tryParse(c.at('width') ?? '') ?? 8.43;
      for (var i = min; i <= max; i++) {
        widths[i - 1] = c.at('hidden') == '1' ? 0 : w;
      }
    }
    final rtl = ws.el('sheetViews')?.el('sheetView')?.at('rightToLeft') == '1';
    final rows = <List<String>>[];
    for (final r in ws.el('sheetData')?.els('row') ?? const <XmlElement>[]) {
      if (rows.length >= maxRows) {
        truncated = true;
        break;
      }
      if (r.at('hidden') == '1') continue;
      final index = (int.tryParse(r.at('r') ?? '') ?? rows.length + 1) - 1;
      // Keep blank rows between data (up to a few) so the layout matches.
      while (rows.length < index && rows.length < maxRows && index - rows.length <= 3) {
        rows.add(const []);
      }
      final cells = <String>[];
      var next = 0;
      for (final c in r.els('c')) {
        final col = _col(c.at('r')) ?? next;
        next = col + 1;
        if (col >= maxCols) {
          truncated = true;
          continue;
        }
        while (cells.length < col) {
          cells.add('');
        }
        cells.add(_value(c, shared, styles, date1904));
      }
      while (cells.isNotEmpty && cells.last.trim().isEmpty) {
        cells.removeLast();
      }
      rows.add(cells);
    }
    while (rows.isNotEmpty && rows.last.isEmpty) {
      rows.removeLast();
    }
    final cols = rows.fold(0, (m, r) => math.max(m, r.length));
    return SheetData(name, rows, [for (var i = 0; i < cols; i++) widths[i] ?? 8.43], rtl: rtl);
  }

  static int? _col(String? ref) {
    if (ref == null) return null;
    var n = 0;
    for (final ch in ref.codeUnits) {
      if (ch < 0x41 || ch > 0x5A) break;
      n = n * 26 + (ch - 0x40);
    }
    return n == 0 ? null : n - 1;
  }

  static String _value(XmlElement c, List<String> shared, _Styles styles, bool date1904) {
    final t = c.at('t');
    final v = c.el('v')?.innerText;
    switch (t) {
      case 's':
        final i = int.tryParse(v ?? '');
        return i != null && i < shared.length ? shared[i] : '';
      case 'inlineStr':
        return c.all('t').map((e) => e.innerText).join();
      case 'b':
        return v == '1' ? 'TRUE' : 'FALSE';
      case 'str' || 'e':
        return v ?? '';
    }
    if (v == null || v.isEmpty) return '';
    final n = double.tryParse(v);
    if (n == null) return v;
    final fmt = styles.format(int.tryParse(c.at('s') ?? '') ?? 0);
    if (fmt.isDate) {
      final base = date1904 ? DateTime.utc(1904) : DateTime.utc(1899, 12, 30);
      final d = base.add(Duration(milliseconds: (n * 86400000).round()));
      String two(int x) => x.toString().padLeft(2, '0');
      final date = '${d.year}-${two(d.month)}-${two(d.day)}';
      return fmt.hasTime && (d.hour + d.minute) > 0 ? '$date ${two(d.hour)}:${two(d.minute)}' : date;
    }
    if (fmt.percent) return '${_num(n * 100, fmt.decimals)}%';
    return _num(n, fmt.decimals, grouping: fmt.grouping);
  }

  static String _num(double n, int? decimals, {bool grouping = false}) {
    String s;
    if (decimals != null) {
      s = n.toStringAsFixed(decimals);
    } else if (n == n.roundToDouble() && n.abs() < 1e15) {
      s = n.toInt().toString();
    } else {
      s = n.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    if (!grouping) return s;
    final neg = s.startsWith('-');
    final parts = (neg ? s.substring(1) : s).split('.');
    final int = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
    return '${neg ? '-' : ''}$int${parts.length > 1 ? '.${parts[1]}' : ''}';
  }
}

class _Fmt {
  const _Fmt({this.isDate = false, this.hasTime = false, this.percent = false, this.decimals, this.grouping = false});
  final bool isDate, hasTime, percent, grouping;
  final int? decimals;
}

class _Styles {
  _Styles(OoxmlPackage pkg) {
    final root = pkg.xml('xl/styles.xml');
    if (root == null) return;
    final custom = <int, String>{
      for (final f in root.el('numFmts')?.els('numFmt') ?? const <Never>[])
        if (int.tryParse(f.at('numFmtId') ?? '') != null) int.parse(f.at('numFmtId')!): f.at('formatCode') ?? '',
    };
    for (final xf in root.el('cellXfs')?.els('xf') ?? const <Never>[]) {
      final id = int.tryParse(xf.at('numFmtId') ?? '') ?? 0;
      _xf.add(_fromId(id, custom[id]));
    }
  }

  final _xf = <_Fmt>[];

  _Fmt format(int s) => s < _xf.length ? _xf[s] : const _Fmt();

  static _Fmt _fromId(int id, String? code) {
    switch (id) {
      case 1:
        return const _Fmt(decimals: 0);
      case 2:
        return const _Fmt(decimals: 2);
      case 3:
        return const _Fmt(decimals: 0, grouping: true);
      case 4:
        return const _Fmt(decimals: 2, grouping: true);
      case 9:
        return const _Fmt(percent: true, decimals: 0);
      case 10:
        return const _Fmt(percent: true, decimals: 2);
      case >= 14 && <= 17:
        return const _Fmt(isDate: true);
      case >= 18 && <= 22 || >= 45 && <= 47:
        return const _Fmt(isDate: true, hasTime: true);
    }
    if (code == null) return const _Fmt();
    // Strip quoted text and colours before sniffing the format.
    final c = code.replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.'), '').toLowerCase();
    if (RegExp('[dy]').hasMatch(c) || c.contains('mmm')) {
      return _Fmt(isDate: true, hasTime: c.contains('h'));
    }
    final dot = c.indexOf('.');
    final decimals = dot < 0 ? null : RegExp(r'^[0#]+').firstMatch(c.substring(dot + 1))?.group(0)?.length;
    return _Fmt(
      percent: c.contains('%'),
      decimals: decimals ?? (c.contains('0') ? 0 : null),
      grouping: c.contains(','),
    );
  }
}

/// Lays sheets out as editable studio pages: a title, a header row with a
/// tint and grid lines, and one text item per non-empty cell. Columns keep
/// their relative Excel widths; Arabic / right-to-left sheets are mirrored.
class SheetLayout {
  SheetLayout({required this.fontId, required this.accent, required this.newId});
  final String fontId;
  final Color accent;
  final String Function() newId;

  final pages = <Size>[];
  final background = <OverlayItem>[];
  final content = <OverlayItem>[];

  static const _a4 = Size(595.28, 841.89);
  static const _margin = 28.0;
  static const _grid = Color(0xFFBDBDBD);

  void addSheet(SheetData sheet) {
    final cols = sheet.columnCount;
    if (cols == 0) return;
    final text = sheet.rows.expand((r) => r).join(' ');
    final rtl = sheet.rtl || mostlyArabic(text);
    var widths = [for (final w in sheet.colWidths) w == 0 ? 0.0 : w * 5.4 + 6];
    final natural = widths.fold(0.0, (a, b) => a + b);
    final size = natural > _a4.width - 2 * _margin || cols > 6 ? Size(_a4.height, _a4.width) : _a4;
    final inner = size.width - 2 * _margin;
    if (natural > inner * 0.6) widths = [for (final w in widths) w * inner / natural];
    final scale = inner / natural;
    final fontSize = scale < 0.55 ? 7.0 : (scale < 0.8 ? 8.0 : 9.0);
    final tint = Color.lerp(accent, const Color(0xFFFFFFFF), 0.85)!;
    final dir = rtl ? TextDir.rtl : TextDir.ltr;
    final tableWidth = widths.fold(0.0, (a, b) => a + b);
    double xOf(int col) {
      final before = widths.take(col).fold(0.0, (a, b) => a + b);
      return rtl ? size.width - _margin - before - widths[col] : _margin + before;
    }

    double rowHeight(List<String> row) {
      var lines = 1;
      for (var i = 0; i < row.length && i < widths.length; i++) {
        final w = widths[i] - 6;
        if (w <= 0 || row[i].isEmpty) continue;
        final est = row[i].split('\n').fold<int>(0, (n, l) => n + math.max(1, (l.length * fontSize * 0.52 / w).ceil()));
        lines = math.max(lines, math.min(est, 4));
      }
      return lines * fontSize * 1.4 + 7;
    }

    final header = sheet.rows.firstWhere((r) => r.any((c) => c.trim().isNotEmpty), orElse: () => const []);
    final headerIndex = sheet.rows.indexOf(header);
    var page = 0;
    late double y;
    void newPage() {
      pages.add(size);
      page = pages.length;
      content.add(
        TextItem(
          id: newId(),
          page: page,
          position: Offset(_margin, 18),
          width: inner,
          text: sheet.name,
          fontId: fontId,
          fontSize: 13,
          bold: true,
          color: Color.lerp(accent, const Color(0xFF000000), 0.25)!,
          direction: dir,
        ),
      );
      y = 48;
    }

    void drawRow(List<String> row, {required bool head}) {
      final h = rowHeight(row);
      final left = rtl ? size.width - _margin - tableWidth : _margin;
      if (head) {
        background.add(_rect(page, Rect.fromLTWH(left, y, tableWidth, h), fill: tint));
      }
      for (var i = 0; i < row.length && i < widths.length; i++) {
        final v = row[i].trim();
        if (v.isEmpty || widths[i] <= 0) continue;
        final numeric = RegExp(r'^[-+]?[\d,.]+%?$').hasMatch(v);
        content.add(
          TextItem(
            id: newId(),
            page: page,
            position: Offset(xOf(i) + 3, y + 3),
            width: widths[i] - 6,
            text: v,
            fontId: fontId,
            fontSize: fontSize,
            bold: head,
            align: numeric && !head ? TextAlignX.end : TextAlignX.start,
            direction: mostlyArabic(v) || (rtl && !numeric) ? TextDir.rtl : TextDir.ltr,
            lineHeight: 1.25,
          ),
        );
      }
      background.add(_line(page, Offset(left, y + h), Offset(left + tableWidth, y + h)));
      y += h;
    }

    void closeGrid(double top) {
      final left = rtl ? size.width - _margin - tableWidth : _margin;
      background.add(_line(page, Offset(left, top), Offset(left + tableWidth, top)));
      var x = 0.0;
      for (var i = 0; i <= widths.length; i++) {
        final gx = rtl ? size.width - _margin - x : _margin + x;
        background.add(_line(page, Offset(gx, top), Offset(gx, y)));
        if (i < widths.length) x += widths[i];
      }
    }

    newPage();
    var top = y;
    if (headerIndex >= 0) drawRow(header, head: true);
    for (var r = headerIndex + 1; r < sheet.rows.length; r++) {
      final row = sheet.rows[r];
      final h = rowHeight(row);
      if (y + h > size.height - _margin) {
        closeGrid(top);
        newPage();
        top = y;
        if (headerIndex >= 0) drawRow(header, head: true);
      }
      drawRow(row, head: false);
    }
    closeGrid(top);
  }

  ShapeItem _rect(int page, Rect r, {Color? fill}) => ShapeItem(
    id: newId(),
    page: page,
    shape: ShapeKind.rectangle,
    start: r.topLeft,
    end: r.bottomRight,
    strokeColor: fill ?? _grid,
    fillColor: fill,
    strokeWidth: 0.1,
  );

  ShapeItem _line(int page, Offset a, Offset b) =>
      ShapeItem(id: newId(), page: page, shape: ShapeKind.line, start: a, end: b, strokeColor: _grid, strokeWidth: 0.6);
}
