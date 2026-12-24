import 'dart:math' as math;
import 'dart:ui';

/// A cell address (zero-based row / column).
class CellRef {
  const CellRef(this.row, this.col);
  final int row;
  final int col;

  /// Column letters: 0 → A, 25 → Z, 26 → AA.
  static String colName(int col) {
    var n = col + 1;
    final b = StringBuffer();
    while (n > 0) {
      final m = (n - 1) % 26;
      b.write(String.fromCharCode(0x41 + m));
      n = (n - 1) ~/ 26;
    }
    return b.toString().split('').reversed.join();
  }

  /// Column index of letters ("A" → 0); null when not letters.
  static int? colIndex(String letters) {
    if (letters.isEmpty || letters.length > 3) return null;
    var n = 0;
    for (final ch in letters.toUpperCase().codeUnits) {
      if (ch < 0x41 || ch > 0x5A) return null;
      n = n * 26 + (ch - 0x40);
    }
    return n - 1;
  }

  static final _a1 = RegExp(r'^\$?([A-Za-z]{1,3})\$?(\d{1,7})$');

  /// Parses "B3" (also "$B$3"); null when invalid.
  static CellRef? parse(String s) {
    final m = _a1.firstMatch(s.trim());
    if (m == null) return null;
    final c = colIndex(m[1]!);
    final r = int.parse(m[2]!) - 1;
    if (c == null || r < 0) return null;
    return CellRef(r, c);
  }

  String get a1 => '${colName(col)}${row + 1}';

  @override
  bool operator ==(Object other) => other is CellRef && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => a1;
}

/// A rectangular block of cells (inclusive).
class CellRange {
  CellRange(int r1, int c1, int r2, int c2)
    : top = math.min(r1, r2),
      left = math.min(c1, c2),
      bottom = math.max(r1, r2),
      right = math.max(c1, c2);

  CellRange.cell(CellRef r) : this(r.row, r.col, r.row, r.col);

  final int top;
  final int left;
  final int bottom;
  final int right;

  int get rows => bottom - top + 1;
  int get cols => right - left + 1;
  bool get isSingle => rows == 1 && cols == 1;
  CellRef get start => CellRef(top, left);

  bool contains(int r, int c) => r >= top && r <= bottom && c >= left && c <= right;
  bool intersects(CellRange o) => !(o.left > right || o.right < left || o.top > bottom || o.bottom < top);

  Iterable<CellRef> get cells sync* {
    for (var r = top; r <= bottom; r++) {
      for (var c = left; c <= right; c++) {
        yield CellRef(r, c);
      }
    }
  }

  /// "A1" or "A1:C4".
  String get a1 => isSingle ? start.a1 : '${start.a1}:${CellRef(bottom, right).a1}';

  static CellRange? parse(String s) {
    final parts = s.trim().split(':');
    if (parts.length > 2) return null;
    final a = CellRef.parse(parts.first);
    final b = parts.length == 2 ? CellRef.parse(parts[1]) : a;
    if (a == null || b == null) return null;
    return CellRange(a.row, a.col, b.row, b.col);
  }

  @override
  bool operator ==(Object other) =>
      other is CellRange && other.top == top && other.left == left && other.bottom == bottom && other.right == right;

  @override
  int get hashCode => Object.hash(top, left, bottom, right);

  @override
  String toString() => a1;
}

enum HAlign { general, left, center, right }

enum VAlign { top, middle, bottom }

enum NumKind { general, number, currency, percent, date, time, dateTime, text }

/// How a cell's value is displayed.
class NumFormat {
  const NumFormat({
    this.kind = NumKind.general,
    this.decimals = 2,
    this.grouping = true,
    this.symbol = '',
    this.pattern = '',
  });

  static const general = NumFormat();

  final NumKind kind;

  /// Decimal places for number / currency / percent.
  final int decimals;

  /// Thousands separator for number / currency.
  final bool grouping;

  /// Currency symbol.
  final String symbol;

  /// Date / time pattern: dates use yyyy, mm, dd; times hh, mm, ss and an
  /// optional "AM/PM".
  final String pattern;

  static const datePatterns = ['yyyy-mm-dd', 'dd/mm/yyyy', 'mm/dd/yyyy', 'd mmmm yyyy'];
  static const timePatterns = ['hh:mm', 'hh:mm:ss', 'h:mm AM/PM'];
  static const currencies = ['ر.س', 'د.إ', 'د.ك', 'ر.ق', 'د.ب', 'ر.ع', 'ج.م', 'د.أ', 'ر.ي', 'د.م', r'$', '€', '£'];

  /// Arabic symbols follow the number; Latin ones lead.
  bool get symbolAfter => symbol.isNotEmpty && RegExp(r'[\u0600-\u06FF]').hasMatch(symbol);

  bool get isDateLike => kind == NumKind.date || kind == NumKind.time || kind == NumKind.dateTime;

  String get effectivePattern => pattern.isNotEmpty
      ? pattern
      : switch (kind) {
          NumKind.date => datePatterns.first,
          NumKind.time => timePatterns.first,
          NumKind.dateTime => '${datePatterns.first} ${timePatterns.first}',
          _ => '',
        };

  NumFormat copyWith({NumKind? kind, int? decimals, bool? grouping, String? symbol, String? pattern}) => NumFormat(
    kind: kind ?? this.kind,
    decimals: decimals ?? this.decimals,
    grouping: grouping ?? this.grouping,
    symbol: symbol ?? this.symbol,
    pattern: pattern ?? this.pattern,
  );

  Map<String, Object?> toMap() => {
    'k': kind.name,
    if (decimals != 2) 'd': decimals,
    if (!grouping) 'g': false,
    if (symbol.isNotEmpty) 's': symbol,
    if (pattern.isNotEmpty) 'p': pattern,
  };

  static NumFormat fromMap(Map? m) => m == null
      ? general
      : NumFormat(
          kind: NumKind.values.asNameMap()[m['k']] ?? NumKind.general,
          decimals: (m['d'] as num?)?.toInt() ?? 2,
          grouping: m['g'] as bool? ?? true,
          symbol: m['s'] as String? ?? '',
          pattern: m['p'] as String? ?? '',
        );

  @override
  bool operator ==(Object other) =>
      other is NumFormat &&
      other.kind == kind &&
      other.decimals == decimals &&
      other.grouping == grouping &&
      other.symbol == symbol &&
      other.pattern == pattern;

  @override
  int get hashCode => Object.hash(kind, decimals, grouping, symbol, pattern);
}

/// Look of one cell. Immutable; shared between cells.
class CellStyle {
  const CellStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strike = false,
    this.color,
    this.fill,
    this.fontSize,
    this.hAlign = HAlign.general,
    this.vAlign = VAlign.bottom,
    this.wrap = false,
    this.border = false,
    this.format = NumFormat.general,
  });

  static const plain = CellStyle();
  static const defaultFontSize = 11.0;

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strike;
  final Color? color;
  final Color? fill;
  final double? fontSize;
  final HAlign hAlign;
  final VAlign vAlign;
  final bool wrap;

  /// Thin border on all four sides.
  final bool border;
  final NumFormat format;

  double get size => fontSize ?? defaultFontSize;

  CellStyle copyWith({
    bool? bold,
    bool? italic,
    bool? underline,
    bool? strike,
    Color? color,
    bool clearColor = false,
    Color? fill,
    bool clearFill = false,
    double? fontSize,
    HAlign? hAlign,
    VAlign? vAlign,
    bool? wrap,
    bool? border,
    NumFormat? format,
  }) => CellStyle(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    underline: underline ?? this.underline,
    strike: strike ?? this.strike,
    color: clearColor ? null : (color ?? this.color),
    fill: clearFill ? null : (fill ?? this.fill),
    fontSize: fontSize ?? this.fontSize,
    hAlign: hAlign ?? this.hAlign,
    vAlign: vAlign ?? this.vAlign,
    wrap: wrap ?? this.wrap,
    border: border ?? this.border,
    format: format ?? this.format,
  );

  Map<String, Object?> toMap() => {
    if (bold) 'b': true,
    if (italic) 'i': true,
    if (underline) 'u': true,
    if (strike) 's': true,
    if (color != null) 'c': color!.toARGB32(),
    if (fill != null) 'f': fill!.toARGB32(),
    if (fontSize != null) 'z': fontSize,
    if (hAlign != HAlign.general) 'h': hAlign.name,
    if (vAlign != VAlign.bottom) 'v': vAlign.name,
    if (wrap) 'w': true,
    if (border) 'bd': true,
    if (format != NumFormat.general) 'n': format.toMap(),
  };

  static CellStyle fromMap(Map? m) => m == null || m.isEmpty
      ? plain
      : CellStyle(
          bold: m['b'] == true,
          italic: m['i'] == true,
          underline: m['u'] == true,
          strike: m['s'] == true,
          color: m['c'] == null ? null : Color((m['c'] as num).toInt()),
          fill: m['f'] == null ? null : Color((m['f'] as num).toInt()),
          fontSize: (m['z'] as num?)?.toDouble(),
          hAlign: HAlign.values.asNameMap()[m['h']] ?? HAlign.general,
          vAlign: VAlign.values.asNameMap()[m['v']] ?? VAlign.bottom,
          wrap: m['w'] == true,
          border: m['bd'] == true,
          format: m['n'] == null ? NumFormat.general : NumFormat.fromMap(m['n'] as Map),
        );

  @override
  bool operator ==(Object other) =>
      other is CellStyle &&
      other.bold == bold &&
      other.italic == italic &&
      other.underline == underline &&
      other.strike == strike &&
      other.color == color &&
      other.fill == fill &&
      other.fontSize == fontSize &&
      other.hAlign == hAlign &&
      other.vAlign == vAlign &&
      other.wrap == wrap &&
      other.border == border &&
      other.format == format;

  @override
  int get hashCode =>
      Object.hash(bold, italic, underline, strike, color, fill, fontSize, hAlign, vAlign, wrap, border, format);
}

/// One cell: what the user typed (a formula starts with "=") and its look.
class Cell {
  Cell({this.raw = '', this.style = CellStyle.plain});
  String raw;
  CellStyle style;

  bool get isFormula => raw.startsWith('=') && raw.length > 1;
  bool get isEmpty => raw.isEmpty && style == CellStyle.plain;
  Cell copy() => Cell(raw: raw, style: style);
}

/// A drop-down list allowed in [range].
class DataValidation {
  DataValidation(this.range, this.options);
  CellRange range;
  List<String> options;

  Map<String, Object?> toMap() => {'r': range.a1, 'o': options};

  static DataValidation? fromMap(Map m) {
    final r = CellRange.parse(m['r'] as String? ?? '');
    if (r == null) return null;
    return DataValidation(r, [for (final o in (m['o'] as List? ?? const [])) '$o']);
  }
}

/// Printing / PDF options of one sheet.
class PrintSetup {
  PrintSetup({
    this.paper = 'a4',
    this.landscape = false,
    this.fitWidth = true,
    this.repeatHeader = true,
    this.gridlines = true,
    this.margin = 28,
    this.pageNumbers = true,
  });

  String paper;
  bool landscape;

  /// Scale columns down so they fit the page width.
  bool fitWidth;

  /// Repeat the first row at the top of every page.
  bool repeatHeader;
  bool gridlines;

  /// Page margin in points.
  double margin;
  bool pageNumbers;

  Map<String, Object?> toMap() => {
    'p': paper,
    'l': landscape,
    'f': fitWidth,
    'h': repeatHeader,
    'g': gridlines,
    'm': margin,
    'n': pageNumbers,
  };

  static PrintSetup fromMap(Map? m) => m == null
      ? PrintSetup()
      : PrintSetup(
          paper: m['p'] as String? ?? 'a4',
          landscape: m['l'] as bool? ?? false,
          fitWidth: m['f'] as bool? ?? true,
          repeatHeader: m['h'] as bool? ?? true,
          gridlines: m['g'] as bool? ?? true,
          margin: (m['m'] as num?)?.toDouble() ?? 28,
          pageNumbers: m['n'] as bool? ?? true,
        );
}

/// One worksheet. Cells are sparse.
class Sheet {
  Sheet({
    required this.name,
    this.rtl = true,
    Map<int, Map<int, Cell>>? cells,
    Map<int, double>? colWidths,
    Map<int, double>? rowHeights,
    List<CellRange>? merges,
    List<DataValidation>? validations,
    Map<int, Set<String>>? filters,
    this.filterOn = false,
    this.freezeRow = false,
    this.freezeCol = false,
    this.gridlines = true,
    PrintSetup? print,
  }) : cells = cells ?? {},
       colWidths = colWidths ?? {},
       rowHeights = rowHeights ?? {},
       merges = merges ?? [],
       validations = validations ?? [],
       filters = filters ?? {},
       print = print ?? PrintSetup();

  /// Column width / row height used when none is set (points).
  static const defaultColWidth = 72.0;
  static const defaultRowHeight = 22.0;
  static const minSize = 8.0;

  String name;
  bool rtl;

  /// row → column → cell.
  final Map<int, Map<int, Cell>> cells;
  final Map<int, double> colWidths;
  final Map<int, double> rowHeights;
  final List<CellRange> merges;
  final List<DataValidation> validations;

  /// Column → values hidden by the filter (display text).
  final Map<int, Set<String>> filters;

  /// The first row shows filter buttons.
  bool filterOn;
  bool freezeRow;
  bool freezeCol;
  bool gridlines;
  PrintSetup print;

  Cell? cell(int r, int c) => cells[r]?[c];
  String raw(int r, int c) => cells[r]?[c]?.raw ?? '';
  CellStyle style(int r, int c) => cells[r]?[c]?.style ?? CellStyle.plain;

  /// The cell at [r], [c], created when missing.
  Cell at(int r, int c) => (cells[r] ??= {})[c] ??= Cell();

  void setRaw(int r, int c, String raw) {
    if (raw.isEmpty && cell(r, c) == null) return;
    at(r, c).raw = raw;
    _tidy(r, c);
  }

  void setStyle(int r, int c, CellStyle s) {
    if (s == CellStyle.plain && cell(r, c) == null) return;
    at(r, c).style = s;
    _tidy(r, c);
  }

  void put(int r, int c, Cell? cell) {
    if (cell == null || cell.isEmpty) {
      cells[r]?.remove(c);
      if (cells[r]?.isEmpty ?? false) cells.remove(r);
    } else {
      (cells[r] ??= {})[c] = cell;
    }
  }

  void _tidy(int r, int c) {
    final x = cell(r, c);
    if (x != null && x.isEmpty) put(r, c, null);
  }

  double colWidth(int c) => colWidths[c] ?? defaultColWidth;
  double rowHeight(int r) => rowHeights[r] ?? defaultRowHeight;

  /// Last used row / column (-1 when the sheet is empty). Merges and
  /// validations count as used.
  int get lastRow {
    var m = -1;
    for (final e in cells.entries) {
      if (e.value.isNotEmpty) m = math.max(m, e.key);
    }
    for (final g in merges) {
      m = math.max(m, g.bottom);
    }
    return m;
  }

  int get lastCol {
    var m = -1;
    for (final row in cells.values) {
      for (final c in row.keys) {
        m = math.max(m, c);
      }
    }
    for (final g in merges) {
      m = math.max(m, g.right);
    }
    return m;
  }

  /// The merge covering [r], [c], if any.
  CellRange? mergeAt(int r, int c) {
    for (final m in merges) {
      if (m.contains(r, c)) return m;
    }
    return null;
  }

  DataValidation? validationAt(int r, int c) {
    for (final v in validations.reversed) {
      if (v.range.contains(r, c)) return v;
    }
    return null;
  }

  Sheet copy() => Sheet.fromMap(toMap());

  Map<String, Object?> toMap() {
    // Styles are stored once in a table; cells refer to them by index.
    final styles = <CellStyle>[];
    final index = <CellStyle, int>{};
    int styleId(CellStyle s) => index.putIfAbsent(s, () {
      styles.add(s);
      return styles.length - 1;
    });
    final list = <List<Object>>[];
    final rows = cells.keys.toList()..sort();
    for (final r in rows) {
      final row = cells[r]!;
      final cols = row.keys.toList()..sort();
      for (final c in cols) {
        final x = row[c]!;
        if (x.isEmpty) continue;
        list.add([r, c, x.raw, if (x.style != CellStyle.plain) styleId(x.style)]);
      }
    }
    return {
      'name': name,
      'rtl': rtl,
      'cells': list,
      'styles': [for (final s in styles) s.toMap()],
      if (colWidths.isNotEmpty) 'cw': {for (final e in colWidths.entries) '${e.key}': e.value},
      if (rowHeights.isNotEmpty) 'rh': {for (final e in rowHeights.entries) '${e.key}': e.value},
      if (merges.isNotEmpty) 'merges': [for (final m in merges) m.a1],
      if (validations.isNotEmpty) 'dv': [for (final v in validations) v.toMap()],
      if (filters.isNotEmpty) 'flt': {for (final e in filters.entries) '${e.key}': e.value.toList()},
      'fOn': filterOn,
      'fr': freezeRow,
      'fc': freezeCol,
      'grid': gridlines,
      'print': print.toMap(),
    };
  }

  static Sheet fromMap(Map m) {
    final styles = [for (final s in (m['styles'] as List? ?? const [])) CellStyle.fromMap(s as Map)];
    final cells = <int, Map<int, Cell>>{};
    for (final e in (m['cells'] as List? ?? const [])) {
      final l = e as List;
      final r = (l[0] as num).toInt(), c = (l[1] as num).toInt();
      final s = l.length > 3 ? styles.elementAtOrNull((l[3] as num).toInt()) : null;
      (cells[r] ??= {})[c] = Cell(raw: l[2] as String? ?? '', style: s ?? CellStyle.plain);
    }
    Map<int, double> sizes(Object? raw) => {
      for (final e in ((raw as Map?) ?? const {}).entries) int.parse('${e.key}'): (e.value as num).toDouble(),
    };
    return Sheet(
      name: m['name'] as String? ?? 'Sheet1',
      rtl: m['rtl'] as bool? ?? true,
      cells: cells,
      colWidths: sizes(m['cw']),
      rowHeights: sizes(m['rh']),
      merges: [for (final s in (m['merges'] as List? ?? const [])) ?CellRange.parse(s as String)],
      validations: [for (final v in (m['dv'] as List? ?? const [])) ?DataValidation.fromMap(v as Map)],
      filters: {
        for (final e in ((m['flt'] as Map?) ?? const {}).entries)
          int.parse('${e.key}'): {for (final v in e.value as List) '$v'},
      },
      filterOn: m['fOn'] as bool? ?? false,
      freezeRow: m['fr'] as bool? ?? false,
      freezeCol: m['fc'] as bool? ?? false,
      gridlines: m['grid'] as bool? ?? true,
      print: PrintSetup.fromMap(m['print'] as Map?),
    );
  }
}

/// A spreadsheet file.
class Workbook {
  Workbook({
    required this.id,
    required this.title,
    required this.updated,
    required this.sheets,
    this.active = 0,
    this.source,
  });

  final String id;
  String title;
  DateTime updated;
  final List<Sheet> sheets;
  int active;

  /// The library file this workbook was opened from, if any.
  String? source;

  Sheet get sheet => sheets[active.clamp(0, sheets.length - 1)];

  int indexOfSheet(String name) => sheets.indexWhere((s) => s.name.toLowerCase() == name.toLowerCase());

  /// A sheet name not used yet ("ورقة 2" style).
  String freeName(String base) {
    for (var i = sheets.length + 1; ; i++) {
      final n = '$base$i';
      if (indexOfSheet(n) < 0) return n;
    }
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'title': title,
    'updated': updated.toIso8601String(),
    'active': active,
    'sheets': [for (final s in sheets) s.toMap()],
    'source': ?source,
  };

  static Workbook fromMap(Map m) => Workbook(
    id: m['id'] as String,
    title: m['title'] as String? ?? '',
    updated: DateTime.tryParse(m['updated'] as String? ?? '') ?? DateTime.now(),
    active: (m['active'] as num?)?.toInt() ?? 0,
    sheets: [for (final s in (m['sheets'] as List? ?? const [])) Sheet.fromMap(s as Map)],
    source: m['source'] as String?,
  );
}
