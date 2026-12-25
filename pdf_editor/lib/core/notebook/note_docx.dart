import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import '../arabic/text_spec.dart';
import '../document/doc_export.dart';
import '../document/doc_model.dart';
import 'note_ink.dart';
import 'note_layout.dart';
import 'note_tags.dart';
import 'notebook_model.dart';
import 'paper.dart';

/// Words a Word export of a notebook needs, in the user's language.
class NoteDocxText {
  const NoteDocxText({required this.notConverted, required this.ink, required this.pdf, required this.turned});

  /// Heading of the note about what Word cannot show.
  final String notConverted;

  /// "[n] pen and highlighter strokes".
  final String Function(int n) ink;

  /// "The PDF [name] ([pages] pages) and what is written on it".
  final String Function(String name, int pages) pdf;

  /// "[n] turned pictures or tables, placed upright".
  final String Function(int n) turned;
}

/// A notebook page (or a whole notebook) as a Word document: the title,
/// the date, each paragraph with its tags, and the tables and pictures
/// placed after the paragraph they sit beside. Handwriting and inserted
/// PDFs have no Word form: a note at the end of the page says what was
/// left out, so nothing goes missing silently.
class NoteDocx {
  NoteDocx._();

  static const _grey = Color(0xFF757575);
  static const _noteShade = Color(0xFFFFF8E1);
  static const _noteBorder = Color(0xFFFFB300);

  /// The symbol a tag shows in Word, and its colour.
  static List<(String, Color)> tagMarks(NoteTag t) => [
    if (t.todo) (t.done ? '☑' : '☐', t.done ? TagGlyphs.doneColor : TagGlyphs.todoColor),
    if (t.flag != null)
      (
        switch (t.flag!) {
          NoteFlag.important => '★',
          NoteFlag.question => '❓',
          NoteFlag.later => '⏰',
        },
        TagGlyphs.flagColor(t.flag!),
      ),
  ];

  /// [page] as Word. [layout] is how its text is laid out on the paper
  /// (to put tables and pictures after the right paragraph); [file] gives
  /// the path of a picture by its name.
  static Uint8List page(
    NotePage page,
    NotePagination layout, {
    required NoteDocxText text,
    required String? Function(String name) file,
  }) {
    final doc = _doc(page.title, page);
    doc.blocks.addAll(_blocks(page, layout, text: text, file: file, level: null));
    return DocExport.docx(doc);
  }

  /// Every page of [nb], section by section, each on a new page.
  /// [pages] gives each page with its layout (null for a missing one).
  static Uint8List notebook(
    Notebook nb,
    (NotePage, NotePagination)? Function(String id) pages, {
    required NoteDocxText text,
    required String? Function(String name) file,
  }) {
    final first = [
      for (final id in nb.pageIds)
        if (pages(id) case final p?) p.$1,
    ].firstOrNull;
    final doc = _doc(nb.title, first);
    var any = false;
    for (final s in nb.sections) {
      doc.blocks.add(
        DocBlock(id: _id(), type: BlockType.heading1, runs: [TextRun(s.title)], dir: _dir(s.title, first?.rtl ?? true)),
      );
      for (final ref in s.pages) {
        final entry = pages(ref.id);
        if (entry == null) continue;
        if (any) doc.blocks.add(DocBlock(id: _id(), type: BlockType.pageBreak));
        any = true;
        doc.blocks.addAll(_blocks(entry.$1, entry.$2, text: text, file: file, level: ref.level));
      }
    }
    return DocExport.docx(doc);
  }

  static int _ids = 0;
  static String _id() => 'n${_ids++}';

  static TextDir _dir(String s, bool rtl) => s.trim().isEmpty ? (rtl ? TextDir.rtl : TextDir.ltr) : TextDir.auto;

  static RichDoc _doc(String title, NotePage? like) {
    final p = like?.paper ?? PaperSpec();
    final preset = PageSizePreset.byId(p.sizeId) != null;
    final setup = PageSetup(
      rtl: like?.rtl ?? true,
      fontId: like?.fontId ?? 'naskh',
      fontSize: (p.spacingPt * 0.6).clamp(9.0, 16.0),
      sizeId: preset ? p.sizeId : PageSizePreset.customId,
      customWidthMm: Paper.ptToMm(p.widthPt),
      customHeightMm: Paper.ptToMm(p.heightPt),
      landscape: p.landscape,
      pageColor: p.pageColor.toARGB32() == 0xFFFFFFFF ? null : p.pageColor,
    );
    return RichDoc(id: 'notebook', title: title, updated: DateTime.now(), setup: setup);
  }

  static List<DocBlock> _blocks(
    NotePage page,
    NotePagination layout, {
    required NoteDocxText text,
    required String? Function(String name) file,
    required int? level,
  }) {
    final p = page.paper;
    final rtl = page.rtl;
    final out = <DocBlock>[];
    final title = page.title.trim();
    out.add(
      DocBlock(
        id: _id(),
        type: level == null ? BlockType.title : (level == 0 ? BlockType.heading2 : BlockType.heading3),
        dir: _dir(title, rtl),
        runs: [TextRun(title)],
      ),
    );
    out.add(
      DocBlock(
        id: _id(),
        dir: rtl ? TextDir.rtl : TextDir.ltr,
        runs: [TextRun(_date(page.created), const RunStyle(color: _grey, size: 9))],
      ),
    );

    // Tables and pictures go after the paragraph beside their centre.
    final lines = layout.lines.toList();
    final top = NoteLayout.contentRect(p).top;
    final after = <int, List<NoteBox>>{};
    for (final b
        in page.drawing.boxesOn(NoteSurface.text).toList()
          ..sort((a, b) => a.rect.center.dy.compareTo(b.rect.center.dy))) {
      final line = ((b.rect.center.dy - top) / p.spacingPt).floor() - NoteLayout.headerLines;
      final paragraph = line < 0
          ? -1
          : line < lines.length
          ? lines[line].paragraph
          : (lines.isEmpty ? -1 : lines.last.paragraph);
      (after[paragraph] ??= []).add(b);
    }
    final contentWidth = NoteLayout.contentRect(p).width;
    void boxes(int paragraph) {
      for (final b in after[paragraph] ?? const <NoteBox>[]) {
        switch (b) {
          case NoteTable():
            out.add(
              DocBlock(
                id: _id(),
                type: BlockType.table,
                dir: rtl ? TextDir.rtl : TextDir.ltr,
                table: TableData(rows: [for (final r in b.cells) List.of(r)], header: b.header),
              ),
            );
          case NoteImage():
            final path = file(b.file);
            if (path == null || !File(path).existsSync()) continue;
            out.add(
              DocBlock(
                id: _id(),
                type: BlockType.image,
                align: BlockAlign.center,
                imagePath: path,
                imageWidth: (b.rect.width / contentWidth).clamp(0.1, 1.0),
              ),
            );
        }
      }
    }

    boxes(-1);
    for (final (i, para) in page.text.split('\n').indexed) {
      final tag = NoteTags.at(page.tags, i);
      final done = tag != null && tag.todo && tag.done;
      final runs = <TextRun>[
        if (tag != null)
          for (final (mark, color) in tagMarks(tag)) TextRun('$mark ', RunStyle(color: color, bold: true)),
        if (para.isNotEmpty) TextRun(para, done ? const RunStyle(strike: true, color: _grey) : const RunStyle()),
      ];
      out.add(DocBlock(id: _id(), dir: _dir(para, rtl), runs: runs, spaceAfter: 2));
      boxes(i);
    }

    // What Word cannot show.
    final d = page.drawing;
    final strokes = d.strokes.where((s) => s.surface == NoteSurface.text).length;
    final turned = d.boxesOn(NoteSurface.text).where((b) => b.rotation % 360 != 0).length;
    final missing = [
      if (strokes > 0) text.ink(strokes),
      for (final a in d.attachments) text.pdf(a.name, a.pages.length),
      if (turned > 0) text.turned(turned),
    ];
    if (missing.isNotEmpty) {
      out.add(
        DocBlock(
          id: _id(),
          dir: rtl ? TextDir.rtl : TextDir.ltr,
          shade: _noteShade,
          boxBorder: _noteBorder,
          spaceBefore: 12,
          runs: [
            TextRun('${text.notConverted}\n', const RunStyle(bold: true)),
            TextRun(missing.map((m) => '• $m').join('\n')),
          ],
        ),
      );
    }
    return out;
  }

  static String _date(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}/${two(d.month)}/${two(d.day)}  ${two(d.hour)}:${two(d.minute)}';
  }
}
