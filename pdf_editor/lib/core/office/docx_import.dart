import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../arabic/text_spec.dart';
import '../document/doc_model.dart';
import 'ooxml.dart';

/// Result of reading a Word file: blocks for the A4 document creator.
class DocxContent {
  DocxContent({
    required this.blocks,
    required this.rtl,
    required this.fontSize,
    required this.landscape,
    this.notes = const {},
  });
  final List<DocBlock> blocks;

  /// Footnote texts referenced by runs ([RunStyle.note]).
  final Map<String, String> notes;
  final bool rtl;
  final double fontSize;
  final bool landscape;
}

/// Reads `.docx` locally into editable [DocBlock]s: headings (by style),
/// bold / italic / underline / strike / color / size runs, alignment and
/// right-to-left paragraphs, bullet and numbered lists, page breaks and
/// inline images, tables, hyperlinks, superscript/subscript and footnotes.
class DocxImporter {
  DocxImporter({required this.newId, required this.saveImage});

  final String Function() newId;

  /// Stores an embedded image; returns its path on disk.
  final Future<String> Function(String name, Uint8List bytes) saveImage;

  late OoxmlPackage _pkg;
  final _headingLevel = <String, int>{};
  final _listNumbered = <String, bool>{};

  /// List numbering defined by a paragraph style (e.g. "List Bullet").
  final _styleNum = <String, String>{};
  final _styleList = <String, bool>{};
  Map<String, String> _rels = const {};
  Map<String, String> _links = const {};
  final _titleStyles = <String>{};
  // Footnotes of the file by Word id, and the ids given to those used.
  final _footnotes = <String, String>{};
  final _notes = <String, String>{};
  final _blocks = <DocBlock>[];
  final _sizes = <double, int>{};

  Future<DocxContent> parse(Uint8List bytes) async {
    _pkg = OoxmlPackage.decode(bytes);
    final doc = _pkg.xml('word/document.xml');
    if (doc == null) throw const OfficeFormatException('missing word/document.xml');
    _readStyles();
    _readNumbering();
    _rels = _pkg.rels('word/document.xml');
    _links = _pkg.externalRels('word/document.xml');
    _readFootnotes();
    final body = doc.el('body');
    if (body == null) throw const OfficeFormatException('empty document');
    await _container(body);
    while (_blocks.isNotEmpty && _blocks.last.type == BlockType.pageBreak) {
      _blocks.removeLast();
    }
    final text = _blocks.map((b) => b.plainText).join(' ');
    final common = _sizes.entries.isEmpty
        ? 12.0
        : (_sizes.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
    final sect = body.el('sectPr')?.el('pgSz');
    final landscape =
        sect?.at('orient') == 'landscape' ||
        (double.tryParse(sect?.at('w') ?? '') ?? 0) > (double.tryParse(sect?.at('h') ?? '') ?? 1e9);
    return DocxContent(
      blocks: _blocks.isEmpty ? [DocBlock(id: newId())] : _blocks,
      rtl: mostlyArabic(text),
      fontSize: common.clamp(9, 16).toDouble(),
      landscape: landscape,
      notes: _notes,
    );
  }

  void _readFootnotes() {
    final root = _pkg.xml('word/footnotes.xml');
    if (root == null) return;
    for (final f in root.els('footnote')) {
      final id = f.at('id');
      final type = f.at('type');
      if (id == null || (type != null && type != 'normal')) continue;
      final text = [for (final pp in f.all('p')) _plain(pp)].join(' ').trim();
      if (text.isNotEmpty) _footnotes[id] = text;
    }
  }

  void _readStyles() {
    final styles = _pkg.xml('word/styles.xml');
    if (styles == null) return;
    for (final s in styles.els('style')) {
      final id = s.at('styleId');
      final name = (s.val('name') ?? '').toLowerCase();
      if (id == null) continue;
      final level = switch (name) {
        'title' || 'heading 1' => 1,
        'subtitle' || 'heading 2' => 2,
        _ when name.startsWith('heading ') => 3,
        _ => 0,
      };
      if (level > 0) _headingLevel[id] = level;
      if (name == 'title') _titleStyles.add(id);
      final num = s.el('pPr')?.el('numPr')?.val('numId');
      if (num != null) _styleNum[id] = num;
      if (name.startsWith('list bullet')) _styleList[id] = false;
      if (name.startsWith('list number')) _styleList[id] = true;
    }
  }

  void _readNumbering() {
    final num = _pkg.xml('word/numbering.xml');
    if (num == null) return;
    final abstractFmt = <String, bool>{
      for (final a in num.els('abstractNum'))
        if (a.at('abstractNumId') != null)
          a.at('abstractNumId')!: () {
            final f = a.els('lvl').firstOrNull?.val('numFmt');
            return f != null && f != 'bullet' && f != 'none';
          }(),
    };
    for (final n in num.els('num')) {
      final id = n.at('numId');
      final abs = n.val('abstractNumId');
      if (id != null && abs != null) _listNumbered[id] = abstractFmt[abs] ?? false;
    }
  }

  Future<void> _container(XmlElement parent) async {
    for (final e in parent.childElements) {
      switch (e.localName) {
        case 'p':
          await _paragraph(e);
        case 'tbl':
          await _table(e);
        case 'sdt':
          final content = e.el('sdtContent');
          if (content != null) await _container(content);
      }
    }
  }

  Future<void> _table(XmlElement tbl) async {
    final rows = <List<String>>[];
    var header = false;
    for (final (i, tr) in tbl.els('tr').indexed) {
      final cells = <String>[];
      for (final tc in tr.els('tc')) {
        final text = [for (final pp in tc.all('p')) _plain(pp)].where((t) => t.trim().isNotEmpty).join('\n');
        cells.add(text.trim());
        // Merged cells across columns keep their place.
        final span = int.tryParse(tc.el('tcPr')?.val('gridSpan') ?? '') ?? 1;
        for (var k = 1; k < span; k++) {
          cells.add('');
        }
      }
      if (i == 0) {
        final bold = tr.all('r').isNotEmpty && tr.all('r').every((r) => r.el('rPr')?.flag('b') ?? false);
        header = tr.el('trPr')?.el('tblHeader') != null || bold;
      }
      rows.add(cells);
    }
    if (rows.every((r) => r.every((c) => c.isEmpty))) return;
    final text = rows.expand((r) => r).join(' ');
    final bidi = tbl.el('tblPr')?.el('bidiVisual') != null;
    _blocks.add(
      DocBlock(
        id: newId(),
        type: BlockType.table,
        dir: bidi || mostlyArabic(text) ? TextDir.rtl : TextDir.auto,
        table: TableData(rows: rows, header: header)..normalize(),
      ),
    );
  }

  String _plain(XmlElement p) => [for (final t in p.all('t')) t.innerText].join();

  Future<void> _paragraph(XmlElement para) async {
    final ppr = para.el('pPr');
    final styleId = ppr?.val('pStyle');
    final heading = styleId == null ? 0 : (_headingLevel[styleId] ?? 0);
    final outline = int.tryParse(ppr?.val('outlineLvl') ?? '');
    final level = heading > 0 ? heading : (outline != null && outline < 3 ? outline + 1 : 0);
    final numId = ppr?.el('numPr')?.val('numId') ?? (styleId == null ? null : _styleNum[styleId]);
    final bidi = ppr?.flag('bidi') ?? false;
    final jc = ppr?.val('jc');

    var type = styleId != null && _titleStyles.contains(styleId)
        ? BlockType.title
        : switch (level) {
            1 => BlockType.heading1,
            2 => BlockType.heading2,
            3 => BlockType.heading3,
            _ => BlockType.paragraph,
          };
    if (type == BlockType.paragraph && numId != null && numId != '0') {
      type = (_listNumbered[numId] ?? _styleList[styleId] ?? false) ? BlockType.numbered : BlockType.bullet;
    } else if (type == BlockType.paragraph && styleId != null && _styleList.containsKey(styleId)) {
      type = _styleList[styleId]! ? BlockType.numbered : BlockType.bullet;
    }
    // Right-to-left paragraphs: Word's "left"/"right" there both read as the
    // start edge in practice; keep explicit centre / justify / end.
    final align = switch (jc) {
      'center' => BlockAlign.center,
      'both' || 'distribute' => BlockAlign.justify,
      'end' => BlockAlign.end,
      'right' when !bidi => BlockAlign.end,
      _ => BlockAlign.start,
    };

    final runs = <TextRun>[];
    final images = <(String, double)>[];
    var pageBreakAfter = false;
    if (ppr?.el('pageBreakBefore') != null && _blocks.isNotEmpty) {
      _blocks.add(DocBlock(id: newId(), type: BlockType.pageBreak));
    }

    Future<void> walk(XmlElement node, {String? link}) async {
      for (final e in node.childElements) {
        switch (e.localName) {
          case 'r':
            var style = _runStyle(e.el('rPr'));
            if (link != null) style = style.copyWith(link: link);
            for (final c in e.childElements) {
              switch (c.localName) {
                case 't':
                  _addRun(runs, c.innerText, style);
                case 'tab':
                  _addRun(runs, '    ', style);
                case 'footnoteReference':
                  final text = _footnotes[c.at('id') ?? ''];
                  if (text != null) {
                    final id = newId();
                    _notes[id] = text;
                    _addRun(runs, '${_notes.length}', style.copyWith(note: id, script: TextScript.sup));
                  }
                case 'br':
                  if (c.at('type') == 'page') {
                    pageBreakAfter = true;
                  } else {
                    _addRun(runs, '\n', style);
                  }
                case 'drawing' || 'pict':
                  // Width as a share of an A4 text column (~482 pt).
                  final cx = double.tryParse(c.all('extent').firstOrNull?.at('cx') ?? '');
                  final share = cx == null ? 0.6 : (cx / 12700 / 482).clamp(0.15, 1.0);
                  for (final blip in c.all('blip')) {
                    final target = _rels[blip.at('embed') ?? ''];
                    final data = target == null ? null : _pkg.bytes(target);
                    if (data != null) images.add((await saveImage(p.posix.basename(target!), data), share));
                  }
              }
            }
          case 'hyperlink':
            final target = _links[e.at('id') ?? ''];
            await walk(e, link: target ?? link);
          case 'smartTag' || 'ins' || 'fldSimple':
            await walk(e, link: link);
          case 'sdt':
            final content = e.el('sdtContent');
            if (content != null) await walk(content);
        }
      }
    }

    await walk(para);
    final text = runs.map((r) => r.text).join();
    if (text.trim().isNotEmpty || images.isEmpty) {
      final dir = bidi || mostlyArabic(text) ? TextDir.rtl : TextDir.auto;
      if (text.trim().isNotEmpty || _blocks.isEmpty || _blocks.last.plainText.trim().isNotEmpty) {
        _blocks.add(DocBlock(id: newId(), type: type, align: align, dir: dir, runs: runs));
      }
    }
    for (final (img, share) in images) {
      _blocks.add(
        DocBlock(id: newId(), type: BlockType.image, align: BlockAlign.center, imagePath: img, imageWidth: share),
      );
    }
    if (pageBreakAfter) _blocks.add(DocBlock(id: newId(), type: BlockType.pageBreak));
  }

  void _addRun(List<TextRun> runs, String text, RunStyle style) {
    if (text.isEmpty) return;
    if (runs.isNotEmpty && runs.last.style == style) {
      runs[runs.length - 1] = TextRun(runs.last.text + text, style);
    } else {
      runs.add(TextRun(text, style));
    }
  }

  RunStyle _runStyle(XmlElement? rpr) {
    if (rpr == null) return RunStyle.plain;
    final halfPoints = double.tryParse(rpr.val('sz') ?? rpr.val('szCs') ?? '');
    final size = halfPoints == null ? null : halfPoints / 2;
    if (size != null) _sizes[size] = (_sizes[size] ?? 0) + 1;
    final color = hexColor(rpr.val('color'));
    final u = rpr.val('u');
    return RunStyle(
      bold: rpr.flag('b') || rpr.flag('bCs'),
      italic: rpr.flag('i') || rpr.flag('iCs'),
      underline: rpr.el('u') != null && u != 'none',
      strike: rpr.flag('strike') || rpr.flag('dstrike'),
      color: color == null || color == 0xFF000000 ? null : Color(color),
      size: size,
      script: switch (rpr.val('vertAlign')) {
        'superscript' => TextScript.sup,
        'subscript' => TextScript.sub,
        _ => TextScript.normal,
      },
    );
  }
}

/// Drops run sizes equal to the body size so the document's base size rules.
List<DocBlock> normalizeRunSizes(List<DocBlock> blocks, double body) => [
  for (final b in blocks)
    b
      ..runs = [
        for (final r in b.runs)
          (r.style.size == null || (r.style.size! - body).abs() < 0.6 || b.type.isHeading)
              ? TextRun(
                  r.text,
                  RunStyle(
                    bold: r.style.bold,
                    italic: r.style.italic,
                    underline: r.style.underline,
                    strike: r.style.strike,
                    color: r.style.color,
                    script: r.style.script,
                    link: r.style.link,
                    note: r.style.note,
                  ),
                )
              : r,
      ],
];
