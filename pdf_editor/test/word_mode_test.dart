import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/arabic/arabic_text_service.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/document/doc_export.dart';
import 'package:arabic_pdf_editor/core/document/doc_model.dart';
import 'package:arabic_pdf_editor/core/document/doc_render_service.dart';
import 'package:arabic_pdf_editor/core/document/doc_text_tools.dart';
import 'package:arabic_pdf_editor/core/fonts/app_font.dart';
import 'package:arabic_pdf_editor/core/fonts/font_manager.dart';
import 'package:arabic_pdf_editor/core/office/docx_import.dart';
import 'package:arabic_pdf_editor/core/storage/app_paths.dart';
import 'package:arabic_pdf_editor/features/document/rich_text_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

AppFont _font(String id, String family, String file) =>
    AppFont(id: id, displayName: family, family: family, path: File('assets/fonts/$file').absolute.path, builtin: true);

DocBlock _p(String id, String text, {BlockType type = BlockType.paragraph, RunStyle style = RunStyle.plain}) =>
    DocBlock(id: id, type: type, runs: [TextRun(text, style)]);

/// A document using every phase-2 element.
RichDoc _wordDoc() => RichDoc(
  id: 'w',
  title: 'وضع المستند',
  updated: DateTime(2026),
  setup: PageSetup(header: 'تقرير', footer: 'صفحة {page} من {pages}', headingColor: const Color(0xFF1F3A5F)),
  notes: {'n1': 'مصدر الحاشية الأولى', 'n2': 'Second note'},
  blocks: [
    _p('t', 'التقرير السنوي', type: BlockType.title),
    DocBlock(id: 'toc', type: BlockType.toc, runs: const [TextRun('المحتويات')]),
    DocBlock(id: 'br1', type: BlockType.pageBreak),
    _p('h1', 'المقدمة', type: BlockType.heading1),
    DocBlock(
      id: 'p1',
      runs: const [
        TextRun('الماء H'),
        TextRun('2', RunStyle(script: TextScript.sub)),
        TextRun('O و E=mc'),
        TextRun('2', RunStyle(script: TextScript.sup)),
        TextRun(' نص'),
        TextRun('1', RunStyle(note: 'n1', script: TextScript.sup)),
        TextRun(' وموقع '),
        TextRun('المثال', RunStyle(link: 'example.com')),
      ],
      lineHeight: 2,
      spaceBefore: 12,
      shade: const Color(0xFFE3F2FD),
      boxBorder: const Color(0xFF546E7A),
    ),
    DocBlock(
      id: 'tb',
      type: BlockType.table,
      table: TableData(
        rows: [
          ['الاسم', 'الكمية', 'Price'],
          ['قلم', '3', '2.5'],
        ],
      ),
    ),
    DocBlock(id: 'br2', type: BlockType.pageBreak),
    _p('h2', 'Results', type: BlockType.heading2),
    DocBlock(
      id: 'p2',
      dir: TextDir.ltr,
      runs: const [
        TextRun('English text'),
        TextRun('2', RunStyle(note: 'n2', script: TextScript.sup)),
      ],
    ),
    DocBlock(
      id: 'sh',
      type: BlockType.shape,
      imageWidth: 0.3,
      shape: ShapeData(kind: DocShapeKind.star),
    ),
    DocBlock(
      id: 'box',
      type: BlockType.textBox,
      imageWidth: 0.5,
      boxBorder: const Color(0xFF546E7A),
      runs: const [TextRun('مربع نص حر')],
    ),
  ],
);

void main() {
  setUpAll(() {
    FontManager.instance.debugSetFonts([
      _font(FontManager.defaultFontId, 'NotoNaskhArabic', 'NotoNaskhArabic-Regular.ttf'),
      _font('amiri', 'Amiri', 'Amiri-Regular.ttf'),
    ]);
    ArabicTextService.instance.preferred = 'compat';
    AppPaths.initForTesting(Directory.systemTemp.createTempSync('word_mode'));
    DocRenderService.forceFallback = true;
  });

  group('model', () {
    test('every new element survives a save and load', () {
      final back = RichDoc.fromMap(jsonDecode(jsonEncode(_wordDoc().toMap())) as Map);
      expect(back.notes, {'n1': 'مصدر الحاشية الأولى', 'n2': 'Second note'});
      expect(back.setup.headingColor, const Color(0xFF1F3A5F));
      expect(back.blocks.first.type, BlockType.title);
      final p1 = back.blocks.firstWhere((b) => b.id == 'p1');
      expect(p1.runs[1].style.script, TextScript.sub);
      expect(p1.runs[3].style.script, TextScript.sup);
      expect(p1.runs[5].style.note, 'n1');
      expect(p1.runs.last.style.link, 'example.com');
      expect((p1.lineHeight, p1.spaceBefore, p1.spaceAfter), (2.0, 12.0, null));
      expect(p1.shade, const Color(0xFFE3F2FD));
      expect(p1.boxBorder, const Color(0xFF546E7A));
      final t = back.blocks.firstWhere((b) => b.type == BlockType.table).table!;
      expect(t.rows, [
        ['الاسم', 'الكمية', 'Price'],
        ['قلم', '3', '2.5'],
      ]);
      expect(t.header, isTrue);
      expect(back.blocks.firstWhere((b) => b.type == BlockType.shape).shape!.kind, DocShapeKind.star);
      expect(back.blocks.firstWhere((b) => b.type == BlockType.textBox).imageWidth, 0.5);
      // Older documents without the new keys still load.
      final legacy = RichDoc.fromMap({
        'id': 'x',
        'title': 'old',
        'blocks': [
          {
            'id': 'a',
            'type': 'paragraph',
            'runs': [
              {'t': 'hi', 'b': true},
            ],
          },
        ],
      });
      expect(legacy.notes, isEmpty);
      expect(legacy.blocks.single.runs.single.style, const RunStyle(bold: true));
    });

    test('tables grow and shrink keeping every row the same width', () {
      final t = TableData.empty(2, 2)..rows[0][0] = 'a';
      t.insertColumn(1);
      t.insertRow(2);
      expect(t.rows.length, 3);
      expect(t.rows.every((r) => r.length == 3), isTrue);
      expect(t.rows[0], ['a', '', '']);
      t
        ..removeColumn(0)
        ..removeRow(0);
      expect((t.rows.length, t.columns), (2, 2));
      // Never below one row / column.
      final one = TableData.empty(1, 1)
        ..removeRow(0)
        ..removeColumn(0);
      expect((one.rows.length, one.columns), (1, 1));
    });
  });

  group('text tools', () {
    test('change case touches English only and keeps lengths', () {
      const s = 'hello WORLD. مرحبا بالعالم. new line';
      for (final m in CaseMode.values) {
        expect(DocText.changeCase(s, m).length, s.length);
        expect(DocText.changeCase(s, m).contains('مرحبا بالعالم'), isTrue);
      }
      expect(DocText.changeCase(s, CaseMode.upper), 'HELLO WORLD. مرحبا بالعالم. NEW LINE');
      expect(DocText.changeCase(s, CaseMode.lower), 'hello world. مرحبا بالعالم. new line');
      expect(DocText.changeCase(s, CaseMode.title), 'Hello World. مرحبا بالعالم. New Line');
      expect(DocText.changeCase('hello. world', CaseMode.sentence), 'Hello. World');
      expect(DocText.changeCase('aBc', CaseMode.toggle), 'AbC');
    });

    test('Arabic search ignores diacritics and letter forms', () {
      const text = 'قالَ إبراهيمُ: الْمَدرسةُ الكبرى في مدرسه أخرى';
      expect(DocText.find(text, 'ابراهيم'), hasLength(1));
      expect(DocText.find(text, 'المدرسة'), hasLength(1));
      // ة / ه match, so both spellings are found.
      expect(DocText.find(text, 'مدرسة'), hasLength(2));
      expect(DocText.find(text, 'الكبري'), hasLength(1));
      // The match covers the diacritics of the last letter.
      final (s, e) = DocText.find(text, 'قال').single;
      expect(text.substring(s, e), 'قالَ');
      // English: case and whole words.
      expect(DocText.find('Cat cat concat', 'cat'), hasLength(3));
      expect(DocText.find('Cat cat concat', 'cat', matchCase: true), hasLength(2));
      expect(DocText.find('Cat cat concat', 'cat', wholeWord: true), hasLength(2));
      expect(DocText.find('abc', ''), isEmpty);
    });

    test('word count, table of contents and footnote order', () {
      final doc = _wordDoc();
      final st = DocText.stats(doc);
      expect(st.footnotes, 2);
      expect(st.tables, 1);
      expect(st.words, greaterThan(20));
      expect(st.characters, greaterThan(st.charactersNoSpaces));
      // Numbers count as words, as in Word.
      expect(DocText.words('مرحبا بالعالم، hello-world 2026'), 4);
      final toc = DocText.toc(doc);
      expect(toc.map((e) => (e.level, e.text)), [(1, 'المقدمة'), (2, 'Results')]);
      expect(DocText.noteOrder(doc), ['n1', 'n2']);
      expect(DocRenderService.noteMarks(doc), {'n1': '١', 'n2': '٢'});
      doc.notes['orphan'] = 'x';
      DocText.pruneNotes(doc);
      expect(doc.notes.keys, ['n1', 'n2']);
      expect(DocRenderService.normalizeLink('example.com'), 'https://example.com');
      expect(DocRenderService.normalizeLink('a@b.com'), 'mailto:a@b.com');
      expect(DocRenderService.normalizeLink('+966 55 123 4567'), 'tel:+966551234567');
      expect(DocRenderService.normalizeLink('http://x.org'), 'http://x.org');
    });
  });

  group('editor text field', () {
    RichTextController ctrl(List<TextRun> runs) => RichTextController(runs: runs, styleOf: (_) => const TextStyle());

    test('paste keeps formatting; replacing a range keeps the rest', () {
      final c = ctrl(const [TextRun('ab'), TextRun('cd', RunStyle(bold: true))]);
      c.selection = const TextSelection(baseOffset: 2, extentOffset: 4); // "bc"
      expect(c.selectedText, 'bc');
      expect(c.selectedRuns.map((r) => (r.text, r.style.bold)), [('b', false), ('c', true)]);
      c.insertRuns(const [TextRun('X', RunStyle(italic: true))]);
      expect(c.plainText, 'aXd');
      expect(c.runs.map((r) => (r.text, r.style.italic, r.style.bold)), [
        ('a', false, false),
        ('X', true, false),
        ('d', false, true),
      ]);
      expect(c.selection, const TextSelection.collapsed(offset: 3));
    });

    test('word under the caret and typing after a footnote mark', () {
      final c = ctrl(const [TextRun('مرحبا بالعالم'), TextRun('١', RunStyle(note: 'n', script: TextScript.sup))]);
      c.selection = const TextSelection.collapsed(offset: 3);
      final (a, b) = c.selectionOrWord();
      expect(c.text.substring(a, b), 'مرحبا');
      // Typing right after the footnote number is ordinary text.
      c.selection = TextSelection.collapsed(offset: c.text.length);
      c.value = TextEditingValue(
        text: '${c.text}x',
        selection: TextSelection.collapsed(offset: c.text.length + 1),
      );
      expect(c.runs.last.text, 'x');
      expect(c.runs.last.style, RunStyle.plain);
    });

    test('find matches are painted without changing the text', () {
      final c = ctrl(const [TextRun('one two one')]);
      c.setHits(const [(0, 3), (8, 11)], 1);
      final span = c.buildTextSpan(context: _FakeContext(), withComposing: false);
      final colors = [
        for (final s in span.children!.cast<TextSpan>())
          if (s.text!.replaceAll('\u200B', '').isNotEmpty) (s.text, s.style?.backgroundColor),
      ];
      expect(colors, [('one', const Color(0x66FFEB3B)), (' two ', null), ('one', const Color(0xFFFF9800))]);
      expect(c.plainText, 'one two one');
    });
  });

  group('PDF', () {
    test('contents page numbers, footnotes, tables and links', () async {
      final doc = _wordDoc();
      final m = await DocRenderService.measure(doc);
      expect(m.pages, 3);
      // Headings after the page breaks: Introduction on page 2, Results on 3.
      expect(m.headingPages, {'h1': 2, 'h2': 3});
      final bytes = await DocRenderService.render(doc);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      try {
        expect(pdf.pages.count, 3);
        final all = sf.PdfTextExtractor(pdf).extractText();
        expect(all, contains('Price'));
        expect(all, contains('Second note'));
        // A web link annotation for "example.com".
        final uris = <String>[];
        for (var i = 0; i < pdf.pages.count; i++) {
          final annots = pdf.pages[i].annotations;
          for (var k = 0; k < annots.count; k++) {
            final a = annots[k];
            if (a is sf.PdfUriAnnotation) uris.add(a.uri);
            if (a is sf.PdfTextWebLink) uris.add(a.url);
          }
        }
        expect(uris, contains('https://example.com'));
      } finally {
        pdf.dispose();
      }
    });
  });

  group('exports', () {
    Map<String, String> unzip(Uint8List bytes) => {
      for (final f in ZipDecoder().decodeBytes(bytes))
        if (f.isFile) f.name: utf8.decode(f.content as List<int>, allowMalformed: true),
    };

    test('DOCX writes real tables, links, footnotes, contents and header fields', () async {
      final files = unzip(DocExport.docx(_wordDoc()));
      final body = files['word/document.xml']!;
      expect(body, contains('<w:tbl>'));
      expect(body, contains('<w:tblHeader/>'));
      expect(body, contains('<w:pStyle w:val="Title"/>'));
      expect(body, contains('<w:vertAlign w:val="subscript"/>'));
      expect(body, contains('<w:footnoteReference w:id="1"/>'));
      expect(body, contains('<w:footnoteReference w:id="2"/>'));
      expect(body, contains('TOC \\o "1-3"'));
      expect(body, contains('<w:hyperlink r:id="rIdLink1"'));
      expect(body, contains('<v:polyline'));
      expect(body, contains('w:fill="E3F2FD"'));
      expect(body, contains('<w:spacing w:before="240" w:line="480" w:lineRule="auto"/>'));
      expect(files['word/footnotes.xml'], contains('مصدر الحاشية الأولى'));
      expect(files['word/_rels/document.xml.rels'], contains('Target="https://example.com" TargetMode="External"'));
      expect(files['word/footer1.xml'], contains('NUMPAGES'));
      expect(files['word/footer1.xml'], contains(' PAGE '));
      expect(files['word/header1.xml'], contains('تقرير'));
      expect(files['[Content_Types].xml'], contains('/word/footnotes.xml'));

      // And it reads back into the editor.
      final tmp = Directory.systemTemp.createTempSync('word_rt');
      var n = 0;
      final back = await DocxImporter(
        newId: () => 'id${n++}',
        saveImage: (name, bytes) async => (File('${tmp.path}/$name')..writeAsBytesSync(bytes)).path,
      ).parse(DocExport.docx(_wordDoc()));
      final b = back.blocks;
      expect(b.first.type, BlockType.title);
      expect(b.where((x) => x.type == BlockType.table).first.table!.rows.first, ['الاسم', 'الكمية', 'Price']);
      final p1 = b.firstWhere((x) => x.plainText.startsWith('الماء'));
      expect(p1.runs.any((r) => r.style.script == TextScript.sub && r.text == '2'), isTrue);
      expect(p1.runs.any((r) => r.style.link == 'https://example.com'), isTrue);
      final noteRun = p1.runs.firstWhere((r) => r.style.note != null);
      expect(back.notes[noteRun.style.note], 'مصدر الحاشية الأولى');
    });

    test('HTML and text keep tables, notes, links and contents', () {
      final html = DocExport.html(_wordDoc());
      expect(html, contains('<table dir="rtl">'));
      expect(html, contains('<th style="background:#E3EAF0'));
      expect(html, contains('<sub>2</sub>'));
      expect(html, contains('<a href="https://example.com">'));
      expect(html, contains('<a href="#h-h1">المقدمة</a>'));
      expect(html, contains('id="fn-n1"'));
      expect(html, contains('<svg'));
      expect(html, contains('<h1 class="title"'));
      final txt = DocExport.txt(_wordDoc());
      expect(txt, contains('الاسم\tالكمية\tPrice'));
      expect(txt, contains('[١] مصدر الحاشية الأولى'));
      expect(txt, contains('  Results'));
    });
  });
}

class _FakeContext extends Fake implements BuildContext {}
