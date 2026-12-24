import 'dart:typed_data';

import '../document/doc_model.dart';
import '../pdf/overlay_items.dart';
import '../pdf/pdf_input.dart';
import '../storage/library_repository.dart';
import 'docx_import.dart';
import 'ooxml.dart';
import 'pptx_import.dart';
import 'text_export.dart';
import 'xlsx_import.dart';

/// Editable text of any library file, as document-editor blocks.
class OfficeTextContent {
  OfficeTextContent(
    this.blocks, {
    required this.rtl,
    this.fontSize = 12,
    this.landscape = false,
    this.notes = const {},
  });
  final List<DocBlock> blocks;
  final Map<String, String> notes;
  final bool rtl;
  final double fontSize;
  final bool landscape;
}

/// Separator of spreadsheet cells inside one paragraph. The document
/// exporter splits on it again to rebuild real cells (XLSX export).
const kCellSeparator = '  |  ';

/// Turns PDF, Word, Excel and PowerPoint files into blocks for the A4
/// document editor ("edit text directly"). Everything runs on the device.
class OfficeText {
  OfficeText({required this.newId, required this.saveImage, this.fontId = 'naskh'});

  final String Function() newId;
  final Future<String> Function(String name, Uint8List bytes) saveImage;
  final String fontId;

  Future<OfficeTextContent> fromBytes(FileKind kind, Uint8List bytes, {String? pdfPath, String? password}) async {
    switch (kind) {
      case FileKind.docx:
        final c = await DocxImporter(newId: newId, saveImage: saveImage).parse(bytes);
        return OfficeTextContent(
          normalizeRunSizes(c.blocks, c.fontSize),
          rtl: c.rtl,
          fontSize: c.fontSize,
          landscape: c.landscape,
          notes: c.notes,
        );
      case FileKind.xlsx:
        return fromSheets(XlsxImporter().parse(bytes));
      case FileKind.pptx:
        final deck = await PptxImporter(newId: newId, saveImage: saveImage, fontId: fontId).parse(bytes);
        return fromSlides(deck);
      case FileKind.pdf:
        if (pdfPath == null) throw const OfficeFormatException('pdf path required');
        return fromPdfPages(await TextExport.extract(PdfInput(pdfPath, password: password)));
    }
  }

  OfficeTextContent fromSheets(List<SheetData> sheets) {
    final blocks = <DocBlock>[];
    final all = StringBuffer();
    for (final (i, s) in sheets.indexed) {
      if (i > 0) blocks.add(DocBlock(id: newId(), type: BlockType.pageBreak));
      if (sheets.length > 1) blocks.add(_text(BlockType.heading2, s.name));
      for (final (r, row) in s.rows.indexed) {
        var cells = List.of(row);
        while (cells.isNotEmpty && cells.last.trim().isEmpty) {
          cells.removeLast();
        }
        if (cells.isEmpty) continue;
        final line = cells.map((c) => c.replaceAll('\n', ' ')).join(kCellSeparator);
        all.write('$line ');
        blocks.add(_text(BlockType.paragraph, line, bold: r == 0));
      }
    }
    return OfficeTextContent(blocks, rtl: sheets.any((s) => s.rtl) || mostlyArabic(all.toString()));
  }

  OfficeTextContent fromSlides(SlideDeck deck) {
    final blocks = <DocBlock>[];
    final all = StringBuffer();
    for (var page = 1; page <= deck.pages.length; page++) {
      final texts = deck.content.whereType<TextItem>().where((t) => t.page == page).toList()
        ..sort((a, b) {
          final dy = a.position.dy.compareTo(b.position.dy);
          return dy != 0 ? dy : a.position.dx.compareTo(b.position.dx);
        });
      if (page > 1) blocks.add(DocBlock(id: newId(), type: BlockType.pageBreak));
      for (final (i, t) in texts.indexed) {
        all.write('${t.text} ');
        for (final raw in t.text.split('\n')) {
          final line = raw.trim();
          if (line.isEmpty) continue;
          if (i == 0) {
            blocks.add(_text(BlockType.heading2, line));
          } else if (RegExp(r'^[•\-–▪●◦■]\s*').hasMatch(line)) {
            blocks.add(_text(BlockType.bullet, line.replaceFirst(RegExp(r'^[•\-–▪●◦■]\s*'), '')));
          } else {
            blocks.add(_text(BlockType.paragraph, line));
          }
        }
      }
      for (final img in [...deck.background, ...deck.content].whereType<ImageItem>().where((t) => t.page == page)) {
        final share = (img.rect.width / deck.pages[page - 1].width).clamp(0.2, 1.0);
        blocks.add(
          DocBlock(
            id: newId(),
            type: BlockType.image,
            align: BlockAlign.center,
            imagePath: img.imagePath,
            imageWidth: share,
          ),
        );
      }
    }
    return OfficeTextContent(blocks, rtl: mostlyArabic(all.toString()));
  }

  OfficeTextContent fromPdfPages(List<String> pages) {
    final blocks = <DocBlock>[];
    for (final (i, page) in pages.indexed) {
      if (i > 0) blocks.add(DocBlock(id: newId(), type: BlockType.pageBreak));
      for (final para in TextExport.paragraphs(page)) {
        blocks.add(_text(BlockType.paragraph, para.replaceAll('\n', ' ')));
      }
    }
    return OfficeTextContent(blocks, rtl: mostlyArabic(pages.join(' ')));
  }

  DocBlock _text(BlockType type, String text, {bool bold = false}) => DocBlock(
    id: newId(),
    type: type,
    runs: [TextRun(text, RunStyle(bold: bold))],
  );
}
