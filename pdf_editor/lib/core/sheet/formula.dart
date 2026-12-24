import 'dart:math' as math;

import 'sheet_model.dart';

/// A formula error value (#DIV/0!, #VALUE!, …).
class FormulaError {
  const FormulaError(this.code);
  final String code;

  static const div0 = FormulaError('#DIV/0!');
  static const value = FormulaError('#VALUE!');
  static const ref = FormulaError('#REF!');
  static const name = FormulaError('#NAME?');
  static const na = FormulaError('#N/A');
  static const num = FormulaError('#NUM!');
  static const circ = FormulaError('#CIRC!');
  static const parse = FormulaError('#ERROR!');

  static const codes = ['#DIV/0!', '#VALUE!', '#REF!', '#NAME?', '#N/A', '#NUM!', '#NULL!'];

  @override
  bool operator ==(Object other) => other is FormulaError && other.code == code;

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => code;
}

/// A block of values from a range reference.
class RangeValue {
  RangeValue(this.rows);
  final List<List<Object?>> rows;
  int get height => rows.length;
  int get width => rows.isEmpty ? 0 : rows.first.length;
  Iterable<Object?> get values => rows.expand((r) => r);
}

/// What formulas read cells from.
abstract class CellSource {
  /// Value of a cell: double, String, bool, [FormulaError] or null (empty).
  Object? valueAt(int sheet, int row, int col);

  /// Index of the sheet called [name]; -1 when unknown.
  int sheetIndex(String name);

  int lastRow(int sheet);
  int lastCol(int sheet);
}

// ---------------------------------------------------------------- tokens

enum _T { number, string, bool, error, ref, col, ident, op, lparen, rparen, comma, end }

class _Tok {
  _Tok(this.kind, this.text, this.start, this.end, {this.sheet, this.sheetText = '', this.row = 0, this.col = 0});
  final _T kind;
  final String text;
  final int start;
  final int end;

  /// Sheet prefix (unquoted) and its exact source text including "!".
  final String? sheet;
  final String sheetText;
  final int row;
  final int col;
  bool get absRow => text.contains(RegExp(r'\$\d'));
  bool get absCol => text.startsWith(r'$');
}

final _refRe = RegExp(r'^(\$?)([A-Za-z]{1,3})(\$?)(\d{1,7})');
final _colRe = RegExp(r'^(\$?)([A-Za-z]{1,3})(?=\s*:)');
final _numRe = RegExp(r'^(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?');
// Arabic letters only (not the Arabic comma / semicolon, which separate).
final _wordRe = RegExp(r'^[A-Za-z_\u0621-\u064A\u066E-\u06D3][A-Za-z0-9_.\u0621-\u0669\u066E-\u06D3]*');

String _westernDigits(String s) =>
    s.replaceAllMapped(RegExp('[\u0660-\u0669\u06F0-\u06F9]'), (m) => '${(m[0]!.codeUnitAt(0) & 0xF) % 10}');

List<_Tok> _tokenize(String src) {
  final out = <_Tok>[];
  var i = 0;
  while (i < src.length) {
    final ch = src[i];
    if (ch == ' ' || ch == '\n' || ch == '\t' || ch == '\u00A0') {
      i++;
      continue;
    }
    final rest = src.substring(i);
    // Strings.
    if (ch == '"') {
      final b = StringBuffer();
      var j = i + 1;
      while (j < src.length) {
        if (src[j] == '"') {
          if (j + 1 < src.length && src[j + 1] == '"') {
            b.write('"');
            j += 2;
            continue;
          }
          break;
        }
        b.write(src[j]);
        j++;
      }
      if (j >= src.length) throw const FormatException('unterminated string');
      out.add(_Tok(_T.string, b.toString(), i, j + 1));
      i = j + 1;
      continue;
    }
    // Error literals.
    if (ch == '#') {
      final code = FormulaError.codes.firstWhere((c) => rest.toUpperCase().startsWith(c), orElse: () => '');
      if (code.isEmpty) throw const FormatException('bad error literal');
      out.add(_Tok(_T.error, code, i, i + code.length));
      i += code.length;
      continue;
    }
    // Sheet prefix: 'Name'!A1 or Name!A1.
    String? sheet;
    var sheetText = '';
    var j = i;
    if (ch == "'") {
      final close = src.indexOf("'!", i + 1);
      if (close > i) {
        sheet = src.substring(i + 1, close).replaceAll("''", "'");
        j = close + 2;
      }
    } else {
      final w = _wordRe.firstMatch(rest);
      if (w != null && i + w[0]!.length < src.length && src[i + w[0]!.length] == '!') {
        sheet = w[0];
        j = i + w[0]!.length + 1;
      }
    }
    if (sheet != null) sheetText = src.substring(i, j);
    final after = src.substring(j);
    final ref = _refRe.firstMatch(after);
    if (ref != null) {
      final end = j + ref[0]!.length;
      final next = end < src.length ? src[end] : '';
      // Not a function name like LOG10( and not part of a longer word.
      if (next != '(' && !RegExp(r'[A-Za-z0-9_.]').hasMatch(next)) {
        out.add(
          _Tok(
            _T.ref,
            ref[0]!,
            i,
            end,
            sheet: sheet,
            sheetText: sheetText,
            row: int.parse(ref[4]!) - 1,
            col: CellRef.colIndex(ref[2]!)!,
          ),
        );
        i = end;
        continue;
      }
    }
    final col = _colRe.firstMatch(after);
    if (col != null && (sheet != null || out.isEmpty || out.last.kind != _T.ref)) {
      final end = j + col[0]!.length;
      out.add(_Tok(_T.col, col[0]!, i, end, sheet: sheet, sheetText: sheetText, col: CellRef.colIndex(col[2]!)!));
      i = end;
      continue;
    }
    if (sheet != null) throw const FormatException('bad reference');
    // Column after a ":" (the second half of A:C).
    if (out.isNotEmpty &&
        out.last.kind == _T.op &&
        out.last.text == ':' &&
        out.length >= 2 &&
        out[out.length - 2].kind == _T.col) {
      final c = RegExp(r'^(\$?)([A-Za-z]{1,3})(?![A-Za-z0-9(])').firstMatch(rest);
      if (c != null) {
        out.add(_Tok(_T.col, c[0]!, i, i + c[0]!.length, col: CellRef.colIndex(c[2]!)!));
        i += c[0]!.length;
        continue;
      }
    }
    final n = _numRe.firstMatch(rest);
    if (n != null) {
      out.add(_Tok(_T.number, n[0]!, i, i + n[0]!.length));
      i += n[0]!.length;
      continue;
    }
    final w = _wordRe.firstMatch(rest);
    if (w != null) {
      final up = w[0]!.toUpperCase();
      out.add(_Tok(up == 'TRUE' || up == 'FALSE' ? _T.bool : _T.ident, w[0]!, i, i + w[0]!.length));
      i += w[0]!.length;
      continue;
    }
    final two = rest.length >= 2 ? rest.substring(0, 2) : '';
    if (two == '<=' || two == '>=' || two == '<>') {
      out.add(_Tok(_T.op, two, i, i + 2));
      i += 2;
      continue;
    }
    switch (ch) {
      case '+' || '-' || '*' || '/' || '^' || '&' || '=' || '<' || '>' || '%' || ':':
        out.add(_Tok(_T.op, ch, i, i + 1));
      case '(':
        out.add(_Tok(_T.lparen, ch, i, i + 1));
      case ')':
        out.add(_Tok(_T.rparen, ch, i, i + 1));
      // Excel's separators: comma, semicolon (some locales) and Arabic comma.
      case ',' || ';' || '،' || '؛':
        out.add(_Tok(_T.comma, ch, i, i + 1));
      default:
        throw FormatException('unexpected "$ch"');
    }
    i++;
  }
  out.add(_Tok(_T.end, '', src.length, src.length));
  return out;
}

// ------------------------------------------------------------------- AST

sealed class FNode {
  const FNode();
}

class _Num extends FNode {
  const _Num(this.v);
  final double v;
}

class _Str extends FNode {
  const _Str(this.v);
  final String v;
}

class _Bool extends FNode {
  const _Bool(this.v);
  final bool v;
}

class _Err extends FNode {
  const _Err(this.e);
  final FormulaError e;
}

class _Empty extends FNode {
  const _Empty();
}

class _Ref extends FNode {
  const _Ref(this.sheet, this.row, this.col);
  final String? sheet;
  final int row;
  final int col;
}

/// Rows -1 mean whole columns.
class _Range extends FNode {
  const _Range(this.sheet, this.r1, this.c1, this.r2, this.c2);
  final String? sheet;
  final int r1;
  final int c1;
  final int r2;
  final int c2;
}

class _Unary extends FNode {
  const _Unary(this.op, this.e);
  final String op;
  final FNode e;
}

class _Bin extends FNode {
  const _Bin(this.op, this.a, this.b);
  final String op;
  final FNode a;
  final FNode b;
}

class _Call extends FNode {
  const _Call(this.name, this.args);
  final String name;
  final List<FNode> args;
}

class _Parser {
  _Parser(this.t);
  final List<_Tok> t;
  var i = 0;

  _Tok get peek => t[i];
  _Tok next() => t[i++];
  bool isOp(String s) => peek.kind == _T.op && peek.text == s;

  FNode parse() {
    final e = compare();
    if (peek.kind != _T.end) throw FormatException('unexpected "${peek.text}"');
    return e;
  }

  FNode compare() {
    var a = concat();
    while (peek.kind == _T.op && ['=', '<>', '<', '>', '<=', '>='].contains(peek.text)) {
      final op = next().text;
      a = _Bin(op, a, concat());
    }
    return a;
  }

  FNode concat() {
    var a = additive();
    while (isOp('&')) {
      next();
      a = _Bin('&', a, additive());
    }
    return a;
  }

  FNode additive() {
    var a = multiplicative();
    while (isOp('+') || isOp('-')) {
      final op = next().text;
      a = _Bin(op, a, multiplicative());
    }
    return a;
  }

  FNode multiplicative() {
    var a = power();
    while (isOp('*') || isOp('/')) {
      final op = next().text;
      a = _Bin(op, a, power());
    }
    return a;
  }

  FNode power() {
    var a = unary();
    while (isOp('^')) {
      next();
      a = _Bin('^', a, unary());
    }
    return a;
  }

  FNode unary() {
    if (isOp('-') || isOp('+')) {
      final op = next().text;
      final e = unary();
      return op == '-' ? _Unary('-', e) : e;
    }
    return percent();
  }

  FNode percent() {
    var e = primary();
    while (isOp('%')) {
      next();
      e = _Bin('/', e, const _Num(100));
    }
    return e;
  }

  FNode primary() {
    final k = next();
    switch (k.kind) {
      case _T.number:
        return _Num(double.parse(k.text));
      case _T.string:
        return _Str(k.text);
      case _T.bool:
        return _Bool(k.text.toUpperCase() == 'TRUE');
      case _T.error:
        return _Err(FormulaError(k.text));
      case _T.ref:
        if (isOp(':') && (t[i + 1].kind == _T.ref)) {
          next();
          final b = next();
          return _Range(k.sheet, k.row, k.col, b.row, b.col);
        }
        return _Ref(k.sheet, k.row, k.col);
      case _T.col:
        if (!isOp(':') || t[i + 1].kind != _T.col) throw const FormatException('bad column range');
        next();
        final b = next();
        return _Range(k.sheet, -1, k.col, -1, b.col);
      case _T.lparen:
        final e = compare();
        if (next().kind != _T.rparen) throw const FormatException('missing )');
        return e;
      case _T.ident:
        if (peek.kind != _T.lparen) throw FormatException('unknown name ${k.text}');
        next();
        final args = <FNode>[];
        if (peek.kind == _T.rparen) {
          next();
          return _Call(k.text.toUpperCase(), args);
        }
        while (true) {
          args.add(peek.kind == _T.comma || peek.kind == _T.rparen ? const _Empty() : compare());
          final sep = next();
          if (sep.kind == _T.rparen) break;
          if (sep.kind != _T.comma) throw const FormatException('expected , or )');
        }
        return _Call(k.text.toUpperCase(), args);
      default:
        throw FormatException('unexpected "${k.text}"');
    }
  }
}

// ------------------------------------------------------------- evaluator

/// Parses and evaluates formulas (the text after "=").
class Formula {
  Formula._();

  static const functions = [
    'SUM',
    'AVERAGE',
    'COUNT',
    'MIN',
    'MAX',
    'IF',
    'ROUND',
    'SUMIF',
    'COUNTA',
    'COUNTIF',
    'AVERAGEIF',
    'IFERROR',
    'ABS',
    'AND',
    'OR',
    'NOT',
    'CONCATENATE',
    'TODAY',
  ];

  static final _cache = <String, Object>{};

  /// The AST of [formula] (without "="), or a [FormulaError] when it does not
  /// parse.
  static Object parse(String formula) {
    final cached = _cache[formula];
    if (cached != null) return cached;
    Object result;
    try {
      result = _Parser(_tokenize(_westernDigits(formula))).parse();
    } on FormatException {
      result = FormulaError.parse;
    }
    if (_cache.length > 4000) _cache.clear();
    return _cache[formula] = result;
  }

  /// True when [formula] parses.
  static bool isValid(String formula) => parse(formula) is FNode;

  /// Evaluates [formula] on sheet [sheet] of [src]. Never throws.
  static Object? evaluate(String formula, CellSource src, int sheet) {
    final ast = parse(formula);
    if (ast is! FNode) return ast;
    final v = _Eval(src, sheet).eval(ast);
    if (v is RangeValue) return v.height == 1 && v.width == 1 ? v.rows[0][0] ?? 0.0 : FormulaError.value;
    return v ?? 0.0;
  }

  /// Cells [formula] reads directly (single refs and ranges on [sheet]),
  /// used to find a contiguous block for AutoSum and for tests.
  static bool referencesCell(String formula, int row, int col) {
    final ast = parse(formula);
    if (ast is! FNode) return false;
    var hit = false;
    void walk(FNode n) {
      switch (n) {
        case _Ref(:final sheet, row: final r, col: final c):
          if (sheet == null && r == row && c == col) hit = true;
        case _Range(:final sheet, :final r1, :final c1, :final r2, :final c2):
          if (sheet == null && col >= c1 && col <= c2 && (r1 < 0 || (row >= r1 && row <= r2))) hit = true;
        case _Unary(:final e):
          walk(e);
        case _Bin(:final a, :final b):
          walk(a);
          walk(b);
        case _Call(:final args):
          args.forEach(walk);
        default:
      }
    }

    walk(ast);
    return hit;
  }

  // ------------------------------------------------------- rewriting

  /// Rewrites every reference of [formula] (without "="). [map] gets the
  /// sheet prefix and the rows/columns (r2/c2 equal r1/c1 for single cells;
  /// rows are -1 for whole columns) and returns the new ones, or null for
  /// #REF!. Text other than references is kept as typed.
  static String mapRefs(
    String formula,
    (int, int, int, int)? Function(
      String? sheet,
      int r1,
      int c1,
      int r2,
      int c2,
      bool absR1,
      bool absC1,
      bool absR2,
      bool absC2,
    )
    map,
  ) {
    List<_Tok> toks;
    try {
      toks = _tokenize(formula);
    } on FormatException {
      return formula;
    }
    final out = StringBuffer();
    var pos = 0;
    String cellText(String prefix, int r, int c, bool ar, bool ac) =>
        '$prefix${ac ? r'$' : ''}${CellRef.colName(c)}${ar ? r'$' : ''}${r + 1}';
    String colText(String prefix, int c, bool ac) => '$prefix${ac ? r'$' : ''}${CellRef.colName(c)}';
    for (var k = 0; k < toks.length; k++) {
      final a = toks[k];
      if (a.kind != _T.ref && a.kind != _T.col) continue;
      var end = a;
      _Tok? b;
      if (k + 2 < toks.length && toks[k + 1].kind == _T.op && toks[k + 1].text == ':' && toks[k + 2].kind == a.kind) {
        b = toks[k + 2];
        end = b;
      }
      final isCol = a.kind == _T.col;
      final r1 = isCol ? -1 : a.row, r2 = isCol ? -1 : (b?.row ?? a.row);
      final c1 = a.col, c2 = b?.col ?? a.col;
      final res = map(a.sheet, r1, c1, r2, c2, a.absRow, a.absCol, b?.absRow ?? a.absRow, b?.absCol ?? a.absCol);
      out.write(formula.substring(pos, a.start));
      if (res == null) {
        out.write('#REF!');
      } else if (isCol) {
        out.write('${colText(a.sheetText, res.$2, a.absCol)}:${colText('', res.$4, b?.absCol ?? a.absCol)}');
      } else if (b == null) {
        out.write(cellText(a.sheetText, res.$1, res.$2, a.absRow, a.absCol));
      } else {
        out.write(
          '${cellText(a.sheetText, res.$1, res.$2, a.absRow, a.absCol)}:${cellText('', res.$3, res.$4, b.absRow, b.absCol)}',
        );
      }
      pos = end.end;
      k = toks.indexOf(end);
    }
    out.write(formula.substring(pos));
    return out.toString();
  }

  /// Moves the relative references of [formula] by [dr] rows and [dc]
  /// columns, as copying or filling a formula does.
  static String shift(String formula, int dr, int dc) {
    if (dr == 0 && dc == 0) return formula;
    return mapRefs(formula, (s, r1, c1, r2, c2, ar1, ac1, ar2, ac2) {
      final nr1 = r1 < 0 || ar1 ? r1 : r1 + dr, nr2 = r2 < 0 || ar2 ? r2 : r2 + dr;
      final nc1 = ac1 ? c1 : c1 + dc, nc2 = ac2 ? c2 : c2 + dc;
      if ((r1 >= 0 && (nr1 < 0 || nr2 < 0)) || nc1 < 0 || nc2 < 0) return null;
      return (nr1, nc1, nr2, nc2);
    });
  }

  /// Adjusts references after inserting (count > 0) or deleting
  /// (count < 0) rows or columns at [at]. [affects] tells whether a sheet
  /// prefix (null = the formula's own sheet) names the edited sheet.
  static String insertOrDelete(
    String formula, {
    required bool rows,
    required int at,
    required int count,
    required bool Function(String? sheet) affects,
  }) {
    if (count == 0) return formula;
    (int, int)? span(int a, int b) {
      if (count > 0) return (a >= at ? a + count : a, b >= at ? b + count : b);
      final n = -count, endDel = at + n;
      if (a >= at && b < endDel) return null;
      final na = a >= endDel ? a - n : (a >= at ? at : a);
      final nb = b >= endDel ? b - n : (b >= at ? at - 1 : b);
      if (nb < na) return null;
      return (na, nb);
    }

    return mapRefs(formula, (s, r1, c1, r2, c2, ar1, ac1, ar2, ac2) {
      if (!affects(s)) return (r1, c1, r2, c2);
      if (rows) {
        if (r1 < 0) return (r1, c1, r2, c2);
        final single = r1 == r2 && c1 == c2;
        if (single && count < 0 && r1 >= at && r1 < at - count) return null;
        final sp = span(r1, r2);
        return sp == null ? null : (sp.$1, c1, sp.$2, c2);
      }
      final single = r1 == r2 && c1 == c2;
      if (single && count < 0 && c1 >= at && c1 < at - count) return null;
      final sp = span(c1, c2);
      return sp == null ? null : (r1, sp.$1, r2, sp.$2);
    });
  }

  /// Renames sheet references after a sheet is renamed.
  static String renameSheet(String formula, String from, String to) {
    if (!formula.contains('!')) return formula;
    List<_Tok> toks;
    try {
      toks = _tokenize(formula);
    } on FormatException {
      return formula;
    }
    final out = StringBuffer();
    var pos = 0;
    for (final t in toks) {
      if ((t.kind == _T.ref || t.kind == _T.col) && t.sheet != null && t.sheet!.toLowerCase() == from.toLowerCase()) {
        out
          ..write(formula.substring(pos, t.start))
          ..write('${quoteSheet(to)}!');
        pos = t.start + t.sheetText.length;
      }
    }
    out.write(formula.substring(pos));
    return out.toString();
  }

  /// The formula as Excel stores it: commas between arguments and Western
  /// digits (text in quotes and sheet names are kept).
  static String toExcel(String formula) {
    final b = StringBuffer();
    String? quote;
    for (var i = 0; i < formula.length; i++) {
      final ch = formula[i];
      if (quote != null) {
        b.write(ch);
        if (ch == quote) quote = null;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        b.write(ch);
        continue;
      }
      if (ch == ';' || ch == '،' || ch == '؛') {
        b.write(',');
      } else {
        b.write(_westernDigits(ch));
      }
    }
    return b.toString();
  }

  /// A sheet name as written before "!" in a formula.
  static String quoteSheet(String name) =>
      RegExp(r'^[A-Za-z_\u0621-\u064A\u066E-\u06D3][A-Za-z0-9_.\u0621-\u0669\u066E-\u06D3]*$').hasMatch(name) &&
          CellRef.parse(name) == null
      ? name
      : "'${name.replaceAll("'", "''")}'";
}

class _Eval {
  _Eval(this.src, this.sheet);
  final CellSource src;
  final int sheet;

  int _sheetOf(String? name) => name == null ? sheet : src.sheetIndex(name);

  Object? eval(FNode n) {
    switch (n) {
      case _Num(:final v):
        return v;
      case _Str(:final v):
        return v;
      case _Bool(:final v):
        return v;
      case _Err(:final e):
        return e;
      case _Empty():
        return null;
      case _Ref(sheet: final s, :final row, :final col):
        final si = _sheetOf(s);
        if (si < 0) return FormulaError.ref;
        return src.valueAt(si, row, col);
      case _Range():
        return _range(n);
      case _Unary(:final e):
        final v = _num(_scalar(eval(e)));
        return v is double ? -v : v;
      case _Bin(:final op, :final a, :final b):
        return _bin(op, _scalar(eval(a)), _scalar(eval(b)));
      case _Call():
        return _call(n);
    }
  }

  Object _range(_Range n) {
    final si = _sheetOf(n.sheet);
    if (si < 0) return FormulaError.ref;
    var r1 = n.r1, r2 = n.r2;
    if (r1 < 0) {
      r1 = 0;
      r2 = src.lastRow(si);
    }
    final c1 = math.min(n.c1, n.c2), c2 = math.max(n.c1, n.c2);
    final top = math.min(r1, r2), bottom = math.max(r1, r2);
    if (bottom - top > 100000) return FormulaError.ref;
    return RangeValue([
      for (var r = top; r <= bottom; r++) [for (var c = c1; c <= c2; c++) src.valueAt(si, r, c)],
    ]);
  }

  /// Arguments of functions: single references behave like 1×1 ranges, so
  /// text in a referenced cell is skipped as Excel does.
  Object? _arg(FNode n) => n is _Ref ? _range(_Range(n.sheet, n.row, n.col, n.row, n.col)) : eval(n);

  Object? _scalar(Object? v) {
    if (v is RangeValue) return v.height == 1 && v.width == 1 ? v.rows[0][0] : FormulaError.value;
    return v;
  }

  static Object _num(Object? v) {
    if (v == null) return 0.0;
    if (v is double) return v;
    if (v is bool) return v ? 1.0 : 0.0;
    if (v is FormulaError) return v;
    if (v is String) {
      final n = SheetValues.parseNumber(v);
      return n ?? FormulaError.value;
    }
    return FormulaError.value;
  }

  static Object _bool(Object? v) {
    if (v == null) return false;
    if (v is bool) return v;
    if (v is double) return v != 0;
    if (v is FormulaError) return v;
    final s = (v as String).trim().toUpperCase();
    if (s == 'TRUE') return true;
    if (s == 'FALSE') return false;
    return FormulaError.value;
  }

  static String text(Object? v) {
    if (v == null) return '';
    if (v is double) return SheetValues.generalNumber(v);
    if (v is bool) return v ? 'TRUE' : 'FALSE';
    return '$v';
  }

  static int _rank(Object? v) => v is double ? 0 : (v is String ? 1 : 2);

  /// Excel ordering: numbers < text < booleans; text ignores case.
  static int compare(Object? a, Object? b) {
    a ??= b is String ? '' : (b is bool ? false : 0.0);
    b ??= a is String ? '' : (a is bool ? false : 0.0);
    final ra = _rank(a), rb = _rank(b);
    if (ra != rb) return ra.compareTo(rb);
    if (a is double) return a.compareTo(b as double);
    if (a is String) return a.toLowerCase().compareTo((b as String).toLowerCase());
    return (a == true ? 1 : 0).compareTo(b == true ? 1 : 0);
  }

  Object? _bin(String op, Object? a, Object? b) {
    if (a is FormulaError) return a;
    if (b is FormulaError) return b;
    switch (op) {
      case '&':
        return text(a) + text(b);
      case '=' || '<>' || '<' || '>' || '<=' || '>=':
        final c = compare(a, b);
        return switch (op) {
          '=' => c == 0,
          '<>' => c != 0,
          '<' => c < 0,
          '>' => c > 0,
          '<=' => c <= 0,
          _ => c >= 0,
        };
    }
    final x = _num(a), y = _num(b);
    if (x is FormulaError) return x;
    if (y is FormulaError) return y;
    final p = x as double, q = y as double;
    final r = switch (op) {
      '+' => p + q,
      '-' => p - q,
      '*' => p * q,
      '/' => q == 0 ? double.infinity : p / q,
      _ => p == 0 && q < 0 ? double.infinity : math.pow(p, q).toDouble(),
    };
    if (r.isInfinite) return op == '/' || op == '^' ? FormulaError.div0 : FormulaError.num;
    if (r.isNaN) return FormulaError.num;
    return r;
  }

  /// Numbers of the arguments as SUM sees them.
  Object _numbers(List<FNode> args, {bool all = false}) {
    final out = <double>[];
    for (final a in args) {
      final v = _arg(a);
      if (v is RangeValue) {
        for (final x in v.values) {
          if (x is FormulaError) return x;
          if (x is double) out.add(x);
        }
      } else {
        if (v is FormulaError) return v;
        if (v == null && !all) continue;
        final n = _num(v);
        if (n is FormulaError) return n;
        out.add(n as double);
      }
    }
    return out;
  }

  Object? _call(_Call n) {
    final a = n.args;
    Object? need(int min, [int? max]) => a.length < min || (max != null && a.length > max) ? FormulaError.value : null;
    switch (n.name) {
      case 'SUM':
        final xs = _numbers(a);
        return xs is FormulaError ? xs : (xs as List<double>).fold<double>(0, (s, x) => s + x);
      case 'AVERAGE':
        final xs = _numbers(a);
        if (xs is FormulaError) return xs;
        final l = xs as List<double>;
        return l.isEmpty ? FormulaError.div0 : l.fold<double>(0, (s, x) => s + x) / l.length;
      case 'MIN' || 'MAX':
        final xs = _numbers(a);
        if (xs is FormulaError) return xs;
        final l = xs as List<double>;
        if (l.isEmpty) return 0.0;
        return n.name == 'MIN' ? l.reduce(math.min) : l.reduce(math.max);
      case 'COUNT':
        var count = 0;
        for (final x in a) {
          final v = _arg(x);
          if (v is RangeValue) {
            count += v.values.whereType<double>().length;
          } else if (v is double || (v is String && SheetValues.parseNumber(v) != null) || v is bool) {
            count++;
          }
        }
        return count.toDouble();
      case 'COUNTA':
        var count = 0;
        for (final x in a) {
          final v = _arg(x);
          if (v is RangeValue) {
            count += v.values.where((e) => e != null && e != '').length;
          } else if (x is! _Empty) {
            count++;
          }
        }
        return count.toDouble();
      case 'IF':
        if (need(1, 3) != null) return FormulaError.value;
        final c = _bool(_scalar(eval(a[0])));
        if (c is FormulaError) return c;
        if (c == true) return a.length > 1 ? _scalar(eval(a[1])) ?? 0.0 : true;
        return a.length > 2 ? _scalar(eval(a[2])) ?? 0.0 : false;
      case 'IFERROR':
        if (need(2, 2) != null) return FormulaError.value;
        final v = _scalar(eval(a[0]));
        return v is FormulaError ? _scalar(eval(a[1])) ?? 0.0 : v;
      case 'ROUND':
        if (need(1, 2) != null) return FormulaError.value;
        final x = _num(_scalar(eval(a[0])));
        final d = a.length > 1 ? _num(_scalar(eval(a[1]))) : 0.0;
        if (x is FormulaError) return x;
        if (d is FormulaError) return d;
        return SheetValues.round(x as double, (d as double).truncate());
      case 'ABS':
        if (need(1, 1) != null) return FormulaError.value;
        final x = _num(_scalar(eval(a[0])));
        return x is double ? x.abs() : x;
      case 'AND' || 'OR':
        if (a.isEmpty) return FormulaError.value;
        final bools = <bool>[];
        for (final x in a) {
          final v = _arg(x);
          if (v is RangeValue) {
            for (final e in v.values) {
              if (e is FormulaError) return e;
              if (e is bool) bools.add(e);
              if (e is double) bools.add(e != 0);
            }
          } else {
            final b = _bool(v);
            if (b is FormulaError) return b;
            bools.add(b as bool);
          }
        }
        if (bools.isEmpty) return FormulaError.value;
        return n.name == 'AND' ? bools.every((e) => e) : bools.any((e) => e);
      case 'NOT':
        if (need(1, 1) != null) return FormulaError.value;
        final b = _bool(_scalar(eval(a[0])));
        return b is bool ? !b : b;
      case 'CONCATENATE' || 'CONCAT':
        final b = StringBuffer();
        for (final x in a) {
          final v = _arg(x);
          if (v is RangeValue) {
            for (final e in v.values) {
              if (e is FormulaError) return e;
              b.write(text(e));
            }
          } else {
            if (v is FormulaError) return v;
            b.write(text(v));
          }
        }
        return b.toString();
      case 'TODAY':
        final now = DateTime.now();
        return SheetValues.dateToSerial(DateTime.utc(now.year, now.month, now.day));
      case 'SUMIF' || 'COUNTIF' || 'AVERAGEIF':
        final count = n.name == 'COUNTIF';
        if (count ? need(2, 2) != null : need(2, 3) != null) return FormulaError.value;
        final range = _arg(a[0]);
        if (range is FormulaError) return range;
        if (range is! RangeValue) return FormulaError.value;
        final crit = _scalar(eval(a[1]));
        if (crit is FormulaError) return crit;
        final match = Criteria(crit);
        RangeValue? sums;
        if (a.length > 2 && a[2] is! _Empty) {
          final s = a[2];
          // The sum range takes the criteria range's size from its corner.
          final (sheetName, r0, c0) = switch (s) {
            _Ref(:final sheet, :final row, :final col) => (sheet, row, col),
            _Range(:final sheet, :final r1, :final c1, :final r2) => (sheet, r1 < 0 ? 0 : math.min(r1, r2), c1),
            _ => (null, -1, -1),
          };
          if (r0 < 0) return FormulaError.value;
          final v = _range(_Range(sheetName, r0, c0, r0 + range.height - 1, c0 + range.width - 1));
          if (v is FormulaError) return v;
          sums = v as RangeValue;
        }
        var total = 0.0, hits = 0, numeric = 0;
        for (var r = 0; r < range.height; r++) {
          for (var c = 0; c < range.width; c++) {
            if (!match.test(range.rows[r][c])) continue;
            hits++;
            if (count) continue;
            final v = (sums ?? range).rows[r][c];
            if (v is FormulaError) return v;
            if (v is double) {
              total += v;
              numeric++;
            }
          }
        }
        if (count) return hits.toDouble();
        if (n.name == 'AVERAGEIF') return numeric == 0 ? FormulaError.div0 : total / numeric;
        return total;
    }
    return FormulaError.name;
  }
}

/// A SUMIF / COUNTIF condition such as 5, ">10", "<>done" or "ab*".
class Criteria {
  Criteria(Object? crit) {
    if (crit is double || crit is bool) {
      _op = '=';
      _value = crit;
      return;
    }
    var s = crit == null ? '' : _Eval.text(crit);
    for (final op in ['>=', '<=', '<>', '>', '<', '=']) {
      if (s.startsWith(op)) {
        _op = op;
        s = s.substring(op.length);
        break;
      }
    }
    final n = SheetValues.parseNumber(s);
    final up = s.toUpperCase();
    _value = n ?? (up == 'TRUE' ? true : (up == 'FALSE' ? false : s));
    if (_value is String && (_op == '=' || _op == '<>') && (s.contains('*') || s.contains('?'))) {
      final pattern = StringBuffer('^');
      for (var i = 0; i < s.length; i++) {
        final ch = s[i];
        if (ch == '~' && i + 1 < s.length) {
          pattern.write(RegExp.escape(s[++i]));
        } else if (ch == '*') {
          pattern.write('.*');
        } else if (ch == '?') {
          pattern.write('.');
        } else {
          pattern.write(RegExp.escape(ch));
        }
      }
      pattern.write(r'$');
      _wild = RegExp(pattern.toString(), caseSensitive: false, dotAll: true);
    }
  }

  var _op = '=';
  Object? _value;
  RegExp? _wild;

  bool test(Object? v) {
    final want = _value;
    if (_wild != null) {
      final hit = v is String && _wild!.hasMatch(v);
      return _op == '=' ? hit : !hit;
    }
    if (want is String && want.isEmpty) {
      final empty = v == null || v == '';
      return _op == '<>' ? !empty : (_op == '=' ? empty : false);
    }
    if (v == null) return _op == '<>';
    if (v is FormulaError) return false;
    // A number criterion matches numbers (and numeric text in Excel 2007+ only
    // when typed as text; numbers here).
    if (want is double && v is! double) return _op == '<>';
    if (want is String && v is! String) return _op == '<>';
    if (want is bool && v is! bool) return _op == '<>';
    final c = _Eval.compare(v, want);
    return switch (_op) {
      '=' => c == 0,
      '<>' => c != 0,
      '>' => c > 0,
      '<' => c < 0,
      '>=' => c >= 0,
      _ => c <= 0,
    };
  }
}

/// Parsing and formatting of cell values.
class SheetValues {
  SheetValues._();

  static final _epoch = DateTime.utc(1899, 12, 30);

  static double dateToSerial(DateTime d) {
    final u = DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second, d.millisecond);
    return u.difference(_epoch).inMilliseconds / 86400000;
  }

  static DateTime serialToDate(double v) => _epoch.add(Duration(milliseconds: (v * 86400000).round()));

  /// Rounds half away from zero, avoiding binary artefacts (2.675 → 2.68).
  static double round(double x, int digits) {
    final f = math.pow(10, digits).toDouble();
    final y = double.parse((x * f).toStringAsPrecision(15));
    return y.roundToDouble() / f;
  }

  /// Number text as Excel's General format shows it.
  static String generalNumber(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e15) return v.toInt().toString();
    final a = v.abs();
    if (a >= 1e15 || a < 1e-9) return v.toStringAsExponential(5).replaceFirst(RegExp(r'\.?0+e'), 'e');
    var s = v.toStringAsPrecision(11);
    if (s.contains('e')) return s;
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return s;
  }

  /// "1,234.5", "-3", "٤٥٫٥", "(12)", "1e3" → numbers; null otherwise.
  static double? parseNumber(String s) {
    var t = _westernDigits(s.trim()).replaceAll('٫', '.').replaceAll('٬', ',');
    if (t.isEmpty) return null;
    var neg = false;
    if (t.startsWith('(') && t.endsWith(')')) {
      neg = true;
      t = t.substring(1, t.length - 1);
    }
    if (RegExp(r'^[+-]?(\d{1,3}(,\d{3})+)(\.\d*)?$').hasMatch(t)) t = t.replaceAll(',', '');
    if (!RegExp(r'^[+-]?(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?$').hasMatch(t)) return null;
    final v = double.tryParse(t);
    if (v == null) return null;
    return neg ? -v : v;
  }

  static final _dateRe = [
    (
      RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})$'),
      (Match m) => (int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)),
    ),
    (
      RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$'),
      (Match m) => (int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!)),
    ),
  ];
  static final _timeRe = RegExp(r'^(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp][Mm]|ص|م)?$');

  /// Typed input → (value, suggested format). Dates use day/month/year
  /// unless the year comes first. Returns null for plain text.
  static (double, NumFormat)? parseInput(String input) {
    final s = _westernDigits(input.trim()).replaceAll('٪', '%');
    if (s.isEmpty) return null;
    final n = parseNumber(s);
    if (n != null) return (n, NumFormat.general);
    // Percent.
    if (s.endsWith('%')) {
      final p = parseNumber(s.substring(0, s.length - 1));
      if (p != null) {
        final dot = s.indexOf('.');
        final decimals = dot < 0 ? 0 : s.length - 1 - dot - 1;
        return (p / 100, NumFormat(kind: NumKind.percent, decimals: decimals.clamp(0, 10)));
      }
    }
    // Currency symbols before or after.
    for (final sym in NumFormat.currencies) {
      if (s.startsWith(sym) || s.endsWith(sym)) {
        final body = s.startsWith(sym) ? s.substring(sym.length) : s.substring(0, s.length - sym.length);
        final v = parseNumber(body);
        if (v != null) return (v, NumFormat(kind: NumKind.currency, symbol: sym));
      }
    }
    final parts = s.split(RegExp(r'\s+'));
    if (parts.length <= 3) {
      final d = _date(parts.first);
      if (d != null) {
        if (parts.length == 1) return (dateToSerial(d), const NumFormat(kind: NumKind.date));
        final t = _time(parts.sublist(1).join(' '));
        if (t != null) return (dateToSerial(d) + t, const NumFormat(kind: NumKind.dateTime));
      }
    }
    final t = _time(s);
    if (t != null) {
      final secs = RegExp(r':\d{2}:\d{2}').hasMatch(s);
      final ampm = RegExp(r'[AaPp][Mm]|ص|م').hasMatch(s);
      return (t, NumFormat(kind: NumKind.time, pattern: ampm ? 'h:mm AM/PM' : (secs ? 'hh:mm:ss' : 'hh:mm')));
    }
    return null;
  }

  static DateTime? _date(String s) {
    for (final (re, get) in _dateRe) {
      final m = re.firstMatch(s);
      if (m == null) continue;
      final (y, mo, d) = get(m);
      if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
      final dt = DateTime.utc(y, mo, d);
      if (dt.month != mo) return null;
      return dt;
    }
    return null;
  }

  static double? _time(String s) {
    final m = _timeRe.firstMatch(s);
    if (m == null) return null;
    var h = int.parse(m[1]!);
    final mi = int.parse(m[2]!), sec = int.parse(m[3] ?? '0');
    final ap = m[4]?.toLowerCase();
    if (ap != null) {
      if (h < 1 || h > 12) return null;
      final pm = ap == 'pm' || ap == 'م';
      h = h % 12 + (pm ? 12 : 0);
    }
    if (h > 23 || mi > 59 || sec > 59) return null;
    return (h * 3600 + mi * 60 + sec) / 86400;
  }

  static const _monthsAr = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  static const _monthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static String _group(String digits) => digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  static String fixed(double v, int decimals, {bool grouping = false}) {
    final s = round(v, decimals).abs().toStringAsFixed(decimals);
    final parts = s.split('.');
    final int = grouping ? _group(parts[0]) : parts[0];
    final neg = v < 0 && round(v, decimals) != 0;
    return '${neg ? '-' : ''}$int${parts.length > 1 ? '.${parts[1]}' : ''}';
  }

  static String date(double v, String pattern, {bool arabic = false}) {
    final d = serialToDate(v);
    String two(int x) => x.toString().padLeft(2, '0');
    final names = arabic ? _monthsAr : _monthsEn;
    final ampm = pattern.contains('AM/PM');
    final h12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final toks = RegExp(
      r'yyyy|yy|mmmm|mm|m|dd|d|hh|h|ss|s|AM/PM|.',
      dotAll: true,
    ).allMatches(pattern).map((m) => m[0]!).toList();
    final out = StringBuffer();
    for (var i = 0; i < toks.length; i++) {
      final t = toks[i];
      // "m"/"mm" are minutes right after hours or before seconds.
      bool minutes() {
        for (var j = i - 1; j >= 0; j--) {
          if (toks[j].length > 1 || RegExp('[ydhms]').hasMatch(toks[j])) return toks[j].startsWith('h');
        }
        for (var j = i + 1; j < toks.length; j++) {
          if (toks[j].length > 1 || RegExp('[ydhms]').hasMatch(toks[j])) return toks[j].startsWith('s');
        }
        return false;
      }

      out.write(switch (t) {
        'yyyy' => '${d.year}',
        'yy' => two(d.year % 100),
        'mmmm' => names[d.month - 1],
        'mm' => minutes() ? two(d.minute) : two(d.month),
        'm' => minutes() ? '${d.minute}' : '${d.month}',
        'dd' => two(d.day),
        'd' => '${d.day}',
        'hh' => two(ampm ? h12 : d.hour),
        'h' => '${ampm ? h12 : d.hour}',
        'ss' => two(d.second),
        's' => '${d.second}',
        'AM/PM' => d.hour < 12 ? (arabic ? 'ص' : 'AM') : (arabic ? 'م' : 'PM'),
        _ => t,
      });
    }
    return out.toString();
  }

  /// Display text of [value] with [f].
  static String format(Object? value, NumFormat f, {bool arabicNames = false}) {
    if (value == null) return '';
    if (value is FormulaError) return value.code;
    if (value is bool) return value ? 'TRUE' : 'FALSE';
    if (value is String) return value;
    final v = value as double;
    switch (f.kind) {
      case NumKind.general || NumKind.text:
        return generalNumber(v);
      case NumKind.number:
        return fixed(v, f.decimals, grouping: f.grouping);
      case NumKind.currency:
        final n = fixed(v.abs(), f.decimals, grouping: f.grouping);
        final neg = v < 0 && round(v, f.decimals) != 0 ? '-' : '';
        if (f.symbol.isEmpty) return '$neg$n';
        return f.symbolAfter ? '$neg$n ${f.symbol}' : '$neg${f.symbol}$n';
      case NumKind.percent:
        return '${fixed(v * 100, f.decimals)}%';
      case NumKind.date || NumKind.time || NumKind.dateTime:
        if (v < 0 || v > 2958465) return '#####';
        return date(v, f.effectivePattern, arabic: arabicNames);
    }
  }
}
