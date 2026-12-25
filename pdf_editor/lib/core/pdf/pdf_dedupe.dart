import 'dart:convert';
import 'dart:typed_data';

/// Merges byte-identical objects of a freshly saved PDF.
///
/// Stamping native (Skia) text through Syncfusion templates copies the
/// fonts of the native PDF once per few templates: a two-page notebook
/// carried ten identical copies of each font (3.3 MB instead of 0.7 MB).
/// This pass keeps one copy of every identical object, points references to
/// it and rewrites the cross-reference table. Merging is repeated, since
/// once their font files are merged two font descriptors become identical
/// too.
///
/// Only the simple layout Syncfusion writes for a new document is handled
/// (one classic xref table, no object streams, no encryption); anything else
/// is returned unchanged, as is any input that fails to parse.
class PdfDedupe {
  PdfDedupe._();

  static Uint8List run(Uint8List pdf) {
    try {
      return _run(pdf) ?? pdf;
    } catch (_) {
      return pdf;
    }
  }

  static final _objHead = RegExp(r'(\d+)\s+0\s+obj\b');
  static final _ref = RegExp(r'\b(\d+)\s+0\s+R\b');
  static final _length = RegExp(r'/Length\s+(\d+)(\s+\d+\s+R)?');
  static final _streamKw = RegExp(r'stream\r?\n');

  static Uint8List? _run(Uint8List pdf) {
    // latin1 maps bytes 1:1 to code units, so string offsets are byte offsets.
    final s = latin1.decode(pdf);
    if (s.contains('/ObjStm') || s.contains('/Encrypt') || s.contains('/XRefStm')) return null;
    final startxrefAt = s.lastIndexOf('startxref');
    if (startxrefAt < 0) return null;
    final xrefAt = int.parse(RegExp(r'startxref\s+(\d+)').matchAsPrefix(s, startxrefAt)!.group(1)!);
    // A single, classic table: a document saved once.
    if (!s.startsWith('xref', xrefAt)) return null;
    if (s.indexOf('startxref') != startxrefAt) return null;
    if (RegExp(r'[\r\n]xref\b').allMatches(s).length != 1) return null;
    final trailerAt = s.indexOf('trailer', xrefAt);
    if (trailerAt < 0) return null;
    final trailer = s.substring(trailerAt, startxrefAt);
    if (trailer.contains('/Prev')) return null;

    // Objects, in file order.
    final heads = <int, String>{}; // number -> text before stream data or endobj
    final tails = <int, String>{}; // number -> stream data and the rest, through endobj
    final firstObj = _objHead.firstMatch(s);
    if (firstObj == null) return null;
    final header = s.substring(0, firstObj.start);
    var at = firstObj.start;
    while (at < xrefAt) {
      final m = _objHead.matchAsPrefix(s, at);
      if (m == null) {
        // Whitespace between objects.
        if (s.codeUnitAt(at) <= 0x20) {
          at++;
          continue;
        }
        return null;
      }
      final n = int.parse(m.group(1)!);
      if (heads.containsKey(n)) return null;
      final bodyAt = m.end;
      final endobj = s.indexOf('endobj', bodyAt);
      if (endobj < 0) return null;
      final stream = _streamKw.firstMatch(s.substring(bodyAt, endobj));
      int end;
      if (stream != null && s.substring(bodyAt, bodyAt + stream.start).trimRight().endsWith('>>')) {
        final dict = s.substring(bodyAt, bodyAt + stream.start);
        final len = _length.firstMatch(dict);
        if (len == null || len.group(2) != null) return null;
        final dataAt = bodyAt + stream.end;
        final dataEnd = dataAt + int.parse(len.group(1)!);
        final close = s.indexOf('endobj', dataEnd);
        if (close < 0 || s.indexOf('endstream', dataEnd) > close) return null;
        end = close + 6;
        heads[n] = dict;
        tails[n] = s.substring(bodyAt + stream.start, end);
      } else {
        end = endobj + 6;
        heads[n] = s.substring(bodyAt, endobj);
        tails[n] = 'endobj';
      }
      at = end;
    }

    // Merge until nothing is identical any more.
    final rewrites = <String Function(String)>[];
    var merged = 0;
    while (true) {
      final seen = <String, int>{};
      final remap = <int, int>{};
      final nums = heads.keys.toList()..sort();
      for (final n in nums) {
        final key = '${heads[n]}\u0000${tails[n]}';
        final first = seen[key];
        if (first == null) {
          seen[key] = n;
        } else {
          remap[n] = first;
        }
      }
      if (remap.isEmpty) break;
      merged += remap.length;
      for (final n in remap.keys) {
        heads.remove(n);
        tails.remove(n);
      }
      String rewrite(String t) => t.replaceAllMapped(_ref, (m) {
        final to = remap[int.parse(m.group(1)!)];
        return to == null ? m.group(0)! : '$to 0 R';
      });
      for (final n in heads.keys.toList()) {
        heads[n] = rewrite(heads[n]!);
      }
      rewrites.add(rewrite);
    }
    if (merged == 0) return null;
    final newTrailer = rewrites.fold(trailer, (t, f) => f(t));

    final size = int.parse(RegExp(r'/Size\s+(\d+)').firstMatch(trailer)!.group(1)!);
    final out = StringBuffer(header);
    final offsets = <int, int>{};
    final nums = heads.keys.toList()..sort();
    for (final n in nums) {
      offsets[n] = out.length;
      out
        ..write('$n 0 obj')
        ..write(heads[n])
        ..write(tails[n])
        ..write('\r\n');
    }
    final xref = out.length;
    out.write('xref\r\n0 $size\r\n');
    for (var i = 0; i < size; i++) {
      final o = offsets[i];
      out.write(o == null ? '0000000000 65535 f\r\n' : '${o.toString().padLeft(10, '0')} 00000 n\r\n');
    }
    out
      ..write(newTrailer.trimRight())
      ..write('\r\nstartxref\r\n$xref\r\n%%EOF\r\n');
    return latin1.encode(out.toString());
  }
}
