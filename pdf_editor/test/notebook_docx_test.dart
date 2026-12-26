import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:archive/archive.dart';
import 'package:arabic_pdf_editor/core/notebook/note_docx.dart';
import 'package:arabic_pdf_editor/core/notebook/note_ink.dart';
import 'package:arabic_pdf_editor/core/notebook/note_layout.dart';
import 'package:arabic_pdf_editor/core/notebook/note_tags.dart';
import 'package:arabic_pdf_editor/core/notebook/notebook_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'notebook_fixtures.dart';

void main() {
  late Directory dir;
  late String picture;

  setUpAll(() async {
    await loadNotebookFonts();
    dir = Directory.systemTemp.createTempSync('note_docx');
    addTearDown(() => dir.deleteSync(recursive: true));
    final pic = img.Image(width: 120, height: 60);
    img.fill(pic, color: img.ColorRgb8(20, 120, 200));
    picture = '${dir.path}/pic.png';
    File(picture).writeAsBytesSync(img.encodePng(pic));
  });

  const words = NoteDocxText(notConverted: 'NOT IN WORD', ink: _ink, pdf: _pdf, turned: _turned);

  NotePage page({NoteDrawing? drawing}) => NotePage(
    id: 'p',
    created: DateTime(2026, 12, 25, 9, 5),
    updated: DateTime(2026, 12, 25),
    title: 'محاضرة الفيزياء',
    text: 'السرعة = المسافة ÷ الزمن\nمراجعة Physics 101\nسؤال للأستاذ\nفقرة أخيرة',
    tags: [
      NoteTag(paragraph: 1, todo: true, done: true),
      NoteTag(paragraph: 2, flag: NoteFlag.question, todo: true),
    ],
    drawing: drawing,
  );

  Archive unzip(Uint8List b) => ZipDecoder().decodeBytes(b);
  String xml(Archive a, String name) => utf8.decode(a.findFile(name)!.content as List<int>);

  /// The document's paragraphs and tables, in order, as plain text.
  List<String> body(String doc) {
    final out = <String>[];
    for (final m in RegExp(r'<w:tbl>.*?</w:tbl>|<w:p[ >].*?</w:p>', dotAll: true).allMatches(doc)) {
      final s = m.group(0)!;
      if (s.startsWith('<w:tbl>')) {
        out.add('TABLE:${RegExp(r'<w:t[^>]*>([^<]*)</w:t>').allMatches(s).map((t) => t.group(1)).join('|')}');
      } else if (s.contains('<w:drawing>')) {
        out.add('PICTURE');
      } else {
        out.add(RegExp(r'<w:t[^>]*>([^<]*)</w:t>').allMatches(s).map((t) => t.group(1)).join());
      }
    }
    return out;
  }

  test('text, tags, tables and pictures in order; a note says what Word cannot show', () {
    final p0 = page();
    final layout = NoteLayout.paginate(p0, notebookFamily);
    final p = p0.paper;
    // Beside the second paragraph's line, and the last.
    final y1 = NoteLayout.slotTop(p, NoteLayout.headerLines + layout.firstLines[1]!) + 4;
    final y3 = NoteLayout.slotTop(p, NoteLayout.headerLines + layout.firstLines[3]!) + 30;
    final d = NoteDrawing(
      boxes: [
        NoteImage(id: 'i', surface: NoteSurface.text, rect: Rect.fromLTWH(100, y3, 240, 120), file: 'pic.png'),
        NoteTable(
          id: 't',
          surface: NoteSurface.text,
          rect: Rect.fromLTWH(80, y1, 300, 20),
          cells: [
            ['المادة', 'Grade'],
            ['الفيزياء', '95'],
          ],
          rotation: 90,
        ),
      ],
      strokes: [
        NoteStroke(
          id: 's',
          surface: NoteSurface.text,
          points: const [Offset(1, 1), Offset(9, 9)],
          color: const Color(0xFF000000),
          width: 2,
        ),
        NoteStroke(
          id: 'q',
          surface: NoteSurface.pdf('a', 0),
          points: const [Offset(1, 1)],
          color: const Color(0xFF000000),
          width: 2,
        ),
      ],
      attachments: [
        NoteAttachment(id: 'a', file: 'a.pdf', name: 'slides.pdf', pages: const [Size(400, 300), Size(400, 300)]),
      ],
    );
    final bytes = NoteDocx.page(
      page(drawing: d),
      layout,
      text: words,
      file: (n) => '${dir.path}/$n',
    );
    final a = unzip(bytes);
    final doc = xml(a, 'word/document.xml');
    expect(body(doc), [
      'محاضرة الفيزياء',
      '2026/12/25  09:05',
      'السرعة = المسافة ÷ الزمن',
      '☑ مراجعة Physics 101',
      'TABLE:المادة|Grade|الفيزياء|95',
      '', // Word keeps a paragraph after a table
      '☐ ❓ سؤال للأستاذ',
      'فقرة أخيرة',
      'PICTURE',
      'NOT IN WORD• INK 1• PDF slides.pdf 2• TURNED 1',
    ]);
    // The ticked item is struck through; the page reads right to left.
    expect(RegExp(r'<w:strike/>[^]*?مراجعة Physics 101').hasMatch(doc), isTrue);
    expect(doc, contains('<w:bidi/>'));
    expect(a.files.where((f) => f.name.startsWith('word/media/')), hasLength(1));
  });

  test('a page with nothing Word cannot show has no note; a missing picture is skipped', () {
    final p0 = page(
      drawing: NoteDrawing(
        boxes: [
          NoteImage(id: 'i', surface: NoteSurface.text, rect: const Rect.fromLTWH(0, 200, 50, 50), file: 'gone.png'),
        ],
      ),
    );
    final bytes = NoteDocx.page(
      p0,
      NoteLayout.paginate(p0, notebookFamily),
      text: words,
      file: (n) => '${dir.path}/$n',
    );
    final out = body(xml(unzip(bytes), 'word/document.xml'));
    expect(out.where((s) => s.contains('NOT IN WORD')), isEmpty);
    expect(out, isNot(contains('PICTURE')));
  });

  test('a whole notebook: sections, pages and subpages, each page on a new page', () {
    final nb = Notebook(
      id: 'nb',
      title: 'دفتر الفصل',
      updated: DateTime(2026),
      sections: [
        NoteSection(
          id: 's1',
          title: 'الفيزياء',
          color: const Color(0xFF1565C0),
          pages: [
            PageRef(id: 'a'),
            PageRef(id: 'b', level: 1),
          ],
        ),
        NoteSection(
          id: 's2',
          title: 'Math',
          color: const Color(0xFF2E7D32),
          pages: [
            PageRef(id: 'c'),
            PageRef(id: 'gone'),
          ],
        ),
      ],
    );
    NotePage mk(String id, String title, String text) =>
        NotePage(id: id, created: DateTime(2026), updated: DateTime(2026), title: title, text: text);
    final pages = {'a': mk('a', 'الأولى', 'نص أ'), 'b': mk('b', 'فرعية', 'نص ب'), 'c': mk('c', 'Algebra', 'x + y = 2')};
    final bytes = NoteDocx.notebook(
      nb,
      (id) => pages[id] == null ? null : (pages[id]!, NoteLayout.paginate(pages[id]!, notebookFamily)),
      text: words,
      file: (_) => null,
    );
    final doc = xml(unzip(bytes), 'word/document.xml');
    final texts = body(doc).where((s) => s.isNotEmpty && !s.startsWith('2026')).toList();
    expect(texts, ['الفيزياء', 'الأولى', 'نص أ', 'فرعية', 'نص ب', 'Math', 'Algebra', 'x + y = 2']);
    expect('<w:br w:type="page"/>'.allMatches(doc).length, 2);
    expect(doc, contains('Heading1'));
    expect(doc, contains('Heading2'));
    expect(doc, contains('Heading3'));
  });

  test('Word and LibreOffice open it', () async {
    final soffice = ['/usr/bin/soffice', '/usr/bin/libreoffice'].where((p) => File(p).existsSync()).firstOrNull;
    if (soffice == null) return;
    final p0 = page(
      drawing: NoteDrawing(
        boxes: [
          NoteTable(
            id: 't',
            surface: NoteSurface.text,
            rect: const Rect.fromLTWH(80, 120, 300, 20),
            cells: [
              ['المادة', 'Grade'],
            ],
          ),
          NoteImage(id: 'i', surface: NoteSurface.text, rect: const Rect.fromLTWH(80, 200, 200, 100), file: 'pic.png'),
        ],
      ),
    );
    final out = Directory('${dir.path}/lo')..createSync();
    final f = File('${out.path}/note.docx')
      ..writeAsBytesSync(
        NoteDocx.page(p0, NoteLayout.paginate(p0, notebookFamily), text: words, file: (n) => '${dir.path}/$n'),
      );
    final r = await Process.run(soffice, [
      '--headless',
      '--convert-to',
      'txt:Text (encoded):UTF8',
      '--outdir',
      out.path,
      f.path,
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    final txt = File('${out.path}/note.txt').readAsStringSync();
    expect(txt, contains('مراجعة Physics 101'));
    expect(txt, contains('Grade'));
    expect(txt, contains('سؤال للأستاذ'));
  }, timeout: const Timeout(Duration(minutes: 3)));
}

String _ink(int n) => 'INK $n';
String _pdf(String name, int pages) => 'PDF $name $pages';
String _turned(int n) => 'TURNED $n';
