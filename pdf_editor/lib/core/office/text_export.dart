import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'package:pdfrx/pdfrx.dart' show PdfPageBaseExtensions;

import '../pdf/pdf_input.dart';
import '../pdf/pdf_render_service.dart';
import 'arabic_forms.dart';
import 'ooxml.dart';

enum TextExportFormat {
  txt('.txt'),
  docx('.docx'),
  html('.html');

  const TextExportFormat(this.extension);
  final String extension;
}

/// Exports the text layer of a PDF to editable formats, entirely on the
/// device. Scanned pages have no text layer: run OCR on them first.
class TextExport {
  /// Text of every page (Arabic presentation forms folded back to letters).
  static Future<List<String>> extract(PdfInput input, {void Function(int, int)? onProgress}) async {
    final doc = await PdfRenderService.open(input);
    try {
      final pages = <String>[];
      for (var i = 0; i < doc.pages.length; i++) {
        final text = await doc.pages[i].loadStructuredText(ensureLoaded: true);
        pages.add(normalize(text.fullText));
        onProgress?.call(i + 1, doc.pages.length);
      }
      return pages;
    } finally {
      await doc.dispose();
    }
  }

  /// Folds Arabic presentation forms (FB50–FDFF, FE70–FEFF) to base letters,
  /// unifies line endings and trims trailing spaces.
  static String normalize(String s) {
    final b = StringBuffer();
    for (final c in s.runes) {
      final f = arabicPresentationForms[c];
      if (f != null) {
        b.write(f);
      } else if (c != 0x0D && c != 0xFEFF && c != 0x200E && c != 0x200F) {
        b.writeCharCode(c);
      }
    }
    return b.toString().split('\n').map((l) => l.trimRight()).join('\n').trim();
  }

  /// Paragraphs of one page: blank lines separate them.
  static List<String> paragraphs(String page) =>
      page.split(RegExp(r'\n\s*\n')).map((p) => p.trim()).where((p) => p.isNotEmpty).toList();

  static Uint8List build(TextExportFormat f, String title, List<String> pages) => switch (f) {
    TextExportFormat.txt => Uint8List.fromList(utf8.encode('${pages.join('\n\n')}\n')),
    TextExportFormat.html => Uint8List.fromList(utf8.encode(html(title, pages))),
    TextExportFormat.docx => docx(pages),
  };

  static String _esc(String s) =>
      s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

  static String html(String title, List<String> pages) {
    final rtl = mostlyArabic(pages.join(' '));
    final b = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="${rtl ? 'ar' : 'en'}" dir="${rtl ? 'rtl' : 'ltr'}">')
      ..writeln('<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
      ..writeln('<title>${_esc(title)}</title>')
      ..writeln(
        '<style>body{font-family:"Noto Naskh Arabic","Segoe UI",Tahoma,sans-serif;line-height:1.8;'
        'max-width:800px;margin:2em auto;padding:0 1em}section{page-break-after:always;margin-bottom:2em}'
        'hr{border:0;border-top:1px solid #ccc}</style>',
      )
      ..writeln('</head><body>');
    for (final (i, page) in pages.indexed) {
      b.writeln('<section>');
      for (final para in paragraphs(page)) {
        b.writeln('<p dir="auto">${_esc(para).replaceAll('\n', '<br>')}</p>');
      }
      b.writeln('</section>');
      if (i < pages.length - 1) b.writeln('<hr>');
    }
    b.writeln('</body></html>');
    return b.toString();
  }

  /// A minimal, valid Word document: one paragraph per text block, Arabic
  /// paragraphs marked right-to-left, a page break between PDF pages.
  static Uint8List docx(List<String> pages) {
    const w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
    String run(String text, bool rtl) {
      final parts = text.split('\n');
      final b = StringBuffer('<w:r>${rtl ? '<w:rPr><w:rtl/></w:rPr>' : ''}');
      for (final (i, t) in parts.indexed) {
        if (i > 0) b.write('<w:br/>');
        b.write('<w:t xml:space="preserve">${_esc(t)}</w:t>');
      }
      return '$b</w:r>';
    }

    final body = StringBuffer();
    for (final (i, page) in pages.indexed) {
      for (final para in paragraphs(page)) {
        final rtl = mostlyArabic(para);
        body.write('<w:p>${rtl ? '<w:pPr><w:bidi/></w:pPr>' : ''}${run(para, rtl)}</w:p>');
      }
      if (i < pages.length - 1) body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
    }
    final document =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="$w"><w:body>$body'
        '<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>';
    const styles =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:styles xmlns:w="$w"><w:docDefaults><w:rPrDefault><w:rPr>'
        '<w:rFonts w:ascii="Calibri" w:hAnsi="Calibri" w:cs="Arial"/><w:sz w:val="24"/><w:szCs w:val="26"/>'
        '</w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="160" w:line="300" w:lineRule="auto"/>'
        '</w:pPr></w:pPrDefault></w:docDefaults></w:styles>';
    const contentTypes =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '<Override PartName="/word/styles.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
        '</Types>';
    const rootRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" '
        'Target="word/document.xml"/></Relationships>';
    const docRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" '
        'Target="styles.xml"/></Relationships>';
    final archive = Archive();
    void add(String name, String text) => archive.addFile(ArchiveFile.bytes(name, utf8.encode(text)));
    add('[Content_Types].xml', contentTypes);
    add('_rels/.rels', rootRels);
    add('word/document.xml', document);
    add('word/styles.xml', styles);
    add('word/_rels/document.xml.rels', docRels);
    return ZipEncoder().encodeBytes(archive);
  }
}
