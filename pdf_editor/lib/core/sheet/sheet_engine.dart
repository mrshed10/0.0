import 'dart:math' as math;

import '../arabic/text_spec.dart';
import 'formula.dart';
import 'sheet_model.dart';

/// Values of a workbook's cells, with formulas evaluated lazily and cached.
/// Call [invalidate] after any change.
class Calc implements CellSource {
  Calc(this.book);
  final Workbook book;

  final _cache = <int, Object?>{};
  final _visiting = <int>{};

  static int _key(int s, int r, int c) => (s << 50) | (r << 20) | c;

  void invalidate() => _cache.clear();

  @override
  int sheetIndex(String name) => book.indexOfSheet(name);

  @override
  int lastRow(int sheet) => sheet < book.sheets.length ? book.sheets[sheet].lastRow : -1;

  @override
  int lastCol(int sheet) => sheet < book.sheets.length ? book.sheets[sheet].lastCol : -1;

  @override
  Object? valueAt(int sheet, int row, int col) {
    if (sheet < 0 || sheet >= book.sheets.length || row < 0 || col < 0) return FormulaError.ref;
    final cell = book.sheets[sheet].cell(row, col);
    if (cell == null) return null;
    if (!cell.isFormula) return literal(cell.raw, cell.style);
    final k = _key(sheet, row, col);
    if (_cache.containsKey(k)) return _cache[k];
    if (_visiting.contains(k)) return FormulaError.circ;
    _visiting.add(k);
    final v = Formula.evaluate(cell.raw.substring(1), this, sheet);
    _visiting.remove(k);
    return _cache[k] = v;
  }

  /// Value of a typed (non-formula) entry.
  static Object? literal(String raw, CellStyle style) {
    if (raw.isEmpty) return null;
    if (raw.startsWith("'")) return raw.substring(1);
    if (style.format.kind == NumKind.text) return raw;
    final n = SheetValues.parseNumber(raw);
    if (n != null) return n;
    final up = raw.toUpperCase();
    if (up == 'TRUE') return true;
    if (up == 'FALSE') return false;
    if (FormulaError.codes.contains(up)) return FormulaError(up);
    return raw;
  }

  Object? value(int r, int c) => valueAt(book.active, r, c);

  /// Display text of a cell.
  String display(int sheet, int r, int c, {bool arabicNames = false}) {
    final cell = book.sheets[sheet].cell(r, c);
    if (cell == null || cell.raw.isEmpty) return '';
    if (!cell.isFormula && cell.style.format.kind == NumKind.text) return cell.raw;
    return SheetValues.format(valueAt(sheet, r, c), cell.style.format, arabicNames: arabicNames);
  }

  /// Horizontal placement of a cell's text: General puts text at the start,
  /// numbers at the end and booleans / errors in the middle, as Excel does.
  TextAlignX alignOf(int sheet, int r, int c) {
    final s = book.sheets[sheet].style(r, c);
    switch (s.hAlign) {
      case HAlign.left:
        return TextAlignX.start;
      case HAlign.center:
        return TextAlignX.center;
      case HAlign.right:
        return TextAlignX.end;
      case HAlign.general:
        final v = valueAt(sheet, r, c);
        if (v is double) return TextAlignX.end;
        if (v is bool || v is FormulaError) return TextAlignX.center;
        return TextAlignX.start;
    }
  }
}

/// A copied block of cells.
class ClipBlock {
  ClipBlock(this.origin, this.cells, {this.cut = false});
  final CellRef origin;

  /// rows × cols, null for empty cells.
  final List<List<Cell?>> cells;
  final bool cut;
  int get rows => cells.length;
  int get cols => cells.isEmpty ? 0 : cells.first.length;
}

/// Editing operations on a workbook. Formulas everywhere are kept pointing at
/// the same data when rows or columns move.
class SheetOps {
  SheetOps._();

  /// Text that stores a number exactly.
  static String numText(double v) => v == v.roundToDouble() && v.abs() < 1e15 ? v.toInt().toString() : v.toString();

  /// What the formula bar shows for a cell (a date as a date, a percentage
  /// with %, formulas as typed).
  static String editText(Sheet s, int r, int c) {
    final cell = s.cell(r, c);
    if (cell == null) return '';
    final raw = cell.raw;
    if (cell.isFormula) return raw;
    final f = cell.style.format;
    final n = SheetValues.parseNumber(raw);
    if (n == null || f.kind == NumKind.text) return raw;
    return switch (f.kind) {
      NumKind.percent => '${SheetValues.generalNumber(SheetValues.round(n * 100, 10))}%',
      NumKind.date => SheetValues.date(n, 'yyyy-mm-dd'),
      NumKind.time => SheetValues.date(n, n.truncate() != 0 ? 'yyyy-mm-dd hh:mm:ss' : 'hh:mm:ss'),
      NumKind.dateTime => SheetValues.date(n, 'yyyy-mm-dd hh:mm:ss'),
      _ => raw,
    };
  }

  /// Stores what the user typed in a cell. Numbers, percentages, currency,
  /// dates and times are recognised (the cell's format follows when it is
  /// General). Returns false when a drop-down list does not allow [input].
  static bool setInput(Workbook b, int si, int r, int c, String input) {
    final s = b.sheets[si];
    final v = s.validationAt(r, c);
    if (v != null && input.trim().isNotEmpty && !input.startsWith('=')) {
      final ok = v.options.any((o) => o.trim().toLowerCase() == input.trim().toLowerCase());
      if (!ok) return false;
      input = v.options.firstWhere((o) => o.trim().toLowerCase() == input.trim().toLowerCase());
    }
    final style = s.style(r, c);
    if (input.startsWith('=') && input.length > 1) {
      s.setRaw(r, c, input);
      return true;
    }
    if (style.format.kind == NumKind.text) {
      s.setRaw(r, c, input);
      return true;
    }
    final parsed = SheetValues.parseInput(input);
    if (parsed == null) {
      s.setRaw(r, c, input);
      return true;
    }
    final (value, fmt) = parsed;
    s.setRaw(r, c, numText(value));
    final keep =
        style.format.kind != NumKind.general &&
        !(style.format.isDateLike != fmt.isDateLike && fmt.kind != NumKind.general);
    if (fmt.kind != NumKind.general && !keep) s.setStyle(r, c, style.copyWith(format: fmt));
    return true;
  }

  // ------------------------------------------------- rows and columns

  static void insertRows(Workbook b, int si, int at, int n) => _axis(b, si, rows: true, at: at, count: n);
  static void deleteRows(Workbook b, int si, int at, int n) => _axis(b, si, rows: true, at: at, count: -n);
  static void insertCols(Workbook b, int si, int at, int n) => _axis(b, si, rows: false, at: at, count: n);
  static void deleteCols(Workbook b, int si, int at, int n) => _axis(b, si, rows: false, at: at, count: -n);

  /// New index of [i] after the change, null when deleted.
  static int? _move(int i, int at, int count) {
    if (count > 0) return i >= at ? i + count : i;
    final end = at - count;
    if (i >= at && i < end) return null;
    return i >= end ? i + count : i;
  }

  static (int, int)? _span(int a, int b, int at, int count) {
    if (count > 0) return (a >= at ? a + count : a, b >= at ? b + count : b);
    final n = -count, end = at + n;
    if (a >= at && b < end) return null;
    final na = a >= end ? a - n : (a >= at ? at : a);
    final nb = b >= end ? b - n : (b >= at ? at - 1 : b);
    return nb < na ? null : (na, nb);
  }

  static void _axis(Workbook b, int si, {required bool rows, required int at, required int count}) {
    if (count == 0) return;
    final s = b.sheets[si];
    final cells = <int, Map<int, Cell>>{};
    for (final re in s.cells.entries) {
      for (final ce in re.value.entries) {
        final r = rows ? _move(re.key, at, count) : re.key;
        final c = rows ? ce.key : _move(ce.key, at, count);
        if (r == null || c == null) continue;
        (cells[r] ??= {})[c] = ce.value;
      }
    }
    s.cells
      ..clear()
      ..addAll(cells);
    final sizes = rows ? s.rowHeights : s.colWidths;
    final moved = <int, double>{};
    for (final e in sizes.entries) {
      final i = _move(e.key, at, count);
      if (i != null) moved[i] = e.value;
    }
    sizes
      ..clear()
      ..addAll(moved);
    CellRange? fix(CellRange g) {
      if (rows) {
        final sp = _span(g.top, g.bottom, at, count);
        return sp == null ? null : CellRange(sp.$1, g.left, sp.$2, g.right);
      }
      final sp = _span(g.left, g.right, at, count);
      return sp == null ? null : CellRange(g.top, sp.$1, g.bottom, sp.$2);
    }

    final merges = [for (final g in s.merges) ?fix(g)].where((g) => !g.isSingle).toList();
    s.merges
      ..clear()
      ..addAll(merges);
    for (final v in [...s.validations]) {
      final g = fix(v.range);
      if (g == null) {
        s.validations.remove(v);
      } else {
        v.range = g;
      }
    }
    if (!rows) {
      final f = <int, Set<String>>{};
      for (final e in s.filters.entries) {
        final i = _move(e.key, at, count);
        if (i != null) f[i] = e.value;
      }
      s.filters
        ..clear()
        ..addAll(f);
    }
    for (final (sj, sheet) in b.sheets.indexed) {
      for (final row in sheet.cells.values) {
        for (final cell in row.values) {
          if (!cell.isFormula) continue;
          cell.raw =
              '=${Formula.insertOrDelete(cell.raw.substring(1), rows: rows, at: at, count: count, affects: (p) => p == null ? sj == si : b.indexOfSheet(p) == si)}';
        }
      }
    }
  }

  // --------------------------------------------------------- data tools

  /// Rows of the data below the header (or all rows when there is none).
  static (int, int) dataRows(Sheet s, {required bool header}) => (header ? 1 : 0, s.lastRow);

  /// Moves whole rows: [order][i] is the old row placed at row start + i.
  static void _reorder(Sheet s, int start, List<int> order) {
    final oldCells = {for (final r in order) r: s.cells.remove(r)};
    final oldHeights = {for (final r in order) r: s.rowHeights.remove(r)};
    for (final (i, old) in order.indexed) {
      final nr = start + i;
      final row = oldCells[old];
      if (row != null) {
        for (final cell in row.values) {
          if (cell.isFormula && nr != old) cell.raw = '=${Formula.shift(cell.raw.substring(1), nr - old, 0)}';
        }
        s.cells[nr] = row;
      }
      final h = oldHeights[old];
      if (h != null) s.rowHeights[nr] = h;
    }
  }

  /// Sorts the rows under the header by column [col]. Empty cells go last.
  /// Returns false when merged cells are in the way.
  static bool sort(Workbook b, int si, Calc calc, int col, {bool ascending = true, bool header = true}) {
    final s = b.sheets[si];
    final (start, end) = dataRows(s, header: header);
    if (end <= start) return true;
    if (s.merges.any((g) => g.bottom >= start && g.rows > 1)) return false;
    calc.invalidate();
    final keys = {for (var r = start; r <= end; r++) r: calc.valueAt(si, r, col)};
    final order = [for (var r = start; r <= end; r++) r];
    int cmp(int a, int bRow) {
      final x = keys[a], y = keys[bRow];
      final ex = x == null || x == '', ey = y == null || y == '';
      if (ex || ey) return ex == ey ? a.compareTo(bRow) : (ex ? 1 : -1);
      final ax = x is FormulaError ? 3 : 0, ay = y is FormulaError ? 3 : 0;
      if (ax != ay) return ax.compareTo(ay);
      var c = _compare(x, y);
      if (!ascending) c = -c;
      return c != 0 ? c : a.compareTo(bRow);
    }

    order.sort(cmp);
    _reorder(s, start, order);
    calc.invalidate();
    return true;
  }

  static int _compare(Object? a, Object? b) {
    int rank(Object? v) => v is double ? 0 : (v is String ? 1 : 2);
    final ra = rank(a), rb = rank(b);
    if (ra != rb) return ra.compareTo(rb);
    if (a is double) return a.compareTo(b as double);
    if (a is String) return _textKey(a).compareTo(_textKey(b as String));
    return '$a'.compareTo('$b');
  }

  /// Sort key that orders Arabic letters regardless of hamza forms.
  static String _textKey(String s) =>
      s.toLowerCase().replaceAll(RegExp('[أإآٱ]'), 'ا').replaceAll('ى', 'ي').replaceAll('ة', 'ه');

  /// Rows hidden by the filter.
  static Set<int> hiddenRows(Sheet s, Calc calc, int si) {
    if (!s.filterOn || s.filters.values.every((v) => v.isEmpty)) return const {};
    final out = <int>{};
    for (var r = 1; r <= s.lastRow; r++) {
      for (final e in s.filters.entries) {
        if (e.value.isNotEmpty && e.value.contains(calc.display(si, r, e.key))) {
          out.add(r);
          break;
        }
      }
    }
    return out;
  }

  /// Distinct values (display text → count) of column [col] under the header.
  static Map<String, int> columnValues(Sheet s, Calc calc, int si, int col) {
    final out = <String, int>{};
    for (var r = 1; r <= s.lastRow; r++) {
      final t = calc.display(si, r, col);
      out[t] = (out[t] ?? 0) + 1;
    }
    final keys = out.keys.toList()
      ..sort((a, b) => a.isEmpty ? 1 : (b.isEmpty ? -1 : _textKey(a).compareTo(_textKey(b))));
    return {for (final k in keys) k: out[k]!};
  }

  /// Removes rows whose values in [cols] repeat an earlier row (ignoring
  /// case). Empty rows are left alone. Returns how many rows went.
  static int removeDuplicates(Workbook b, int si, Calc calc, Set<int> cols, {bool header = true}) {
    final s = b.sheets[si];
    final (start, end) = dataRows(s, header: header);
    if (end < start || cols.isEmpty) return 0;
    calc.invalidate();
    final seen = <String>{};
    final keep = <int>[];
    var removed = 0;
    for (var r = start; r <= end; r++) {
      final parts = [for (final c in cols.toList()..sort()) calc.display(si, r, c).trim().toLowerCase()];
      if (parts.every((p) => p.isEmpty)) {
        keep.add(r);
        continue;
      }
      if (seen.add(parts.join('\u0001'))) {
        keep.add(r);
      } else {
        removed++;
      }
    }
    if (removed == 0) return 0;
    final drop = [for (var r = start; r <= end; r++) r].where((r) => !keep.contains(r)).toList();
    for (final r in drop) {
      s.cells.remove(r);
      s.rowHeights.remove(r);
    }
    _reorder(s, start, keep);
    calc.invalidate();
    return removed;
  }

  // ------------------------------------------------------------- cells

  /// Merges [g] keeping the top-left value and centres it.
  static void mergeCenter(Sheet s, CellRange g, {bool center = true}) {
    if (g.isSingle) return;
    s.merges.removeWhere((m) => m.intersects(g));
    for (final ref in g.cells) {
      if (ref == g.start) continue;
      final cell = s.cell(ref.row, ref.col);
      if (cell != null) s.setRaw(ref.row, ref.col, '');
    }
    s.merges.add(g);
    if (center) {
      final st = s.style(g.top, g.left);
      s.setStyle(g.top, g.left, st.copyWith(hAlign: HAlign.center, vAlign: VAlign.middle));
    }
  }

  static void unmerge(Sheet s, CellRange g) => s.merges.removeWhere((m) => m.intersects(g));

  /// The selection grown to cover every merge it touches.
  static CellRange expand(Sheet s, CellRange g) {
    var out = g;
    var changed = true;
    while (changed) {
      changed = false;
      for (final m in s.merges) {
        if (m.intersects(out) &&
            (m.top < out.top || m.left < out.left || m.bottom > out.bottom || m.right > out.right)) {
          out = CellRange(
            math.min(out.top, m.top),
            math.min(out.left, m.left),
            math.max(out.bottom, m.bottom),
            math.max(out.right, m.right),
          );
          changed = true;
        }
      }
    }
    return out;
  }

  static void clear(Sheet s, CellRange g, {bool contents = true, bool formats = true}) {
    for (final ref in g.cells) {
      final cell = s.cell(ref.row, ref.col);
      if (cell == null) continue;
      if (contents) cell.raw = '';
      if (formats) cell.style = CellStyle.plain;
      s.put(ref.row, ref.col, cell);
    }
    if (formats) s.merges.removeWhere((m) => g.contains(m.top, m.left) && g.contains(m.bottom, m.right));
  }

  static void applyStyle(Sheet s, CellRange g, CellStyle Function(CellStyle) f) {
    for (final ref in g.cells) {
      s.setStyle(ref.row, ref.col, f(s.style(ref.row, ref.col)));
    }
  }

  static ClipBlock copy(Sheet s, CellRange g, {bool cut = false}) => ClipBlock(g.start, [
    for (var r = g.top; r <= g.bottom; r++) [for (var c = g.left; c <= g.right; c++) s.cell(r, c)?.copy()],
  ], cut: cut);

  /// Tab-separated display text (for other apps).
  static String copyText(Calc calc, int si, CellRange g) => [
    for (var r = g.top; r <= g.bottom; r++) [for (var c = g.left; c <= g.right; c++) calc.display(si, r, c)].join('\t'),
  ].join('\n');

  /// Pastes [block] with its top-left at [at]. Copied formulas follow the
  /// move; cut ones keep their references. Returns the pasted area.
  static CellRange paste(Sheet s, CellRef at, ClipBlock block) {
    final dr = at.row - block.origin.row, dc = at.col - block.origin.col;
    for (var i = 0; i < block.rows; i++) {
      for (var j = 0; j < block.cols; j++) {
        final src = block.cells[i][j];
        final cell = src?.copy();
        if (cell != null && cell.isFormula && !block.cut) cell.raw = '=${Formula.shift(cell.raw.substring(1), dr, dc)}';
        s.put(at.row + i, at.col + j, cell);
      }
    }
    return CellRange(at.row, at.col, at.row + block.rows - 1, at.col + block.cols - 1);
  }

  /// Pastes tab-separated text from another app.
  static CellRange pasteText(Workbook b, int si, CellRef at, String text) {
    final lines = text.replaceAll('\r\n', '\n').split('\n');
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    var width = 1;
    for (final (i, line) in lines.indexed) {
      final parts = line.split('\t');
      width = math.max(width, parts.length);
      for (final (j, v) in parts.indexed) {
        setInput(b, si, at.row + i, at.col + j, v);
      }
    }
    return CellRange(at.row, at.col, at.row + (lines.isEmpty ? 0 : lines.length - 1), at.col + width - 1);
  }

  /// "=SUM(...)" over the numbers right above [at] (or before it in the
  /// row), as AutoSum suggests.
  static String autoSum(Sheet s, Calc calc, int si, CellRef at) {
    bool isNum(int r, int c) => calc.valueAt(si, r, c) is double;
    var r = at.row - 1;
    while (r >= 0 && s.raw(r, at.col).isEmpty) {
      r--;
    }
    if (r >= 0 && isNum(r, at.col)) {
      final bottom = r;
      while (r - 1 >= 0 && isNum(r - 1, at.col)) {
        r--;
      }
      return '=SUM(${CellRange(r, at.col, bottom, at.col).a1})';
    }
    var c = at.col - 1;
    while (c >= 0 && s.raw(at.row, c).isEmpty) {
      c--;
    }
    if (c >= 0 && isNum(at.row, c)) {
      final right = c;
      while (c - 1 >= 0 && isNum(at.row, c - 1)) {
        c--;
      }
      return '=SUM(${CellRange(at.row, c, at.row, right).a1})';
    }
    return '=SUM()';
  }

  static void setValidation(Sheet s, CellRange g, List<String> options) {
    s.validations.removeWhere(
      (v) => g.contains(v.range.top, v.range.left) && g.contains(v.range.bottom, v.range.right),
    );
    if (options.isNotEmpty) s.validations.add(DataValidation(g, options));
  }

  /// Renames sheet [si] and the formulas that name it.
  static void renameSheet(Workbook b, int si, String name) {
    final old = b.sheets[si].name;
    b.sheets[si].name = name;
    for (final sheet in b.sheets) {
      for (final row in sheet.cells.values) {
        for (final cell in row.values) {
          if (cell.isFormula) cell.raw = '=${Formula.renameSheet(cell.raw.substring(1), old, name)}';
        }
      }
    }
  }
}
