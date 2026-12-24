import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:xml/xml.dart';

import '../office/ooxml.dart';
import 'formula.dart';
import 'sheet_engine.dart';
import 'sheet_model.dart';

/// Reads and writes `.xlsx` files with formulas, styles, number formats,
/// merges, frozen panes, filters, drop-down lists and print settings.
class SheetXlsx {
  SheetXlsx._();

  static const maxRows = 20000;
  static const maxCols = 200;

  static const _main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  static const _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

  // ------------------------------------------------------------ units

  /// Excel column width (characters of the default font) ↔ points.
  static double charsToPt(double chars) => (chars * 7 + 5) * 0.75;
  static double ptToChars(double pt) => math.max(0, (pt / 0.75 - 5) / 7);

  static const _paper = {'letter': 1, 'legal': 5, 'a3': 8, 'a4': 9, 'a5': 11, 'b4': 12, 'b5': 13};

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '');

  static String _hex(Color c) => c.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase();

  /// A valid Excel sheet name (31 characters, no []:*?/\).
  static String sheetName(String name) {
    final s = name.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
    final t = s.isEmpty ? 'Sheet' : s;
    return t.length > 31 ? t.substring(0, 31) : t;
  }

  // ----------------------------------------------------------- formats

  /// Excel format code of [f]; null for General.
  static String? formatCode(NumFormat f) {
    String digits(int d, {bool grouping = false}) => '${grouping ? '#,##0' : '0'}${d > 0 ? '.${'0' * d}' : ''}';
    switch (f.kind) {
      case NumKind.general:
        return null;
      case NumKind.text:
        return '@';
      case NumKind.number:
        return digits(f.decimals, grouping: f.grouping);
      case NumKind.currency:
        final n = digits(f.decimals, grouping: f.grouping);
        if (f.symbol.isEmpty) return n;
        final sym = '"${f.symbol.replaceAll('"', '')}"';
        return f.symbolAfter ? '$n $sym' : '$sym$n';
      case NumKind.percent:
        return '${digits(f.decimals)}%';
      case NumKind.date || NumKind.time || NumKind.dateTime:
        return f.effectivePattern;
    }
  }

  static const _builtin = {
    1: '0',
    2: '0.00',
    3: '#,##0',
    4: '#,##0.00',
    9: '0%',
    10: '0.00%',
    14: 'yyyy-mm-dd',
    15: 'd mmmm yyyy',
    16: 'd mmmm yyyy',
    17: 'mmmm yyyy',
    18: 'h:mm AM/PM',
    19: 'h:mm:ss AM/PM',
    20: 'hh:mm',
    21: 'hh:mm:ss',
    22: 'yyyy-mm-dd hh:mm',
    45: 'mm:ss',
    46: 'hh:mm:ss',
    47: 'mm:ss',
    49: '@',
  };

  /// Our format for an Excel format code.
  static NumFormat parseFormat(String code) {
    if (code.isEmpty || code.toLowerCase() == 'general') return NumFormat.general;
    final first = code.split(';').first;
    if (first.trim() == '@') return const NumFormat(kind: NumKind.text);
    // Currency symbol in quotes or [$sym-401].
    var symbol = '';
    final bracket = RegExp(r'\[\$([^\]-]*)(-[^\]]*)?\]').firstMatch(first);
    if (bracket != null) symbol = bracket[1]!.trim();
    final quoted = RegExp(r'"([^"]*)"').allMatches(first).map((m) => m[1]!.trim()).where((t) => t.isNotEmpty);
    if (symbol.isEmpty && quoted.isNotEmpty) symbol = quoted.first;
    final clean = first.replaceAll(RegExp(r'"[^"]*"|\[[^\]]*\]|\\.|_.|\*.'), '').trim();
    final lower = clean.toLowerCase();
    if (RegExp('[dy]').hasMatch(lower) ||
        lower.contains('h') ||
        RegExp(r'(^|[^0#])m').hasMatch(lower) && !lower.contains('0')) {
      final hasDate = RegExp('[dy]').hasMatch(lower) || lower.contains('mmm');
      final hasTime = lower.contains('h') || lower.contains('s');
      final pattern = clean.replaceAll(RegExp(r'\.0+'), '').replaceAll('am/pm', 'AM/PM').replaceAll('A/P', 'AM/PM');
      final kind = hasDate && hasTime ? NumKind.dateTime : (hasDate ? NumKind.date : NumKind.time);
      final p = pattern.replaceAllMapped(RegExp('[YDHS]'), (m) => m[0]!.toLowerCase());
      // The default pattern of a kind is stored as "no pattern".
      return NumFormat(
        kind: kind,
        pattern: p == NumFormat(kind: kind).effectivePattern ? '' : p,
      );
    }
    final dot = lower.indexOf('.');
    final decimals = dot < 0 ? 0 : (RegExp(r'^[0#]+').firstMatch(lower.substring(dot + 1))?.group(0)?.length ?? 0);
    if (lower.contains('%')) return NumFormat(kind: NumKind.percent, decimals: decimals);
    final grouping = lower.contains(',');
    if (symbol.isNotEmpty || lower.contains(r'$') || lower.contains('€') || lower.contains('£')) {
      if (symbol.isEmpty) symbol = RegExp(r'[$€£]').firstMatch(lower)![0]!;
      return NumFormat(kind: NumKind.currency, decimals: decimals, grouping: grouping, symbol: symbol);
    }
    if (lower.contains('0') || lower.contains('#')) {
      return NumFormat(kind: NumKind.number, decimals: decimals, grouping: grouping);
    }
    return NumFormat.general;
  }

  // ------------------------------------------------------------ export

  static Uint8List export(Workbook b, {Calc? calc}) {
    calc ??= Calc(b);
    final styles = _StyleTable();
    final shared = <String>[];
    final sharedIndex = <String, int>{};
    int sst(String s) => sharedIndex.putIfAbsent(s, () {
      shared.add(s);
      return shared.length - 1;
    });

    final names = <String>[];
    for (final s in b.sheets) {
      var n = sheetName(s.name);
      var k = 2;
      while (names.any((x) => x.toLowerCase() == n.toLowerCase())) {
        n = sheetName('${s.name} ${k++}');
      }
      names.add(n);
    }

    final sheetXml = <String>[];
    for (final (si, s) in b.sheets.indexed) {
      sheetXml.add(_sheet(b, si, s, calc, styles, sst));
    }

    final defined = StringBuffer();
    for (final (si, s) in b.sheets.indexed) {
      if (s.print.repeatHeader && s.lastRow > 0) {
        defined.write(
          '<definedName name="_xlnm.Print_Titles" localSheetId="$si">${_esc(Formula.quoteSheet(names[si]))}!\$1:\$1</definedName>',
        );
      }
      if (s.filterOn && s.lastRow >= 0) {
        final ref = CellRange(0, 0, math.max(s.lastRow, 0), math.max(s.lastCol, 0));
        defined.write(
          '<definedName name="_xlnm._FilterDatabase" localSheetId="$si" hidden="1">${_esc(Formula.quoteSheet(names[si]))}!${_abs(ref)}</definedName>',
        );
      }
    }
    final workbook =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<workbook xmlns="$_main" xmlns:r="$_r"><bookViews><workbookView activeTab="${b.active.clamp(0, b.sheets.length - 1)}"/></bookViews><sheets>'
        '${[for (final (i, n) in names.indexed) '<sheet name="${_esc(n)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
        '</sheets>${defined.isEmpty ? '' : '<definedNames>$defined</definedNames>'}<calcPr calcId="191029" fullCalcOnLoad="1"/></workbook>';
    final wbRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 0; i < b.sheets.length; i++) '<Relationship Id="rId${i + 1}" Type="$_r/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
        '<Relationship Id="rIdStyles" Type="$_r/styles" Target="styles.xml"/>'
        '<Relationship Id="rIdStrings" Type="$_r/sharedStrings" Target="sharedStrings.xml"/>'
        '</Relationships>';
    final sstXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<sst xmlns="$_main" count="${shared.length}" uniqueCount="${shared.length}">'
        '${[for (final t in shared) '<si><t xml:space="preserve">${_esc(t)}</t></si>'].join()}</sst>';
    final types =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
        '${[for (var i = 0; i < b.sheets.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
        '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
        '<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/>'
        '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
        '</Types>';
    final rootRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="$_r/officeDocument" Target="xl/workbook.xml"/>'
        '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>'
        '</Relationships>';
    final core =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>${_esc(b.title)}</dc:title></cp:coreProperties>';

    ArchiveFile file(String name, String content) => ArchiveFile.bytes(name, utf8.encode(content));
    final a = Archive()
      ..add(file('[Content_Types].xml', types))
      ..add(file('_rels/.rels', rootRels))
      ..add(file('docProps/core.xml', core))
      ..add(file('xl/workbook.xml', workbook))
      ..add(file('xl/_rels/workbook.xml.rels', wbRels))
      ..add(file('xl/styles.xml', styles.xml()))
      ..add(file('xl/sharedStrings.xml', sstXml));
    for (final (i, x) in sheetXml.indexed) {
      a.add(file('xl/worksheets/sheet${i + 1}.xml', x));
    }
    return Uint8List.fromList(ZipEncoder().encode(a));
  }

  static String _abs(CellRange g) =>
      '\$${CellRef.colName(g.left)}\$${g.top + 1}:\$${CellRef.colName(g.right)}\$${g.bottom + 1}';

  static String _sheet(Workbook b, int si, Sheet s, Calc calc, _StyleTable styles, int Function(String) sst) {
    final lastRow = s.lastRow, lastCol = s.lastCol;
    final hidden = SheetOps.hiddenRows(s, calc, si);
    final out = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<worksheet xmlns="$_main" xmlns:r="$_r">',
    );
    if (s.print.fitWidth) out.write('<sheetPr><pageSetUpPr fitToPage="1"/></sheetPr>');
    out.write(
      '<dimension ref="${lastRow < 0 ? 'A1' : CellRange(0, 0, math.max(lastRow, 0), math.max(lastCol, 0)).a1}"/>',
    );
    final pane = s.freezeRow || s.freezeCol
        ? () {
            final x = s.freezeCol ? 1 : 0, y = s.freezeRow ? 1 : 0;
            final active = x > 0 && y > 0 ? 'bottomRight' : (y > 0 ? 'bottomLeft' : 'topRight');
            return '<pane${x > 0 ? ' xSplit="1"' : ''}${y > 0 ? ' ySplit="1"' : ''} topLeftCell="${CellRef(y, x).a1}" activePane="$active" state="frozen"/>';
          }()
        : '';
    out.write(
      '<sheetViews><sheetView workbookViewId="0"${si == b.active ? ' tabSelected="1"' : ''}'
      '${s.rtl ? ' rightToLeft="1"' : ''}${s.gridlines ? '' : ' showGridLines="0"'}>$pane</sheetView></sheetViews>',
    );
    out.write(
      '<sheetFormatPr defaultColWidth="${ptToChars(Sheet.defaultColWidth).toStringAsFixed(2)}" '
      'defaultRowHeight="${Sheet.defaultRowHeight}" customHeight="1"/>',
    );
    if (s.colWidths.isNotEmpty) {
      final cols = s.colWidths.keys.toList()..sort();
      out.write('<cols>');
      for (final c in cols) {
        out.write(
          '<col min="${c + 1}" max="${c + 1}" width="${ptToChars(s.colWidths[c]!).toStringAsFixed(2)}" customWidth="1"/>',
        );
      }
      out.write('</cols>');
    }
    out.write('<sheetData>');
    final rows = {...s.cells.keys, ...s.rowHeights.keys}.toList()..sort();
    for (final r in rows) {
      final row = s.cells[r] ?? const <int, Cell>{};
      final h = s.rowHeights[r];
      out.write(
        '<row r="${r + 1}"${h != null ? ' ht="$h" customHeight="1"' : ''}${hidden.contains(r) ? ' hidden="1"' : ''}>',
      );
      final cols = row.keys.toList()..sort();
      for (final c in cols) {
        final cell = row[c]!;
        final ref = CellRef(r, c).a1;
        final xf = styles.xf(cell.style);
        final sAttr = xf == 0 ? '' : ' s="$xf"';
        if (cell.isFormula) {
          final v = calc.valueAt(si, r, c);
          final f = '<f>${_esc(Formula.toExcel(cell.raw.substring(1)))}</f>';
          switch (v) {
            case final double d when d.isFinite:
              out.write('<c r="$ref"$sAttr>$f<v>${SheetOps.numText(d)}</v></c>');
            case final String t:
              out.write('<c r="$ref"$sAttr t="str">$f<v>${_esc(t)}</v></c>');
            case final bool x:
              out.write('<c r="$ref"$sAttr t="b">$f<v>${x ? 1 : 0}</v></c>');
            case final FormulaError e when FormulaError.codes.contains(e.code):
              out.write('<c r="$ref"$sAttr t="e">$f<v>${e.code}</v></c>');
            default:
              out.write('<c r="$ref"$sAttr>$f</c>');
          }
          continue;
        }
        final v = Calc.literal(cell.raw, cell.style);
        switch (v) {
          case null:
            out.write('<c r="$ref"$sAttr/>');
          case final double d:
            out.write('<c r="$ref"$sAttr><v>${SheetOps.numText(d)}</v></c>');
          case final bool x:
            out.write('<c r="$ref"$sAttr t="b"><v>${x ? 1 : 0}</v></c>');
          case final FormulaError e:
            out.write('<c r="$ref"$sAttr t="e"><v>${e.code}</v></c>');
          default:
            out.write('<c r="$ref"$sAttr t="s"><v>${sst('$v')}</v></c>');
        }
      }
      out.write('</row>');
    }
    out.write('</sheetData>');
    if (s.filterOn && lastRow >= 0) {
      final ref = CellRange(0, 0, math.max(lastRow, 0), math.max(lastCol, 0));
      out.write('<autoFilter ref="${ref.a1}"');
      final cols = s.filters.entries.where((e) => e.value.isNotEmpty).toList()..sort((a, b) => a.key.compareTo(b.key));
      if (cols.isEmpty) {
        out.write('/>');
      } else {
        out.write('>');
        for (final e in cols) {
          final visible = SheetOps.columnValues(s, calc, si, e.key).keys.where((v) => !e.value.contains(v));
          final blank = visible.contains('');
          out.write('<filterColumn colId="${e.key}"><filters${blank ? ' blank="1"' : ''}>');
          for (final v in visible.where((v) => v.isNotEmpty)) {
            out.write('<filter val="${_esc(v)}"/>');
          }
          out.write('</filters></filterColumn>');
        }
        out.write('</autoFilter>');
      }
    }
    if (s.merges.isNotEmpty) {
      out.write('<mergeCells count="${s.merges.length}">');
      for (final m in s.merges) {
        out.write('<mergeCell ref="${m.a1}"/>');
      }
      out.write('</mergeCells>');
    }
    final lists = s.validations.where((v) => v.options.isNotEmpty).toList();
    if (lists.isNotEmpty) {
      out.write('<dataValidations count="${lists.length}">');
      for (final v in lists) {
        final items = v.options.map((o) => o.replaceAll(',', ' ').replaceAll('"', '""')).join(',');
        out.write(
          '<dataValidation type="list" allowBlank="1" showInputMessage="1" showErrorMessage="1" sqref="${v.range.a1}">'
          '<formula1>"${_esc(items.length > 250 ? items.substring(0, 250) : items)}"</formula1></dataValidation>',
        );
      }
      out.write('</dataValidations>');
    }
    final p = s.print;
    if (p.gridlines) out.write('<printOptions gridLines="1"/>');
    final m = (p.margin / 72).toStringAsFixed(2);
    out.write('<pageMargins left="$m" right="$m" top="$m" bottom="$m" header="0.3" footer="0.3"/>');
    out.write(
      '<pageSetup paperSize="${_paper[p.paper] ?? 9}" orientation="${p.landscape ? 'landscape' : 'portrait'}"'
      '${p.fitWidth ? ' fitToWidth="1" fitToHeight="0"' : ''}/>',
    );
    out.write('</worksheet>');
    return out.toString();
  }

  // ------------------------------------------------------------ import

  /// Reads an `.xlsx` file into a workbook. [truncated] is set when a sheet
  /// was larger than [maxRows] × [maxCols].
  static Workbook read(Uint8List bytes, {required String id, required String title, void Function()? truncated}) {
    final pkg = OoxmlPackage.decode(bytes);
    final wb = pkg.xml('xl/workbook.xml');
    if (wb == null) throw const OfficeFormatException('missing xl/workbook.xml');
    final rels = pkg.rels('xl/workbook.xml');
    final shared = [
      for (final si in pkg.xml('xl/sharedStrings.xml')?.els('si') ?? const <Never>[])
        si.all('t').where((t) => t.parentElement?.localName != 'rPh').map((t) => t.innerText).join(),
    ];
    final xfs = _readStyles(pkg.xml('xl/styles.xml'));
    final date1904 = wb.el('workbookPr')?.at('date1904') == '1';
    final printTitles = <int>{};
    for (final d in wb.el('definedNames')?.els('definedName') ?? const <XmlElement>[]) {
      if (d.at('name') == '_xlnm.Print_Titles') {
        final i = int.tryParse(d.at('localSheetId') ?? '');
        if (i != null) printTitles.add(i);
      }
    }
    final sheets = <Sheet>[];
    final pendingLists = <(Sheet, CellRange, String)>[];
    var visibleIndex = 0;
    for (final (i, el) in (wb.el('sheets')?.els('sheet') ?? const <XmlElement>[]).indexed) {
      if (el.at('state') == 'hidden' || el.at('state') == 'veryHidden') continue;
      final target = rels[el.rid ?? ''];
      final ws = target == null ? null : pkg.xml(target);
      if (ws == null) continue;
      final s = _readSheet(el.at('name') ?? 'Sheet${i + 1}', ws, shared, xfs, date1904, pendingLists, truncated);
      s.print.repeatHeader = printTitles.contains(i);
      sheets.add(s);
      visibleIndex++;
    }
    if (sheets.isEmpty) throw const OfficeFormatException('no sheets');
    final book = Workbook(id: id, title: title, updated: DateTime.now(), sheets: sheets);
    final activeTab = int.tryParse(wb.el('bookViews')?.el('workbookView')?.at('activeTab') ?? '') ?? 0;
    book.active = activeTab.clamp(0, math.max(visibleIndex - 1, 0));
    // Lists given as ranges ("=$F$1:$F$5" or "Lists!A1:A9") take the values
    // there now.
    final calc = Calc(book);
    for (final (s, range, f) in pendingLists) {
      var src = f.startsWith('=') ? f.substring(1) : f;
      var si = sheets.indexOf(s);
      final bang = src.lastIndexOf('!');
      if (bang > 0) {
        var name = src.substring(0, bang);
        if (name.startsWith("'") && name.endsWith("'")) name = name.substring(1, name.length - 1).replaceAll("''", "'");
        si = book.indexOfSheet(name);
        src = src.substring(bang + 1);
      }
      final g = CellRange.parse(src.replaceAll(r'$', ''));
      if (g == null || si < 0 || g.rows * g.cols > 1000) continue;
      final options = [for (final ref in g.cells) calc.display(si, ref.row, ref.col)]
          .where((t) => t.trim().isNotEmpty)
          .toSet()
          .toList();
      if (options.isNotEmpty) s.validations.add(DataValidation(range, options));
    }
    return book;
  }

  static List<CellStyle> _readStyles(XmlElement? root) {
    if (root == null) return const [];
    final codes = <int, String>{
      ..._builtin,
      for (final f in root.el('numFmts')?.els('numFmt') ?? const <XmlElement>[])
        if (int.tryParse(f.at('numFmtId') ?? '') != null) int.parse(f.at('numFmtId')!): f.at('formatCode') ?? '',
    };
    Color? color(XmlElement? e) {
      final rgb = e?.at('rgb');
      if (rgb == null || rgb.length < 6) return null;
      final v = int.tryParse(rgb.length == 6 ? 'FF$rgb' : rgb, radix: 16);
      return v == null ? null : Color(v | 0xFF000000);
    }

    final fonts = [
      for (final f in root.el('fonts')?.els('font') ?? const <XmlElement>[])
        (
          bold: f.flag('b'),
          italic: f.flag('i'),
          underline: f.el('u') != null && f.val('u') != 'none',
          strike: f.flag('strike'),
          color: color(f.el('color')),
          size: double.tryParse(f.val('sz') ?? ''),
        ),
    ];
    final fills = [
      for (final f in root.el('fills')?.els('fill') ?? const <XmlElement>[])
        f.el('patternFill')?.at('patternType') == 'solid' ? color(f.el('patternFill')?.el('fgColor')) : null,
    ];
    final borders = [
      for (final b in root.el('borders')?.els('border') ?? const <XmlElement>[])
        ['left', 'right', 'top', 'bottom', 'start', 'end'].any((side) {
          final st = b.el(side)?.at('style');
          return st != null && st != 'none';
        }),
    ];
    final out = <CellStyle>[];
    for (final xf in root.el('cellXfs')?.els('xf') ?? const <XmlElement>[]) {
      final font = fonts.elementAtOrNull(int.tryParse(xf.at('fontId') ?? '') ?? 0);
      final fill = fills.elementAtOrNull(int.tryParse(xf.at('fillId') ?? '') ?? 0);
      final border = borders.elementAtOrNull(int.tryParse(xf.at('borderId') ?? '') ?? 0) ?? false;
      final numId = int.tryParse(xf.at('numFmtId') ?? '') ?? 0;
      final al = xf.el('alignment');
      final black = font?.color?.toARGB32() == 0xFF000000;
      out.add(
        CellStyle(
          bold: font?.bold ?? false,
          italic: font?.italic ?? false,
          underline: font?.underline ?? false,
          strike: font?.strike ?? false,
          color: black ? null : font?.color,
          fill: fill?.toARGB32() == 0xFFFFFFFF ? null : fill,
          fontSize: font?.size == null || (font!.size! - CellStyle.defaultFontSize).abs() < 0.1 ? null : font.size,
          hAlign: switch (al?.at('horizontal')) {
            'left' => HAlign.left,
            'center' || 'centerContinuous' => HAlign.center,
            'right' => HAlign.right,
            _ => HAlign.general,
          },
          vAlign: switch (al?.at('vertical')) {
            'top' => VAlign.top,
            'center' => VAlign.middle,
            _ => VAlign.bottom,
          },
          wrap: al?.at('wrapText') == '1' || al?.at('wrapText') == 'true',
          border: border,
          format: numId == 0 ? NumFormat.general : parseFormat(codes[numId] ?? ''),
        ),
      );
    }
    return out;
  }

  static int? _col(String? ref) {
    if (ref == null) return null;
    final m = RegExp('^[A-Z]+').firstMatch(ref);
    return m == null ? null : CellRef.colIndex(m[0]!);
  }

  static Sheet _readSheet(
    String name,
    XmlElement ws,
    List<String> shared,
    List<CellStyle> xfs,
    bool date1904,
    List<(Sheet, CellRange, String)> pendingLists,
    void Function()? truncated,
  ) {
    final view = ws.el('sheetViews')?.el('sheetView');
    final pane = view?.el('pane');
    final frozen = pane?.at('state') == 'frozen' || pane?.at('state') == 'frozenSplit';
    final s = Sheet(
      name: name,
      rtl: view?.at('rightToLeft') == '1' || view?.at('rightToLeft') == 'true',
      gridlines: view?.at('showGridLines') != '0' && view?.at('showGridLines') != 'false',
      freezeRow: frozen && (double.tryParse(pane?.at('ySplit') ?? '') ?? 0) >= 1,
      freezeCol: frozen && (double.tryParse(pane?.at('xSplit') ?? '') ?? 0) >= 1,
    );
    for (final c in ws.el('cols')?.els('col') ?? const <XmlElement>[]) {
      final min = int.tryParse(c.at('min') ?? '') ?? 1;
      final max = math.min(int.tryParse(c.at('max') ?? '') ?? min, maxCols);
      final w = double.tryParse(c.at('width') ?? '');
      if (w == null || max - min > 300) continue;
      for (var i = min; i <= max; i++) {
        s.colWidths[i - 1] = c.at('hidden') == '1' ? Sheet.minSize : charsToPt(w);
      }
    }
    final masters = <String, (String, int, int)>{};
    var rowIndex = -1;
    var cut = false;
    for (final row in ws.el('sheetData')?.els('row') ?? const <XmlElement>[]) {
      rowIndex = (int.tryParse(row.at('r') ?? '') ?? rowIndex + 2) - 1;
      if (rowIndex >= maxRows) {
        cut = true;
        break;
      }
      final ht = double.tryParse(row.at('ht') ?? '');
      if (ht != null && row.at('customHeight') == '1') s.rowHeights[rowIndex] = ht;
      var colIndex = -1;
      for (final c in row.els('c')) {
        colIndex = _col(c.at('r')) ?? colIndex + 1;
        if (colIndex >= maxCols) {
          cut = true;
          continue;
        }
        final style = xfs.elementAtOrNull(int.tryParse(c.at('s') ?? '') ?? 0) ?? CellStyle.plain;
        final t = c.at('t');
        final v = c.el('v')?.innerText;
        final f = c.el('f');
        String raw;
        var text = f?.innerText ?? '';
        if (f != null && f.at('t') == 'shared') {
          final si = f.at('si') ?? '';
          if (text.trim().isNotEmpty) {
            masters[si] = (text, rowIndex, colIndex);
          } else {
            final m = masters[si];
            text = m == null ? '' : Formula.shift(m.$1, rowIndex - m.$2, colIndex - m.$3);
          }
        }
        if (text.trim().isNotEmpty) {
          raw = '=$text';
        } else {
          final value = switch (t) {
            's' => shared.elementAtOrNull(int.tryParse(v ?? '') ?? -1) ?? '',
            'inlineStr' => c.all('t').map((e) => e.innerText).join(),
            'str' => v ?? '',
            'b' => v == '1' ? 'TRUE' : 'FALSE',
            'e' => v ?? '',
            _ => v ?? '',
          };
          if (t == 's' || t == 'inlineStr' || t == 'str') {
            // Text that would read as a number, a formula or TRUE stays text.
            raw = value.isNotEmpty && (value.startsWith('=') || Calc.literal(value, style) is! String)
                ? "'$value"
                : value;
          } else if (t == null || t == 'n') {
            final n = double.tryParse(value);
            raw = n == null ? value : SheetOps.numText(date1904 && style.format.isDateLike ? n + 1462 : n);
          } else {
            raw = value;
          }
        }
        if (raw.isEmpty && style == CellStyle.plain) continue;
        s.put(rowIndex, colIndex, Cell(raw: raw, style: style));
      }
    }
    for (final m in ws.el('mergeCells')?.els('mergeCell') ?? const <XmlElement>[]) {
      final g = CellRange.parse(m.at('ref') ?? '');
      if (g != null && !g.isSingle) s.merges.add(g);
    }
    for (final dv in ws.el('dataValidations')?.els('dataValidation') ?? const <XmlElement>[]) {
      if (dv.at('type') != 'list') continue;
      final f = dv.el('formula1')?.innerText.trim() ?? '';
      for (final part in (dv.at('sqref') ?? '').split(' ')) {
        final g = CellRange.parse(part);
        if (g == null) continue;
        if (f.startsWith('"')) {
          final items = f.substring(1, f.endsWith('"') ? f.length - 1 : f.length).replaceAll('""', '"');
          s.validations.add(
            DataValidation(g, [
              for (final o in items.split(','))
                if (o.trim().isNotEmpty) o.trim(),
            ]),
          );
        } else if (f.isNotEmpty) {
          pendingLists.add((s, g, f));
        }
      }
    }
    if (ws.el('autoFilter') != null) s.filterOn = true;
    final ps = ws.el('pageSetup');
    if (ps != null) {
      s.print.landscape = ps.at('orientation') == 'landscape';
      final size = int.tryParse(ps.at('paperSize') ?? '');
      s.print.paper = _paper.entries.firstWhere((e) => e.value == size, orElse: () => const MapEntry('a4', 9)).key;
      final fit = ws.el('sheetPr')?.el('pageSetUpPr')?.at('fitToPage');
      s.print.fitWidth = fit == '1' || fit == 'true' || ps.at('fitToWidth') == '1';
    }
    final po = ws.el('printOptions');
    s.print.gridlines = po == null ? s.gridlines : (po.at('gridLines') == '1' || po.at('gridLines') == 'true');
    if (cut) truncated?.call();
    return s;
  }
}

/// Unique fonts / fills / borders / formats → cell format (xf) indexes.
class _StyleTable {
  final _xfs = <CellStyle>[CellStyle.plain];
  final _xfIndex = <CellStyle, int>{CellStyle.plain: 0};
  final _fonts = <String>['<font><sz val="11"/><name val="Arial"/><family val="2"/></font>'];
  final _fills = <String>[
    '<fill><patternFill patternType="none"/></fill>',
    '<fill><patternFill patternType="gray125"/></fill>',
  ];
  final _borders = <String>[
    '<border><left/><right/><top/><bottom/><diagonal/></border>',
    '<border><left style="thin"><color auto="1"/></left><right style="thin"><color auto="1"/></right>'
        '<top style="thin"><color auto="1"/></top><bottom style="thin"><color auto="1"/></bottom><diagonal/></border>',
  ];
  final _numFmts = <String, int>{};
  final _xfXml = <String>['<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'];

  int _add(List<String> list, String x) {
    final i = list.indexOf(x);
    if (i >= 0) return i;
    list.add(x);
    return list.length - 1;
  }

  int xf(CellStyle s) {
    final known = _xfIndex[s];
    if (known != null) return known;
    final font = _add(
      _fonts,
      '<font>${s.bold ? '<b/>' : ''}${s.italic ? '<i/>' : ''}${s.strike ? '<strike/>' : ''}${s.underline ? '<u/>' : ''}'
      '<sz val="${SheetOps.numText(s.size)}"/>${s.color == null ? '' : '<color rgb="${SheetXlsx._hex(s.color!)}"/>'}'
      '<name val="Arial"/><family val="2"/></font>',
    );
    final fill = s.fill == null
        ? 0
        : _add(
            _fills,
            '<fill><patternFill patternType="solid"><fgColor rgb="${SheetXlsx._hex(s.fill!)}"/><bgColor indexed="64"/></patternFill></fill>',
          );
    final code = SheetXlsx.formatCode(s.format);
    final numId = code == null ? 0 : (code == '@' ? 49 : _numFmts.putIfAbsent(code, () => 164 + _numFmts.length));
    final h = switch (s.hAlign) {
      HAlign.general => null,
      HAlign.left => 'left',
      HAlign.center => 'center',
      HAlign.right => 'right',
    };
    final v = switch (s.vAlign) {
      VAlign.top => 'top',
      VAlign.middle => 'center',
      VAlign.bottom => null,
    };
    final align = h != null || v != null || s.wrap
        ? '<alignment${h == null ? '' : ' horizontal="$h"'}${v == null ? '' : ' vertical="$v"'}${s.wrap ? ' wrapText="1"' : ''}/>'
        : '';
    _xfXml.add(
      '<xf numFmtId="$numId" fontId="$font" fillId="$fill" borderId="${s.border ? 1 : 0}" xfId="0"'
      '${numId != 0 ? ' applyNumberFormat="1"' : ''}${font != 0 ? ' applyFont="1"' : ''}${fill != 0 ? ' applyFill="1"' : ''}'
      '${s.border ? ' applyBorder="1"' : ''}${align.isEmpty ? '/>' : ' applyAlignment="1">$align</xf>'}',
    );
    _xfs.add(s);
    return _xfIndex[s] = _xfs.length - 1;
  }

  String xml() {
    final nf = _numFmts.isEmpty
        ? ''
        : '<numFmts count="${_numFmts.length}">${[for (final e in _numFmts.entries) '<numFmt numFmtId="${e.value}" formatCode="${SheetXlsx._esc(e.key)}"/>'].join()}</numFmts>';
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<styleSheet xmlns="${SheetXlsx._main}">$nf'
        '<fonts count="${_fonts.length}">${_fonts.join()}</fonts>'
        '<fills count="${_fills.length}">${_fills.join()}</fills>'
        '<borders count="${_borders.length}">${_borders.join()}</borders>'
        '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
        '<cellXfs count="${_xfXml.length}">${_xfXml.join()}</cellXfs>'
        '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>'
        '</styleSheet>';
  }
}
