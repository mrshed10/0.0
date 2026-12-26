import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

import '../arabic/text_spec.dart';
import '../office/office_text.dart';
import '../office/ooxml.dart' show mostlyArabic;
import 'doc_model.dart';
import 'doc_render_service.dart';
import 'doc_text_tools.dart';
import 'page_decor.dart';

/// Formats the document creator can save to besides PDF.
enum DocExportFormat {
  docx('.docx', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'),
  txt('.txt', 'text/plain'),
  html('.html', 'text/html'),
  xlsx('.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
  pptx('.pptx', 'application/vnd.openxmlformats-officedocument.presentationml.presentation');

  const DocExportFormat(this.extension, this.mime);
  final String extension;
  final String mime;
}

/// Writes a [RichDoc] as Word, plain text, HTML, Excel (tables) or
/// PowerPoint (simple slides). Pure Dart, entirely on the device.
class DocExport {
  static Uint8List build(DocExportFormat f, RichDoc doc) => switch (f) {
    DocExportFormat.docx => docx(doc),
    DocExportFormat.txt => Uint8List.fromList(utf8.encode(txt(doc))),
    DocExportFormat.html => Uint8List.fromList(utf8.encode(html(doc))),
    DocExportFormat.xlsx => xlsx(doc),
    DocExportFormat.pptx => pptx(doc),
  };

  static bool _rtl(DocBlock b, RichDoc d) => DocRenderService.resolvedDir(b, d.setup) == TextDir.rtl;

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll(RegExp('[\u0000-\u0008\u000B\u000C\u000E-\u001F]'), '');

  static String _hex(int argb) => (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

  /// Splits a paragraph into table cells (" | ", tab or "|").
  static List<String> cells(String text) {
    if (text.contains(kCellSeparator.trim()) || text.contains('\t')) {
      return text.split(RegExp(r'\s*\|\s*|\t')).map((c) => c.trim()).toList();
    }
    return [text];
  }

  // ------------------------------------------------------------------ TXT

  static String txt(RichDoc doc) {
    final prefixes = DocRenderService.prefixes(doc);
    final marks = DocRenderService.noteMarks(doc);
    final b = StringBuffer();
    String text(DocBlock block) => [
      for (final r in block.runs)
        if (r.style.note == null) r.text else if (marks[r.style.note] != null) '[${marks[r.style.note]}]',
    ].join();
    for (final (i, block) in doc.blocks.indexed) {
      switch (block.type) {
        case BlockType.pageBreak:
          b.writeln();
        case BlockType.divider:
          b.writeln('────────────');
        case BlockType.image || BlockType.shape:
          break;
        case BlockType.table:
          for (final row in block.table?.rows ?? const <List<String>>[]) {
            b.writeln(row.map((c) => c.replaceAll('\n', ' ')).join('\t'));
          }
          b.writeln();
        case BlockType.toc:
          if (block.plainText.trim().isNotEmpty) b.writeln(block.plainText.trim());
          for (final e in DocText.toc(doc)) {
            b.writeln('${'  ' * (e.level - 1)}${e.text}');
          }
          b.writeln();
        default:
          final prefix = prefixes[i];
          b.writeln('${prefix == null ? '' : '$prefix '}${text(block)}');
          if (block.type.isHeading) b.writeln();
      }
    }
    if (marks.isNotEmpty) {
      b
        ..writeln()
        ..writeln('──────');
      for (final e in marks.entries) {
        b.writeln('[${e.value}] ${doc.notes[e.key] ?? ''}');
      }
    }
    return '${b.toString().trimRight()}\n';
  }

  // ----------------------------------------------------------------- HTML

  static String html(RichDoc doc) {
    final s = doc.setup;
    final b = StringBuffer()
      ..writeln('<!DOCTYPE html>')
      ..writeln('<html lang="${s.rtl ? 'ar' : 'en'}" dir="${s.rtl ? 'rtl' : 'ltr'}">')
      ..writeln('<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">')
      ..writeln('<title>${_esc(doc.title)}</title>')
      ..writeln(
        '<style>body{font-family:"Noto Naskh Arabic","Amiri","Segoe UI",Tahoma,sans-serif;font-size:${s.fontSize}pt;'
        'line-height:${s.lineHeight};max-width:800px;margin:2em auto;padding:0 1em}'
        'blockquote{border-inline-start:3px solid #B0BEC5;margin:0;padding-inline-start:1em;color:#455A64}'
        'img{max-width:100%}.pb{page-break-after:always;border:0;border-top:1px dashed #ccc}'
        '.clear{clear:both}table{border-collapse:collapse;width:100%;margin:.5em 0}td,th{padding:4px 6px;vertical-align:top}'
        'h1.title{font-size:2.2em}.toc{margin:1em 0}.toc a{text-decoration:none;color:inherit}.toc .l2{padding-inline-start:1.5em}'
        '.toc .l3{padding-inline-start:3em}.notes{font-size:.85em;border-top:1px solid #9E9E9E;margin-top:2em;padding-top:.5em}'
        '.box{padding:6px;margin:.5em 0}${s.headingColor == null ? '' : 'h1,h2,h3{color:#${_hex(s.headingColor!.toARGB32())}}'}'
        '${s.pageColor == null ? '' : 'body{background:#${_hex(s.pageColor!.toARGB32())}}'}</style>',
      )
      ..writeln('</head><body>');
    String? openList;
    void closeList() {
      if (openList != null) b.writeln('</$openList>');
      openList = null;
    }

    final marks = DocRenderService.noteMarks(doc);
    final hasToc = doc.blocks.any((b) => b.type == BlockType.toc);
    for (final block in doc.blocks) {
      final rtl = _rtl(block, doc);
      final dir = 'dir="${rtl ? 'rtl' : 'ltr'}"';
      final blockCss = [
        if (block.shade != null && block.type != BlockType.textBox) 'background:#${_hex(block.shade!.toARGB32())}',
        if (block.boxBorder != null && block.type != BlockType.textBox)
          'border:1px solid #${_hex(block.boxBorder!.toARGB32())};padding:4px',
        if (block.lineHeight != null) 'line-height:${block.lineHeight}',
        if (block.spaceBefore != null) 'margin-top:${block.spaceBefore}pt',
        if (block.spaceAfter != null) 'margin-bottom:${block.spaceAfter}pt',
      ];
      final align = switch (block.align) {
        BlockAlign.center => 'center',
        BlockAlign.end => 'end',
        BlockAlign.justify => 'justify',
        BlockAlign.start => 'start',
      };
      final css = [if (block.align != BlockAlign.start) 'text-align:$align', ...blockCss];
      final style = css.isEmpty ? '' : ' style="${css.join(';')}"';
      final listTag = switch (block.type) {
        BlockType.bullet => 'ul',
        BlockType.numbered => 'ol',
        _ => null,
      };
      if (listTag != openList) closeList();
      // A floating picture stops at the next non-text block.
      if (!block.type.isText) b.writeln('<div class="clear"></div>');
      switch (block.type) {
        case BlockType.pageBreak:
          b.writeln('<hr class="pb">');
        case BlockType.divider:
          b.writeln('<hr>');
        case BlockType.table:
          final t = block.table;
          if (t == null) continue;
          final bc = '#${_hex(t.borderColor.toARGB32())}';
          b.writeln('<table $dir>');
          for (final (ri, row) in t.rows.indexed) {
            final head = t.header && ri == 0;
            final tag = head ? 'th' : 'td';
            final bg = head ? 'background:#${_hex(t.headerShade.toARGB32())};' : '';
            b.writeln(
              '<tr>${[for (final c in row) '<$tag style="${bg}border:1px solid $bc;text-align:start" dir="auto">${_esc(c).replaceAll('\n', '<br>')}</$tag>'].join()}</tr>',
            );
          }
          b.writeln('</table>');
        case BlockType.shape:
          final sh = block.shape ?? ShapeData();
          final w = (s.contentWidth * block.imageWidth.clamp(0.05, 1.0)).round();
          final h = sh.isLine ? 12 : sh.height.round();
          final fill = sh.fill == null || sh.isLine ? 'none' : '#${_hex(sh.fill!.toARGB32())}';
          final st = 'fill="$fill" stroke="#${_hex(sh.stroke.toARGB32())}" stroke-width="${sh.strokeWidth}"';
          String pts(List<(double, double)> p) =>
              [for (final (x, y) in p) '${(x * w).toStringAsFixed(1)},${(y * h).toStringAsFixed(1)}'].join(' ');
          final shape = switch (sh.kind) {
            DocShapeKind.rectangle => '<rect x="1" y="1" width="${w - 2}" height="${h - 2}" $st/>',
            DocShapeKind.rounded =>
              '<rect x="1" y="1" width="${w - 2}" height="${h - 2}" rx="${(math.min(w, h) * 0.18).round()}" $st/>',
            DocShapeKind.ellipse => '<ellipse cx="${w / 2}" cy="${h / 2}" rx="${w / 2 - 1}" ry="${h / 2 - 1}" $st/>',
            DocShapeKind.triangle => '<polygon points="${pts([(0.5, 0), (1, 1), (0, 1)])}" $st/>',
            DocShapeKind.diamond => '<polygon points="${pts([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)])}" $st/>',
            DocShapeKind.star =>
              '<polygon points="${pts([for (var k = 0; k < 10; k++) (0.5 + 0.5 * (k.isEven ? 1 : 0.42) * math.cos((-90 + k * 36) * math.pi / 180), 0.5 + 0.5 * (k.isEven ? 1 : 0.42) * math.sin((-90 + k * 36) * math.pi / 180))])}" $st/>',
            DocShapeKind.line || DocShapeKind.arrow => '<line x1="0" y1="${h / 2}" x2="$w" y2="${h / 2}" $st/>',
          };
          final margin = switch (block.align) {
            BlockAlign.center => 'auto',
            BlockAlign.end => rtl ? '0 auto 0 0' : '0 0 0 auto',
            _ => rtl ? '0 0 0 auto' : '0 auto 0 0',
          };
          b.writeln(
            '<svg width="$w" height="$h" viewBox="0 0 $w $h" style="display:block;margin:$margin;max-width:100%">$shape</svg>',
          );
        case BlockType.toc:
          b.writeln('<nav class="toc" $dir>');
          if (block.plainText.trim().isNotEmpty) b.writeln('<h2>${_esc(block.plainText.trim())}</h2>');
          for (final e in DocText.toc(doc)) {
            b.writeln('<div class="l${e.level}"><a href="#h-${e.blockId}">${_esc(e.text)}</a></div>');
          }
          b.writeln('</nav>');
        case BlockType.image:
          final path = block.imagePath;
          if (path == null || !File(path).existsSync()) continue;
          final bytes = File(path).readAsBytesSync();
          final mime = switch (p.extension(path).toLowerCase()) {
            '.png' => 'image/png',
            '.gif' => 'image/gif',
            '.webp' => 'image/webp',
            _ => 'image/jpeg',
          };
          final width = '${(block.imageWidth * 100).round()}%';
          final css = switch (block.wrap) {
            ImageWrap.textRight => 'float:left;margin:0 1em .5em 0;width:$width',
            ImageWrap.textLeft => 'float:right;margin:0 0 .5em 1em;width:$width',
            ImageWrap.none =>
              'display:block;width:$width;margin:.5em ${switch (block.align) {
                BlockAlign.center => 'auto',
                BlockAlign.end => rtl ? '0 0 auto' : 'auto 0 0',
                _ => rtl ? 'auto 0 0' : '0 0 auto',
              }}',
          };
          b.writeln('<img src="data:$mime;base64,${base64Encode(bytes)}" style="$css" alt="">');
        default:
          final inner = _htmlRuns(block, marks);
          if (block.type == BlockType.textBox) {
            final w = '${(block.imageWidth * 100).round()}%';
            final pos = switch (block.wrap) {
              ImageWrap.textRight => 'float:left;margin:0 1em .5em 0;',
              ImageWrap.textLeft => 'float:right;margin:0 0 .5em 1em;',
              ImageWrap.none => block.align == BlockAlign.center ? 'margin:.5em auto;' : '',
            };
            final boxCss = [
              'width:$w',
              if (block.shade != null) 'background:#${_hex(block.shade!.toARGB32())}',
              if (block.boxBorder != null) 'border:1px solid #${_hex(block.boxBorder!.toARGB32())}',
            ].join(';');
            b.writeln('<div class="box" $dir style="$pos$boxCss"><p$style>${inner.isEmpty ? '<br>' : inner}</p></div>');
            continue;
          }
          if (listTag != null) {
            if (openList == null) {
              b.writeln('<$listTag $dir>');
              openList = listTag;
            }
            b.writeln('<li$style>$inner</li>');
            continue;
          }
          final tag = switch (block.type) {
            BlockType.title => 'h1',
            BlockType.heading1 => 'h1',
            BlockType.heading2 => 'h2',
            BlockType.heading3 => 'h3',
            BlockType.quote => 'blockquote',
            _ => 'p',
          };
          final id = hasToc && block.type.outlineLevel > 0 ? ' id="h-${block.id}"' : '';
          final cls = block.type == BlockType.title ? ' class="title"' : '';
          b.writeln('<$tag$id$cls $dir$style>${inner.isEmpty ? '<br>' : inner}</$tag>');
      }
    }
    closeList();
    if (marks.isNotEmpty) {
      b.writeln('<section class="notes">');
      for (final e in marks.entries) {
        b.writeln('<p id="fn-${e.key}" dir="auto"><sup>${e.value}</sup> ${_esc(doc.notes[e.key] ?? '')}</p>');
      }
      b.writeln('</section>');
    }
    b.writeln('</body></html>');
    return b.toString();
  }

  static String _htmlRuns(DocBlock block, [Map<String, String> marks = const {}]) {
    final b = StringBuffer();
    for (final r in block.runs) {
      if (r.text.isEmpty) continue;
      if (r.style.note != null) {
        final m = marks[r.style.note];
        if (m != null) b.write('<sup><a href="#fn-${r.style.note}">$m</a></sup>');
        continue;
      }
      var t = _esc(r.text).replaceAll('\n', '<br>');
      final st = r.style;
      final css = [
        if (st.color != null) 'color:#${_hex(st.color!.toARGB32())}',
        if (st.highlight != null) 'background:#${_hex(st.highlight!.toARGB32())}',
        if (st.size != null) 'font-size:${st.size}pt',
      ];
      if (st.bold) t = '<b>$t</b>';
      if (st.italic) t = '<i>$t</i>';
      if (st.underline) t = '<u>$t</u>';
      if (st.strike) t = '<s>$t</s>';
      if (st.script == TextScript.sup) t = '<sup>$t</sup>';
      if (st.script == TextScript.sub) t = '<sub>$t</sub>';
      if (css.isNotEmpty) t = '<span style="${css.join(';')}">$t</span>';
      final href = st.link == null ? null : DocRenderService.normalizeLink(st.link!);
      if (href != null) t = '<a href="${_esc(href)}">$t</a>';
      b.write(t);
    }
    return b.toString();
  }

  // ----------------------------------------------------------------- DOCX

  static const _w = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  static const _r = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  static const _emu = 12700;

  static Uint8List docx(RichDoc doc) {
    final s = doc.setup;
    final media = <String, Uint8List>{};
    final rels = <String>[];
    final body = StringBuffer();
    var drawingId = 1;
    var hasBullets = false, hasNumbers = false;
    var numberedRun = 0; // restart numbering for each list
    var numInstances = 0;
    final numInstanceFormat = <int>[]; // 1 = bullet, 2 = decimal

    final marks = DocRenderService.noteMarks(doc);
    final noteIds = {for (final (i, id) in marks.keys.indexed) id: i + 1};
    final links = <String, String>{};
    String? linkId(String url) {
      final target = DocRenderService.normalizeLink(url);
      if (target == null) return null;
      return links.putIfAbsent(target, () => 'rIdLink${links.length + 1}');
    }

    String pPr(DocBlock block, {String? style, String extra = ''}) {
      final rtl = _rtl(block, doc);
      final jc = switch (block.align) {
        BlockAlign.center => 'center',
        BlockAlign.justify => 'both',
        BlockAlign.end => 'end',
        BlockAlign.start => 'start',
      };
      final spacing = [
        if (block.spaceBefore != null) 'w:before="${(block.spaceBefore! * 20).round()}"',
        if (block.spaceAfter != null) 'w:after="${(block.spaceAfter! * 20).round()}"',
        if (block.lineHeight != null) 'w:line="${(block.lineHeight! * 240).round()}" w:lineRule="auto"',
      ];
      final border = block.boxBorder == null || block.type == BlockType.textBox
          ? ''
          : '<w:pBdr>${[
              for (final side in ['top', 'left', 'bottom', 'right']) '<w:$side w:val="single" w:sz="6" w:space="4" w:color="${_hex(block.boxBorder!.toARGB32())}"/>',
            ].join()}</w:pBdr>';
      final shade = block.shade == null || block.type == BlockType.textBox
          ? ''
          : '<w:shd w:val="clear" w:color="auto" w:fill="${_hex(block.shade!.toARGB32())}"/>';
      // In a <w:bidi/> paragraph Word (and LibreOffice after it) read
      // "left" as the start and "right" as the end. Start is the default,
      // so it is left out; "right" is the end in either direction.
      final align = switch (jc) {
        'start' => '',
        'end' => '<w:jc w:val="right"/>',
        _ => '<w:jc w:val="$jc"/>',
      };
      return '<w:pPr>${style == null ? '' : '<w:pStyle w:val="$style"/>'}$extra$border$shade${rtl ? '<w:bidi/>' : ''}'
          '${spacing.isEmpty ? '' : '<w:spacing ${spacing.join(' ')}/>'}'
          '$align</w:pPr>';
    }

    String runs(DocBlock block) {
      final rtl = _rtl(block, doc);
      final out = StringBuffer();
      String? openLink;
      void closeLink() {
        if (openLink != null) out.write('</w:hyperlink>');
        openLink = null;
      }

      for (final r in block.runs) {
        if (r.text.isEmpty) continue;
        final st = r.style;
        if (st.note != null) {
          closeLink();
          final n = noteIds[st.note];
          if (n == null) continue;
          out.write(
            '<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/><w:vertAlign w:val="superscript"/></w:rPr>'
            '<w:footnoteReference w:id="$n"/></w:r>',
          );
          continue;
        }
        final link = st.link == null ? null : linkId(st.link!);
        if (link != openLink) {
          closeLink();
          if (link != null) {
            out.write('<w:hyperlink r:id="$link" w:history="1">');
            openLink = link;
          }
        }
        final rPr = StringBuffer()
          ..write(st.bold ? '<w:b/><w:bCs/>' : '')
          ..write(st.italic ? '<w:i/><w:iCs/>' : '')
          ..write(st.strike ? '<w:strike/>' : '')
          ..write(st.color != null ? '<w:color w:val="${_hex(st.color!.toARGB32())}"/>' : '')
          ..write(
            st.size != null
                ? '<w:sz w:val="${(st.size! * 2).round()}"/><w:szCs w:val="${(st.size! * 2).round()}"/>'
                : '',
          )
          ..write(st.underline || link != null ? '<w:u w:val="single"/>' : '')
          ..write(link != null && st.color == null ? '<w:color w:val="1565C0"/>' : '')
          ..write(
            st.highlight != null
                ? '<w:shd w:val="clear" w:color="auto" w:fill="${_hex(st.highlight!.toARGB32())}"/>'
                : '',
          )
          ..write(switch (st.script) {
            TextScript.sup => '<w:vertAlign w:val="superscript"/>',
            TextScript.sub => '<w:vertAlign w:val="subscript"/>',
            TextScript.normal => '',
          })
          ..write(rtl ? '<w:rtl/>' : '');
        out.write('<w:r>${rPr.isEmpty ? '' : '<w:rPr>$rPr</w:rPr>'}');
        for (final (i, line) in r.text.split('\n').indexed) {
          if (i > 0) out.write('<w:br/>');
          out.write('<w:t xml:space="preserve">${_esc(line)}</w:t>');
        }
        out.write('</w:r>');
      }
      closeLink();
      return out.toString();
    }

    String tableXml(
      List<List<String>> rows, {
      required bool rtl,
      bool header = false,
      Color? border,
      Color? headShade,
    }) {
      final cols = rows.fold(1, (m, r) => math.max(m, r.length));
      final w = (s.contentWidth * 20).round();
      final colW = w ~/ cols;
      final bc = _hex((border ?? const Color(0xFF90A4AE)).toARGB32());
      final b = StringBuffer(
        '<w:tbl><w:tblPr><w:tblW w:w="$w" w:type="dxa"/>${rtl ? '<w:bidiVisual/>' : ''}<w:tblBorders>'
        '${[
          for (final side in ['top', 'left', 'bottom', 'right', 'insideH', 'insideV']) '<w:$side w:val="single" w:sz="4" w:space="0" w:color="$bc"/>',
        ].join()}'
        '</w:tblBorders><w:tblLayout w:type="fixed"/><w:tblCellMar><w:left w:w="80" w:type="dxa"/><w:right w:w="80" w:type="dxa"/></w:tblCellMar></w:tblPr>'
        '<w:tblGrid>${'<w:gridCol w:w="$colW"/>' * cols}</w:tblGrid>',
      );
      for (final (ri, row) in rows.indexed) {
        final head = header && ri == 0;
        b.write('<w:tr>${head ? '<w:trPr><w:tblHeader/></w:trPr>' : ''}');
        for (var ci = 0; ci < cols; ci++) {
          final t = ci < row.length ? row[ci] : '';
          final cellRtl = mostlyArabic(t) || (t.trim().isEmpty && rtl);
          b.write(
            '<w:tc><w:tcPr><w:tcW w:w="$colW" w:type="dxa"/>'
            '${head && headShade != null ? '<w:shd w:val="clear" w:color="auto" w:fill="${_hex(headShade.toARGB32())}"/>' : ''}</w:tcPr>',
          );
          for (final line in t.split('\n')) {
            b.write(
              '<w:p><w:pPr>${cellRtl ? '<w:bidi/>' : ''}<w:spacing w:after="0"/></w:pPr>'
              '<w:r><w:rPr>${head ? '<w:b/><w:bCs/>' : ''}${cellRtl ? '<w:rtl/>' : ''}</w:rPr><w:t xml:space="preserve">${_esc(line)}</w:t></w:r></w:p>',
            );
          }
          b.write('</w:tc>');
        }
        b.write('</w:tr>');
      }
      b.write('</w:tbl><w:p><w:pPr><w:spacing w:after="0"/></w:pPr></w:p>');
      return b.toString();
    }

    for (final block in doc.blocks) {
      switch (block.type) {
        case BlockType.pageBreak:
          body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
        case BlockType.divider:
          body.write(
            '<w:p><w:pPr><w:pBdr><w:bottom w:val="single" w:sz="6" w:space="1" w:color="B0BEC5"/></w:pBdr></w:pPr></w:p>',
          );
        case BlockType.image:
          final path = block.imagePath;
          if (path == null || !File(path).existsSync()) continue;
          final bytes = File(path).readAsBytesSync();
          final size = _imageSize(bytes);
          if (size == null) continue;
          final ext = p.extension(path).toLowerCase() == '.png' ? 'png' : 'jpeg';
          final name = 'image${media.length + 1}.${ext == 'png' ? 'png' : 'jpg'}';
          media[name] =
              ext == 'png' || p.extension(path).toLowerCase() == '.jpg' || p.extension(path).toLowerCase() == '.jpeg'
              ? bytes
              : Uint8List.fromList(img.encodeJpg(img.decodeImage(bytes)!, quality: 90));
          final rid = 'rIdImg${media.length}';
          rels.add('<Relationship Id="$rid" Type="$_r/image" Target="media/$name"/>');
          final wPt = s.contentWidth * block.imageWidth.clamp(0.1, 1.0);
          final hPt = wPt * size.$2 / size.$1;
          final cx = (wPt * _emu).round(), cy = (hPt * _emu).round();
          final id = drawingId++;
          final graphic =
              '<a:graphic xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
              '<a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
              '<pic:pic xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
              '<pic:nvPicPr><pic:cNvPr id="$id" name="$name"/><pic:cNvPicPr/></pic:nvPicPr>'
              '<pic:blipFill><a:blip r:embed="$rid"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
              '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
              '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>';
          if (block.wrap == ImageWrap.none) {
            body.write(
              '<w:p>${pPr(block)}<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
              '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$id" name="Picture $id"/>$graphic</wp:inline></w:drawing></w:r></w:p>',
            );
          } else {
            // Floating picture with square text wrapping, anchored to the
            // next paragraph.
            final side = block.wrap == ImageWrap.textRight ? 'left' : 'right';
            body.write(
              '<w:p><w:r><w:drawing><wp:anchor distT="0" distB="57150" distL="114300" distR="114300" simplePos="0" '
              'relativeHeight="$id" behindDoc="0" locked="0" layoutInCell="1" allowOverlap="1">'
              '<wp:simplePos x="0" y="0"/><wp:positionH relativeFrom="margin"><wp:align>$side</wp:align></wp:positionH>'
              '<wp:positionV relativeFrom="paragraph"><wp:posOffset>0</wp:posOffset></wp:positionV>'
              '<wp:extent cx="$cx" cy="$cy"/><wp:wrapSquare wrapText="bothSides"/>'
              '<wp:docPr id="$id" name="Picture $id"/>$graphic</wp:anchor></w:drawing></w:r></w:p>',
            );
          }
        case BlockType.table:
          final t = block.table;
          if (t == null) continue;
          body.write(
            tableXml(t.rows, rtl: _rtl(block, doc), header: t.header, border: t.borderColor, headShade: t.headerShade),
          );
        case BlockType.textBox:
          // A one-cell framed table: Word keeps it with the text flow.
          final rtl = _rtl(block, doc);
          final w = (s.contentWidth * block.imageWidth.clamp(0.15, 1.0) * 20).round();
          final bc = block.boxBorder == null ? 'nil' : 'single';
          final color = _hex((block.boxBorder ?? const Color(0xFF000000)).toARGB32());
          final jc = switch (block.wrap) {
            ImageWrap.textRight => 'left',
            ImageWrap.textLeft => 'right',
            ImageWrap.none => switch (block.align) {
              BlockAlign.center => 'center',
              BlockAlign.end => rtl ? 'left' : 'right',
              _ => rtl ? 'right' : 'left',
            },
          };
          body.write(
            '<w:tbl><w:tblPr><w:tblW w:w="$w" w:type="dxa"/><w:jc w:val="$jc"/>${rtl ? '<w:bidiVisual/>' : ''}<w:tblBorders>'
            '${[
              for (final side in ['top', 'left', 'bottom', 'right']) '<w:$side w:val="$bc" w:sz="6" w:space="0" w:color="$color"/>',
            ].join()}'
            '</w:tblBorders><w:tblCellMar><w:top w:w="100" w:type="dxa"/><w:left w:w="120" w:type="dxa"/>'
            '<w:bottom w:w="100" w:type="dxa"/><w:right w:w="120" w:type="dxa"/></w:tblCellMar></w:tblPr>'
            '<w:tblGrid><w:gridCol w:w="$w"/></w:tblGrid><w:tr><w:tc><w:tcPr><w:tcW w:w="$w" w:type="dxa"/>'
            '${block.shade == null ? '' : '<w:shd w:val="clear" w:color="auto" w:fill="${_hex(block.shade!.toARGB32())}"/>'}</w:tcPr>'
            '<w:p>${pPr(block)}${runs(block)}</w:p></w:tc></w:tr></w:tbl><w:p><w:pPr><w:spacing w:after="0"/></w:pPr></w:p>',
          );
        case BlockType.shape:
          final sh = block.shape ?? ShapeData();
          final rtl = _rtl(block, doc);
          final wPt = s.contentWidth * block.imageWidth.clamp(0.05, 1.0);
          final hPt = sh.isLine ? 1.0 : sh.height;
          final fill = sh.fill == null || sh.isLine ? 'filled="f"' : 'fillcolor="#${_hex(sh.fill!.toARGB32())}"';
          final stroke = 'strokecolor="#${_hex(sh.stroke.toARGB32())}" strokeweight="${sh.strokeWidth}pt"';
          final style = 'width:${wPt.toStringAsFixed(1)}pt;height:${hPt.toStringAsFixed(1)}pt';
          String poly(List<(double, double)> pts) =>
              '<v:polyline points="${[
                for (final (x, y) in [...pts, pts.first]) '${(x * wPt).toStringAsFixed(1)}pt,${(y * hPt).toStringAsFixed(1)}pt',
              ].join(' ')}" '
              'style="$style" $fill $stroke/>';
          final shape = switch (sh.kind) {
            DocShapeKind.rectangle => '<v:rect style="$style" $fill $stroke/>',
            DocShapeKind.rounded => '<v:roundrect arcsize="18%" style="$style" $fill $stroke/>',
            DocShapeKind.ellipse => '<v:oval style="$style" $fill $stroke/>',
            DocShapeKind.triangle => poly([(0.5, 0), (1, 1), (0, 1)]),
            DocShapeKind.diamond => poly([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)]),
            DocShapeKind.star => poly([
              for (var k = 0; k < 10; k++)
                (
                  0.5 + 0.5 * (k.isEven ? 1 : 0.42) * math.cos((-90 + k * 36) * math.pi / 180),
                  0.5 + 0.5 * (k.isEven ? 1 : 0.42) * math.sin((-90 + k * 36) * math.pi / 180),
                ),
            ]),
            DocShapeKind.line || DocShapeKind.arrow =>
              '<v:line from="${rtl ? '${wPt.toStringAsFixed(1)}pt' : '0'},0" to="${rtl ? '0' : '${wPt.toStringAsFixed(1)}pt'},0" $stroke>'
                  '${sh.kind == DocShapeKind.arrow ? '<v:stroke endarrow="block"/>' : ''}</v:line>',
          };
          body.write('<w:p>${pPr(block)}<w:r><w:pict>$shape</w:pict></w:r></w:p>');
        case BlockType.toc:
          final rtl = _rtl(block, doc);
          final title = block.plainText.trim();
          if (title.isNotEmpty) {
            body.write(
              '<w:p><w:pPr><w:pStyle w:val="TOCHeading"/>${rtl ? '<w:bidi/>' : ''}</w:pPr>'
              '<w:r><w:rPr>${rtl ? '<w:rtl/>' : ''}</w:rPr><w:t xml:space="preserve">${_esc(title)}</w:t></w:r></w:p>',
            );
          }
          // A TOC field Word refreshes when the file opens; the entries are
          // written already so other readers see them too.
          final entries = DocText.toc(doc);
          body.write(
            '<w:p><w:pPr>${rtl ? '<w:bidi/>' : ''}</w:pPr><w:r><w:fldChar w:fldCharType="begin" w:dirty="true"/></w:r>'
            '<w:r><w:instrText xml:space="preserve"> TOC \\o "1-3" \\h \\z \\u </w:instrText></w:r>'
            '<w:r><w:fldChar w:fldCharType="separate"/></w:r></w:p>',
          );
          for (final e in entries) {
            final eRtl = mostlyArabic(e.text) || rtl;
            body.write(
              '<w:p><w:pPr><w:pStyle w:val="TOC${e.level}"/>${eRtl ? '<w:bidi/>' : ''}</w:pPr>'
              '<w:r><w:rPr>${eRtl ? '<w:rtl/>' : ''}</w:rPr><w:t xml:space="preserve">${_esc(e.text)}</w:t></w:r></w:p>',
            );
          }
          body.write('<w:p><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>');
        case BlockType.bullet || BlockType.numbered:
          final bullet = block.type == BlockType.bullet;
          if (bullet) {
            hasBullets = true;
          } else {
            hasNumbers = true;
          }
          // One numbering instance per run of list items.
          final fmt = bullet ? 1 : 2;
          if (numberedRun == 0 || numInstanceFormat.last != fmt) {
            numInstances++;
            numInstanceFormat.add(fmt);
          }
          numberedRun = numInstances;
          body.write(
            '<w:p>${pPr(block, style: 'ListParagraph', extra: '<w:numPr><w:ilvl w:val="0"/><w:numId w:val="$numInstances"/></w:numPr>')}'
            '${runs(block)}</w:p>',
          );
          continue;
        default:
          final style = switch (block.type) {
            BlockType.title => 'Title',
            BlockType.heading1 => 'Heading1',
            BlockType.heading2 => 'Heading2',
            BlockType.heading3 => 'Heading3',
            BlockType.quote => 'Quote',
            _ => null,
          };
          body.write('<w:p>${pPr(block, style: style)}${runs(block)}</w:p>');
      }
      numberedRun = 0;
    }

    final page = s.pageSize;
    int tw(double pt) => (pt * 20).round();
    // Header and footer: {page} and {pages} become PAGE / NUMPAGES fields.
    final slots = PageDecor.slots(s);
    String band(bool top) {
      final b = StringBuffer();
      final size = (PageDecor.size(s) * 2).round();
      final color = _hex(s.decorColor.toARGB32());
      for (final slot in slots.where((x) => x.top == top)) {
        // Sides on the page; in a right-to-left paragraph "left" and
        // "right" swap (see pPr).
        final jc = switch (slot.side) {
          SlotSide.left => slot.rtl ? 'right' : 'left',
          SlotSide.center => 'center',
          SlotSide.right => slot.rtl ? 'left' : 'right',
        };
        final rPr =
            '<w:rPr><w:color w:val="$color"/><w:sz w:val="$size"/><w:szCs w:val="$size"/>${slot.rtl ? '<w:rtl/>' : ''}</w:rPr>';
        b.write('<w:p><w:pPr>${slot.rtl ? '<w:bidi/>' : ''}<w:spacing w:after="0"/><w:jc w:val="$jc"/></w:pPr>');
        for (final part in slot.text.split(RegExp(r'(?=\{pages?\})|(?<=\{pages?\})'))) {
          if (part == '{page}' || part == '{pages}') {
            final f = part == '{page}' ? 'PAGE' : 'NUMPAGES';
            b.write(
              '<w:r>$rPr<w:fldChar w:fldCharType="begin"/></w:r><w:r>$rPr<w:instrText xml:space="preserve"> $f </w:instrText></w:r>'
              '<w:r>$rPr<w:fldChar w:fldCharType="separate"/></w:r><w:r>$rPr<w:t>1</w:t></w:r><w:r>$rPr<w:fldChar w:fldCharType="end"/></w:r>',
            );
          } else if (part.isNotEmpty) {
            b.write('<w:r>$rPr<w:t xml:space="preserve">${_esc(part)}</w:t></w:r>');
          }
        }
        b.write('</w:p>');
      }
      final tag = top ? 'hdr' : 'ftr';
      return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:$tag xmlns:w="$_w" xmlns:r="$_r">'
          '${b.isEmpty ? '<w:p/>' : b}</w:$tag>';
    }

    final hasHeader = slots.any((x) => x.top), hasFooter = slots.any((x) => !x.top);
    final border = !s.hasBorder
        ? ''
        : () {
            final val = switch (s.borderStyle) {
              PageBorderStyle.double => 'double',
              PageBorderStyle.dashed => 'dashed',
              _ => 'single',
            };
            final sz = (s.borderWidth * 8).round().clamp(2, 96);
            final space = (s.borderInsetMm * PageSetup.mm).round().clamp(0, 31);
            final color = _hex(s.borderColor.toARGB32());
            return '<w:pgBorders w:offsetFrom="page">${[
              for (final side in ['top', 'left', 'bottom', 'right']) '<w:$side w:val="$val" w:sz="$sz" w:space="$space" w:color="$color"/>',
            ].join()}</w:pgBorders>';
          }();
    body.write(
      '<w:sectPr>${hasHeader ? '<w:headerReference w:type="default" r:id="rIdHeader"/>' : ''}'
      '${hasFooter ? '<w:footerReference w:type="default" r:id="rIdFooter"/>' : ''}'
      '${(hasHeader || hasFooter) && s.skipFirstPage ? '${hasHeader ? '<w:headerReference w:type="first" r:id="rIdHeaderEmpty"/>' : ''}${hasFooter ? '<w:footerReference w:type="first" r:id="rIdFooterEmpty"/>' : ''}' : ''}'
      '<w:pgSz w:w="${tw(page.width)}" w:h="${tw(page.height)}"${s.landscape ? ' w:orient="landscape"' : ''}/>'
      '<w:pgMar w:top="${tw(s.marginTop)}" w:right="${tw(s.marginSide)}" w:bottom="${tw(s.marginBottom)}" '
      'w:left="${tw(s.marginSide)}" w:header="${tw(s.marginTop * 0.4)}" w:footer="${tw(s.marginBottom * 0.4)}" w:gutter="0"/>'
      '$border${(hasHeader || hasFooter) && s.skipFirstPage ? '<w:titlePg/>' : ''}'
      '${s.rtl ? '<w:bidi/>' : ''}</w:sectPr>',
    );

    final document =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="$_w" xmlns:r="$_r" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:v="urn:schemas-microsoft-com:vml" xmlns:o="urn:schemas-microsoft-com:office:office">'
        '${s.pageColor == null ? '' : '<w:background w:color="${_hex(s.pageColor!.toARGB32())}"/>'}'
        '<w:body>$body</w:body></w:document>';

    // Footnotes (ids 0 and 1 are Word's separators).
    final footnotes = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:footnotes xmlns:w="$_w" xmlns:r="$_r">'
      '<w:footnote w:type="separator" w:id="-1"><w:p><w:pPr><w:spacing w:after="0"/></w:pPr><w:r><w:separator/></w:r></w:p></w:footnote>'
      '<w:footnote w:type="continuationSeparator" w:id="0"><w:p><w:pPr><w:spacing w:after="0"/></w:pPr><w:r><w:continuationSeparator/></w:r></w:p></w:footnote>',
    );
    for (final e in noteIds.entries) {
      final t = doc.notes[e.key] ?? '';
      final rtl = mostlyArabic(t) || (t.trim().isEmpty && s.rtl);
      footnotes.write(
        '<w:footnote w:id="${e.value}"><w:p><w:pPr><w:pStyle w:val="FootnoteText"/>${rtl ? '<w:bidi/>' : ''}</w:pPr>'
        '<w:r><w:rPr><w:rStyle w:val="FootnoteReference"/><w:vertAlign w:val="superscript"/></w:rPr><w:footnoteRef/></w:r>'
        '<w:r><w:rPr>${rtl ? '<w:rtl/>' : ''}</w:rPr><w:t xml:space="preserve"> ${_esc(t)}</w:t></w:r></w:p></w:footnote>',
      );
    }
    footnotes.write('</w:footnotes>');
    final hasNotes = noteIds.isNotEmpty;

    final numbering = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:numbering xmlns:w="$_w">'
      '<w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="1"/><w:numFmt w:val="bullet"/>'
      '<w:lvlText w:val="•"/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>'
      '<w:abstractNum w:abstractNumId="2"><w:lvl w:ilvl="0"><w:start w:val="1"/>'
      '<w:numFmt w:val="${s.rtl && s.arabicDigits ? 'arabicAbjad' : 'decimal'}"/>'
      '<w:lvlText w:val="%1."/><w:lvlJc w:val="left"/><w:pPr><w:ind w:left="720" w:hanging="360"/></w:pPr></w:lvl></w:abstractNum>',
    );
    // arabicAbjad is letters; Arabic-Indic digits are "hindiNumbers".
    final numbered = numbering.toString().replaceAll('arabicAbjad', 'hindiNumbers');
    final numbers = StringBuffer(numbered);
    for (final (i, fmt) in numInstanceFormat.indexed) {
      numbers.write('<w:num w:numId="${i + 1}"><w:abstractNumId w:val="$fmt"/></w:num>');
    }
    numbers.write('</w:numbering>');
    final useNumbering = hasBullets || hasNumbers;

    final font = s.rtl ? 'Arial' : 'Calibri';
    final headColor = s.headingColor == null ? '' : '<w:color w:val="${_hex(s.headingColor!.toARGB32())}"/>';
    int hs(double factor) => (s.fontSize * factor * 2).round();
    String heading(String id, String name, double factor) =>
        '<w:style w:type="paragraph" w:styleId="$id"><w:name w:val="$name"/><w:basedOn w:val="Normal"/>'
        '<w:next w:val="Normal"/><w:uiPriority w:val="9"/><w:qFormat/><w:pPr><w:keepNext/><w:spacing w:before="240" w:after="120"/>'
        '<w:outlineLvl w:val="${int.parse(id.substring(7)) - 1}"/></w:pPr><w:rPr><w:b/><w:bCs/>$headColor'
        '<w:sz w:val="${hs(factor)}"/><w:szCs w:val="${hs(factor)}"/></w:rPr></w:style>';
    final styles =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:styles xmlns:w="$_w">'
        '<w:docDefaults><w:rPrDefault><w:rPr><w:rFonts w:ascii="$font" w:hAnsi="$font" w:cs="Arial"/>'
        '<w:sz w:val="${hs(1)}"/><w:szCs w:val="${hs(1)}"/><w:lang w:val="${s.rtl ? 'ar-SA' : 'en-US'}" w:bidi="ar-SA"/>'
        '</w:rPr></w:rPrDefault><w:pPrDefault><w:pPr><w:spacing w:after="120" w:line="${(s.lineHeight * 240).round()}" '
        'w:lineRule="auto"/></w:pPr></w:pPrDefault></w:docDefaults>'
        '<w:style w:type="paragraph" w:default="1" w:styleId="Normal"><w:name w:val="Normal"/><w:qFormat/></w:style>'
        '${heading('Heading1', 'heading 1', 2)}${heading('Heading2', 'heading 2', 1.6)}${heading('Heading3', 'heading 3', 1.3)}'
        '<w:style w:type="paragraph" w:styleId="Quote"><w:name w:val="Quote"/><w:basedOn w:val="Normal"/><w:qFormat/>'
        '<w:pPr><w:ind w:left="720" w:right="720"/></w:pPr><w:rPr><w:i/><w:iCs/><w:color w:val="455A64"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="ListParagraph"><w:name w:val="List Paragraph"/><w:basedOn w:val="Normal"/>'
        '<w:qFormat/><w:pPr><w:spacing w:after="40"/><w:contextualSpacing/></w:pPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="Title"><w:name w:val="Title"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/>'
        '<w:qFormat/><w:pPr><w:spacing w:after="240"/></w:pPr><w:rPr><w:b/><w:bCs/>$headColor<w:sz w:val="${hs(2.6)}"/>'
        '<w:szCs w:val="${hs(2.6)}"/></w:rPr></w:style>'
        '<w:style w:type="paragraph" w:styleId="TOCHeading"><w:name w:val="TOC Heading"/><w:basedOn w:val="Normal"/>'
        '<w:next w:val="Normal"/><w:pPr><w:spacing w:after="120"/></w:pPr><w:rPr><w:b/><w:bCs/>$headColor<w:sz w:val="${hs(1.6)}"/>'
        '<w:szCs w:val="${hs(1.6)}"/></w:rPr></w:style>'
        '${[
          for (final lv in [1, 2, 3]) '<w:style w:type="paragraph" w:styleId="TOC$lv"><w:name w:val="toc $lv"/><w:basedOn w:val="Normal"/><w:next w:val="Normal"/><w:uiPriority w:val="39"/><w:pPr><w:spacing w:after="60"/><w:ind w:start="${(lv - 1) * 240}"/></w:pPr>${lv == 1 ? '<w:rPr><w:b/><w:bCs/></w:rPr>' : ''}</w:style>',
        ].join()}'
        '<w:style w:type="paragraph" w:styleId="FootnoteText"><w:name w:val="footnote text"/><w:basedOn w:val="Normal"/>'
        '<w:pPr><w:spacing w:after="0" w:line="240" w:lineRule="auto"/></w:pPr><w:rPr><w:sz w:val="${hs(0.8)}"/><w:szCs w:val="${hs(0.8)}"/></w:rPr></w:style>'
        '<w:style w:type="character" w:styleId="FootnoteReference"><w:name w:val="footnote reference"/>'
        '<w:rPr><w:vertAlign w:val="superscript"/></w:rPr></w:style>'
        '<w:style w:type="character" w:styleId="Hyperlink"><w:name w:val="Hyperlink"/><w:rPr><w:color w:val="1565C0"/>'
        '<w:u w:val="single"/></w:rPr></w:style></w:styles>';

    final types = StringBuffer(
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="png" ContentType="image/png"/><Default Extension="jpg" ContentType="image/jpeg"/>'
      '<Override PartName="/word/document.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '<Override PartName="/word/styles.xml" '
      'ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/>'
      '${useNumbering ? '<Override PartName="/word/numbering.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml"/>' : ''}'
      '${hasNotes ? '<Override PartName="/word/footnotes.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footnotes+xml"/>' : ''}'
      '${hasHeader ? '<Override PartName="/word/header1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/><Override PartName="/word/header2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.header+xml"/>' : ''}'
      '${hasFooter ? '<Override PartName="/word/footer1.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/><Override PartName="/word/footer2.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.footer+xml"/>' : ''}'
      '<Override PartName="/word/settings.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.settings+xml"/>'
      '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
      '</Types>',
    );
    final docRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rIdStyles" Type="$_r/styles" Target="styles.xml"/>'
        '${useNumbering ? '<Relationship Id="rIdNum" Type="$_r/numbering" Target="numbering.xml"/>' : ''}'
        '${hasNotes ? '<Relationship Id="rIdNotes" Type="$_r/footnotes" Target="footnotes.xml"/>' : ''}'
        '${hasHeader ? '<Relationship Id="rIdHeader" Type="$_r/header" Target="header1.xml"/><Relationship Id="rIdHeaderEmpty" Type="$_r/header" Target="header2.xml"/>' : ''}'
        '${hasFooter ? '<Relationship Id="rIdFooter" Type="$_r/footer" Target="footer1.xml"/><Relationship Id="rIdFooterEmpty" Type="$_r/footer" Target="footer2.xml"/>' : ''}'
        '<Relationship Id="rIdSettings" Type="$_r/settings" Target="settings.xml"/>'
        '${[for (final e in links.entries) '<Relationship Id="${e.value}" Type="$_r/hyperlink" Target="${_esc(e.key)}" TargetMode="External"/>'].join()}'
        '${rels.join()}</Relationships>';
    final settings =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:settings xmlns:w="$_w">'
        '${s.pageColor == null ? '' : '<w:displayBackgroundShape/>'}'
        '${doc.blocks.any((b) => b.type == BlockType.toc) ? '<w:updateFields w:val="true"/>' : ''}'
        '${hasNotes ? '<w:footnotePr><w:footnote w:id="-1"/><w:footnote w:id="0"/></w:footnotePr>' : ''}'
        '</w:settings>';
    String emptyBand(String tag) =>
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:$tag xmlns:w="$_w"><w:p/></w:$tag>';

    final a = Archive()
      ..add(_file('[Content_Types].xml', types.toString()))
      ..add(_file('_rels/.rels', _rootRels('word/document.xml')))
      ..add(_file('docProps/core.xml', _core(doc.title)))
      ..add(_file('word/document.xml', document))
      ..add(_file('word/styles.xml', styles))
      ..add(_file('word/_rels/document.xml.rels', docRels));
    if (useNumbering) a.add(_file('word/numbering.xml', numbers.toString()));
    a.add(_file('word/settings.xml', settings));
    if (hasNotes) a.add(_file('word/footnotes.xml', footnotes.toString()));
    if (hasHeader) {
      a
        ..add(_file('word/header1.xml', band(true)))
        ..add(_file('word/header2.xml', emptyBand('hdr')));
    }
    if (hasFooter) {
      a
        ..add(_file('word/footer1.xml', band(false)))
        ..add(_file('word/footer2.xml', emptyBand('ftr')));
    }
    for (final e in media.entries) {
      a.add(ArchiveFile.bytes('word/media/${e.key}', e.value));
    }
    return Uint8List.fromList(ZipEncoder().encodeBytes(a));
  }

  static ArchiveFile _file(String name, String content) => ArchiveFile.bytes(name, utf8.encode(content));

  static String _rootRels(String main) =>
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="$_r/officeDocument" Target="$main"/>'
      '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" '
      'Target="docProps/core.xml"/></Relationships>';

  static String _core(String title) {
    final now = DateTime.now().toUtc().toIso8601String().split('.').first;
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">'
        '<dc:title>${_esc(title)}</dc:title><dc:creator>Arabic PDF Editor</dc:creator>'
        '<dcterms:created xsi:type="dcterms:W3CDTF">${now}Z</dcterms:created></cp:coreProperties>';
  }

  /// Width and height in pixels, read from the header only when possible.
  static (int, int)? _imageSize(Uint8List bytes) {
    final d = img.findDecoderForData(bytes);
    final info = d?.startDecode(bytes);
    if (info != null && info.width > 0 && info.height > 0) return (info.width, info.height);
    final im = img.decodeImage(bytes);
    return im == null ? null : (im.width, im.height);
  }

  // ----------------------------------------------------------------- XLSX

  /// Every text paragraph becomes a row; " | " or tabs separate cells.
  /// Headings are bold rows; a page break starts a new sheet.
  static Uint8List xlsx(RichDoc doc) {
    final sheets = <List<(List<String>, bool)>>[[]];
    for (final block in doc.blocks) {
      if (block.type == BlockType.pageBreak) {
        if (sheets.last.isNotEmpty) sheets.add([]);
        continue;
      }
      if (block.type == BlockType.table && block.table != null) {
        for (final (ri, row) in block.table!.rows.indexed) {
          sheets.last.add(([for (final c in row) c.replaceAll('\n', ' ')], block.table!.header && ri == 0));
        }
        continue;
      }
      if (!block.type.isText) continue;
      final text = block.plainText.trim();
      if (text.isEmpty) continue;
      final bold = block.type.isHeading || (block.runs.isNotEmpty && block.runs.every((r) => r.style.bold));
      sheets.last.add((cells(text), bold));
    }
    if (sheets.length > 1 && sheets.last.isEmpty) sheets.removeLast();

    String col(int i) {
      var n = i + 1, s = '';
      while (n > 0) {
        final m = (n - 1) % 26;
        s = String.fromCharCode(65 + m) + s;
        n = (n - 1) ~/ 26;
      }
      return s;
    }

    final a = Archive();
    final rtl = doc.setup.rtl;
    for (final (si, rows) in sheets.indexed) {
      final widths = <int, int>{};
      final data = StringBuffer();
      for (final (ri, (values, bold)) in rows.indexed) {
        data.write('<row r="${ri + 1}">');
        for (final (ci, v) in values.indexed) {
          widths[ci] = (widths[ci] ?? 8) < v.length ? v.length : (widths[ci] ?? 8);
          final ref = '${col(ci)}${ri + 1}';
          final num = RegExp(r'^-?\d+(\.\d+)?$').hasMatch(v) && v.length < 15;
          final s = bold ? ' s="1"' : '';
          data.write(
            num
                ? '<c r="$ref"$s><v>$v</v></c>'
                : '<c r="$ref"$s t="inlineStr"><is><t xml:space="preserve">${_esc(v)}</t></is></c>',
          );
        }
        data.write('</row>');
      }
      final cols = widths.isEmpty
          ? ''
          : '<cols>${[for (final e in widths.entries) '<col min="${e.key + 1}" max="${e.key + 1}" width="${(e.value + 2).clamp(8, 60)}" customWidth="1"/>'].join()}</cols>';
      a.add(
        _file(
          'xl/worksheets/sheet${si + 1}.xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
              '<sheetViews><sheetView workbookViewId="0"${rtl ? ' rightToLeft="1"' : ''}/></sheetViews>'
              '$cols<sheetData>$data</sheetData></worksheet>',
        ),
      );
    }
    final names = [for (var i = 0; i < sheets.length; i++) sheets.length == 1 ? 'Sheet1' : 'Sheet${i + 1}'];
    a
      ..add(
        _file(
          '[Content_Types].xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
              '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
              '${[for (var i = 0; i < sheets.length; i++) '<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>'].join()}'
              '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
              '</Types>',
        ),
      )
      ..add(_file('_rels/.rels', _rootRels('xl/workbook.xml')))
      ..add(_file('docProps/core.xml', _core(doc.title)))
      ..add(
        _file(
          'xl/workbook.xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="$_r"><sheets>'
              '${[for (var i = 0; i < sheets.length; i++) '<sheet name="${names[i]}" sheetId="${i + 1}" r:id="rId${i + 1}"/>'].join()}'
              '</sheets></workbook>',
        ),
      )
      ..add(
        _file(
          'xl/_rels/workbook.xml.rels',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '${[for (var i = 0; i < sheets.length; i++) '<Relationship Id="rId${i + 1}" Type="$_r/worksheet" Target="worksheets/sheet${i + 1}.xml"/>'].join()}'
              '<Relationship Id="rIdStyles" Type="$_r/styles" Target="styles.xml"/></Relationships>',
        ),
      )
      ..add(
        _file(
          'xl/styles.xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
              '<fonts count="2"><font><sz val="11"/><name val="Arial"/></font><font><b/><sz val="11"/><name val="Arial"/></font></fonts>'
              '<fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>'
              '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
              '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
              '<cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
              '<xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs>'
              '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>',
        ),
      );
    return Uint8List.fromList(ZipEncoder().encodeBytes(a));
  }

  // ----------------------------------------------------------------- PPTX

  /// Simple slides: every heading (level 1/2) or page break starts a slide;
  /// the heading is the title, the following text the body, the first
  /// picture is placed beside it.
  static Uint8List pptx(RichDoc doc) {
    final slides = <_Slide>[];
    _Slide current() => slides.isEmpty ? (slides..add(_Slide())).last : slides.last;
    for (final block in doc.blocks) {
      switch (block.type) {
        case BlockType.pageBreak:
          if (slides.isNotEmpty && !slides.last.isEmpty) slides.add(_Slide());
        case BlockType.heading1 || BlockType.heading2:
          if (slides.isEmpty || !slides.last.isEmpty) slides.add(_Slide());
          slides.last.title = block.plainText.trim();
          slides.last.rtl = _rtl(block, doc);
        case BlockType.image:
          final path = block.imagePath;
          if (path != null && File(path).existsSync() && current().image == null) current().image = path;
        case BlockType.divider:
          break;
        default:
          final t = block.plainText.trim();
          if (t.isEmpty) continue;
          final s = current();
          s.lines.add((t, block.type.isList || block.type == BlockType.heading3, block.type == BlockType.heading3));
          if (s.title == null && s.lines.length == 1) s.rtl = _rtl(block, doc);
      }
    }
    if (slides.isEmpty) slides.add(_Slide()..title = doc.title);
    for (final s in slides) {
      s.rtl = s.rtl || doc.setup.rtl && s.title == null;
    }

    const cx = 12192000, cy = 6858000; // 16:9
    const pml = 'http://schemas.openxmlformats.org/presentationml/2006/main';
    const a = 'http://schemas.openxmlformats.org/drawingml/2006/main';
    const ns = 'xmlns:a="$a" xmlns:r="$_r" xmlns:p="$pml"';
    final zip = Archive();
    final media = <String>[];

    String para(String text, {required bool rtl, bool bullet = false, int size = 2000, bool bold = false}) {
      final algn = rtl ? 'r' : 'l';
      final bu = bullet ? '<a:buFont typeface="Arial"/><a:buChar char="•"/>' : '<a:buNone/>';
      final ind = bullet ? ' marL="342900" indent="-342900"' : '';
      return '<a:p><a:pPr algn="$algn" rtl="${rtl ? 1 : 0}"$ind>$bu</a:pPr>'
          '<a:r><a:rPr lang="${rtl ? 'ar-SA' : 'en-US'}" sz="$size"${bold ? ' b="1"' : ''} dirty="0"/>'
          '<a:t>${_esc(text)}</a:t></a:r></a:p>';
    }

    String box(int id, String name, int x, int y, int w, int h, String paras, {String anchor = 't'}) =>
        '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="$name"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr>'
        '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom>'
        '<a:noFill/></p:spPr><p:txBody><a:bodyPr wrap="square" rtlCol="0" anchor="$anchor"><a:normAutofit/></a:bodyPr>'
        '<a:lstStyle/>$paras</p:txBody></p:sp>';

    for (final (i, s) in slides.indexed) {
      final n = i + 1;
      final shapes = StringBuffer();
      const margin = 457200;
      var bodyX = margin, bodyW = cx - 2 * margin;
      final rels = StringBuffer(
        '<Relationship Id="rId1" Type="$_r/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>',
      );
      if (s.image != null) {
        final bytes = File(s.image!).readAsBytesSync();
        final size = _imageSize(bytes);
        if (size != null) {
          final isPng = p.extension(s.image!).toLowerCase() == '.png';
          final name = 'image${media.length + 1}.${isPng ? 'png' : 'jpg'}';
          media.add(name);
          zip.add(
            ArchiveFile.bytes(
              'ppt/media/$name',
              isPng || const {'.jpg', '.jpeg'}.contains(p.extension(s.image!).toLowerCase())
                  ? bytes
                  : Uint8List.fromList(img.encodeJpg(img.decodeImage(bytes)!, quality: 90)),
            ),
          );
          rels.write('<Relationship Id="rId2" Type="$_r/image" Target="../media/$name"/>');
          // Picture on the end side, text on the start side.
          final maxW = (cx - 3 * margin) ~/ 2, maxH = cy - 2 * margin - 1100000;
          var w = maxW, h = (maxW * size.$2 / size.$1).round();
          if (h > maxH) {
            h = maxH;
            w = (maxH * size.$1 / size.$2).round();
          }
          final x = s.rtl ? margin : cx - margin - w;
          final y = 1400000 + (maxH - h) ~/ 2;
          shapes.write(
            '<p:pic><p:nvPicPr><p:cNvPr id="4" name="Picture"/><p:cNvPicPr><a:picLocks noChangeAspect="1"/></p:cNvPicPr><p:nvPr/></p:nvPicPr>'
            '<p:blipFill><a:blip r:embed="rId2"/><a:stretch><a:fillRect/></a:stretch></p:blipFill>'
            '<p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr></p:pic>',
          );
          bodyW = cx - 3 * margin - w;
          bodyX = s.rtl ? margin * 2 + w : margin;
        }
      }
      if (s.title != null) {
        shapes.write(
          box(
            2,
            'Title',
            margin,
            300000,
            cx - 2 * margin,
            1000000,
            para(s.title!, rtl: s.rtl, size: 3600, bold: true),
            anchor: 'ctr',
          ),
        );
      }
      if (s.lines.isNotEmpty) {
        final paras = s.lines
            .map(
              (l) => para(
                l.$1,
                rtl: mostlyArabicText(l.$1) || s.rtl,
                bullet: l.$2 && !l.$3,
                size: l.$3 ? 2400 : 2000,
                bold: l.$3,
              ),
            )
            .join();
        final top = s.title == null ? 500000 : 1400000;
        shapes.write(box(3, 'Body', bodyX, top, bodyW, cy - top - margin, paras));
      }
      zip
        ..add(
          _file(
            'ppt/slides/slide$n.xml',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sld $ns><p:cSld><p:spTree>'
                '<p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
                '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>'
                '$shapes</p:spTree></p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sld>',
          ),
        )
        ..add(
          _file(
            'ppt/slides/_rels/slide$n.xml.rels',
            '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
                '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>',
          ),
        );
    }

    const emptyTree =
        '<p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr>'
        '<p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree>';
    final count = slides.length;
    zip
      ..add(
        _file(
          '[Content_Types].xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
              '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
              '<Default Extension="xml" ContentType="application/xml"/>'
              '<Default Extension="png" ContentType="image/png"/><Default Extension="jpg" ContentType="image/jpeg"/>'
              '<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>'
              '<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>'
              '<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>'
              '<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>'
              '${[for (var i = 1; i <= count; i++) '<Override PartName="/ppt/slides/slide$i.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>'].join()}'
              '<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>'
              '</Types>',
        ),
      )
      ..add(_file('_rels/.rels', _rootRels('ppt/presentation.xml')))
      ..add(_file('docProps/core.xml', _core(doc.title)))
      ..add(
        _file(
          'ppt/presentation.xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:presentation $ns saveSubsetFonts="1">'
              '<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rIdMaster"/></p:sldMasterIdLst>'
              '<p:sldIdLst>${[for (var i = 1; i <= count; i++) '<p:sldId id="${255 + i}" r:id="rIdS$i"/>'].join()}</p:sldIdLst>'
              '<p:sldSz cx="$cx" cy="$cy"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>',
        ),
      )
      ..add(
        _file(
          'ppt/_rels/presentation.xml.rels',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rIdMaster" Type="$_r/slideMaster" Target="slideMasters/slideMaster1.xml"/>'
              '<Relationship Id="rIdTheme" Type="$_r/theme" Target="theme/theme1.xml"/>'
              '${[for (var i = 1; i <= count; i++) '<Relationship Id="rIdS$i" Type="$_r/slide" Target="slides/slide$i.xml"/>'].join()}'
              '</Relationships>',
        ),
      )
      ..add(
        _file(
          'ppt/slideMasters/slideMaster1.xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sldMaster $ns><p:cSld><p:bg><p:bgRef idx="1001">'
              '<a:schemeClr val="bg1"/></p:bgRef></p:bg>$emptyTree</p:cSld>'
              '<p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" '
              'accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/>'
              '<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>',
        ),
      )
      ..add(
        _file(
          'ppt/slideMasters/_rels/slideMaster1.xml.rels',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rId1" Type="$_r/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>'
              '<Relationship Id="rId2" Type="$_r/theme" Target="../theme/theme1.xml"/></Relationships>',
        ),
      )
      ..add(
        _file(
          'ppt/slideLayouts/slideLayout1.xml',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sldLayout $ns type="blank" preserve="1">'
              '<p:cSld name="Blank">$emptyTree</p:cSld><p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr></p:sldLayout>',
        ),
      )
      ..add(
        _file(
          'ppt/slideLayouts/_rels/slideLayout1.xml.rels',
          '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '<Relationship Id="rId1" Type="$_r/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>',
        ),
      )
      ..add(_file('ppt/theme/theme1.xml', _theme));
    return Uint8List.fromList(ZipEncoder().encodeBytes(zip));
  }

  static bool mostlyArabicText(String s) => mostlyArabic(s);

  static const _theme =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Office">'
      '<a:themeElements><a:clrScheme name="Office"><a:dk1><a:srgbClr val="000000"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1>'
      '<a:dk2><a:srgbClr val="1F2937"/></a:dk2><a:lt2><a:srgbClr val="EEECE1"/></a:lt2><a:accent1><a:srgbClr val="1565C0"/></a:accent1>'
      '<a:accent2><a:srgbClr val="C0504D"/></a:accent2><a:accent3><a:srgbClr val="9BBB59"/></a:accent3><a:accent4><a:srgbClr val="8064A2"/></a:accent4>'
      '<a:accent5><a:srgbClr val="4BACC6"/></a:accent5><a:accent6><a:srgbClr val="F79646"/></a:accent6><a:hlink><a:srgbClr val="0000FF"/></a:hlink>'
      '<a:folHlink><a:srgbClr val="800080"/></a:folHlink></a:clrScheme>'
      '<a:fontScheme name="Office"><a:majorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface="Arial"/></a:majorFont>'
      '<a:minorFont><a:latin typeface="Calibri"/><a:ea typeface=""/><a:cs typeface="Arial"/></a:minorFont></a:fontScheme>'
      '<a:fmtScheme name="Office"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
      '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst>'
      '<a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
      '<a:ln w="25400"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln>'
      '<a:ln w="38100"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst>'
      '<a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle>'
      '<a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst>'
      '<a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill>'
      '<a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>';
}

class _Slide {
  String? title;
  bool rtl = false;
  String? image;

  /// (text, bullet, subheading)
  final lines = <(String, bool, bool)>[];
  bool get isEmpty => title == null && lines.isEmpty && image == null;
}
