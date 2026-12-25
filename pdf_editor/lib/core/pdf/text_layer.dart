import 'dart:convert';
import 'dart:io' show File, zlib;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../arabic/text_engine.dart';
import '../fonts/font_manager.dart';

/// One line of native text: its logical text and where it was drawn
/// (points, relative to the native page or block).
class NativeLine {
  const NativeLine(this.text, this.rect, this.rtl);
  final String text;
  final Rect rect;
  final bool rtl;

  static List<NativeLine> listFrom(Object? raw) => [
    for (final m in (raw as List? ?? const []).cast<Map>())
      NativeLine(
        m['t'] as String,
        Rect.fromLTWH(
          (m['x'] as num).toDouble(),
          (m['y'] as num).toDouble(),
          (m['w'] as num).toDouble(),
          (m['h'] as num).toDouble(),
        ),
        m['rtl'] == true,
      ),
  ];

  static List<List<NativeLine>> pagesFrom(Object? raw) => [
    for (final page in (raw as List? ?? const [])) listFrom(page),
  ];
}

/// Makes text drawn by the native engine copyable and searchable.
///
/// Skia's PDF backend writes shaped Arabic glyphs without a usable Unicode
/// mapping: contextual forms have none, and fonts such as Noto Naskh build
/// letters from a skeleton shared by several letters plus separate dot
/// glyphs, which no per-glyph mapping can tell apart. Copy, search and text
/// export of native text therefore returned garbage.
///
/// The fix is the one OCR'd PDFs use, and it works in every reader:
/// * [suppress] wraps each native page's content in a marked-content span
///   whose /ActualText is a single space, so readers ignore the glyphs' own
///   (broken) mapping;
/// * [draw] lays a fully transparent text layer, in logical order with a
///   correct Unicode mapping, over every line the native side reported.
///
/// The visible drawing is untouched.
class TextLayer {
  TextLayer._();

  /// Wraps every page's content of a native (Skia) PDF so readers ignore the
  /// glyphs' own text. Returns [pdf] unchanged if it is not the simple,
  /// classic-xref structure Skia writes.
  static Uint8List suppress(Uint8List pdf) {
    try {
      return _suppress(pdf) ?? pdf;
    } catch (_) {
      return pdf;
    }
  }

  /// Font of the invisible layer: Amiri covers Arabic and Latin; its look
  /// never shows.
  static String get _fontPath => FontManager.instance.byId('amiri').path;

  /// Draws [lines] invisibly at [origin] on [graphics].
  static void draw(PdfGraphics graphics, List<NativeLine> lines, Offset origin, StampSession session) {
    if (lines.isEmpty) return;
    final path = _fontPath;
    if (!File(path).existsSync()) return;
    final bytes = session.cache.putIfAbsent('tl|bytes', () => File(path).readAsBytesSync()) as Uint8List;
    graphics.save();
    graphics.setTransparency(0);
    try {
      for (final line in lines) {
        _drawLine(graphics, line, origin, bytes, session);
      }
    } finally {
      graphics.restore();
    }
  }

  static void _drawLine(PdfGraphics g, NativeLine line, Offset origin, Uint8List bytes, StampSession session) {
    final r = line.rect.shift(origin);
    if (r.width <= 0 || r.height <= 0) return;
    // The line is written left to right exactly as [fileOrder] gives it: no
    // shaping and no reordering by the PDF library. The glyphs never show;
    // what matters is their Unicode mapping and their order.
    final text = fileOrder(line.text);
    if (text.trim().isEmpty) return;
    final format = PdfStringFormat(
      textDirection: PdfTextDirection.none,
      alignment: PdfTextAlignment.left,
      wordWrap: PdfWordWrapType.none,
    );
    // One font object for every line: each size of a TrueType font is
    // embedded in the PDF on its own, so lines take their size from a scale
    // instead.
    const probe = 20.0;
    final f = session.cache.putIfAbsent('tl|font', () => PdfTrueTypeFont(bytes, probe)) as PdfFont;
    final measured = f.measureString(text, format: format).width;
    if (measured <= 0) return;
    // Cover the drawn line, so selection and search highlights land where
    // the reader sees the words: fit its width, and its height by the
    // font's real line height (Syncfusion skips lines that do not fit their
    // bounds vertically).
    final scale = math.max(1 / probe, math.min(r.width / measured, r.height / f.height) * 0.98);
    // Drawn at the font's own size in a template, which the page scales:
    // PdfGraphics has no scale transform.
    final w = measured * 1.5 + probe;
    final h = f.height * 2;
    final t = PdfTemplate(w, h);
    t.graphics!.drawString(text, f, brush: PdfBrushes.black, bounds: Rect.fromLTWH(0, 0, w, h), format: format);
    g.drawPdfTemplate(t, Offset(r.left, r.center.dy - f.height * scale / 2), Size(w * scale, h * scale));
  }

  /// The characters of a line of logical [text], in the order to write them
  /// left to right so that text extraction gives [text] back.
  ///
  /// PDF readers take the characters of a line left to right and run a bidi
  /// algorithm on them to recover the reading order. PDFium (Chrome, Android
  /// viewers, and this app's search and text export) runs a simplified one
  /// (core/fxcrt/fx_bidi.cpp, core/fpdftext/cpdf_textpage.cpp): it splits
  /// the line into strong-left, strong-right, weak (digits, harakat,
  /// `.,:/+-%` ...) and neutral segments, and if right-to-left segments
  /// outnumber left-to-right ones it reverses the order of all segments,
  /// reversing (and mirroring) right-to-left ones and neutral ones read in
  /// a right-to-left stretch. Given the true visual order, an English
  /// phrase such as "Physics 101" in an Arabic line, three segments to it,
  /// comes out as "101 Physics". This returns the order that its rules turn
  /// back into [text]; where there is no such phrase it is the visual order
  /// every other reader expects too.
  static String fileOrder(String text) {
    final chars = text.runes.toList();
    final n = chars.length;
    if (n == 0) return text;
    final cls = [for (final c in chars) _pdfiumClass(c)];
    final segments = <(int, int)>[];
    for (var i = 0; i < n;) {
      var j = i + 1;
      while (j < n && cls[j] == cls[i]) {
        j++;
      }
      segments.add((i, j));
      i = j;
    }
    final nR = segments.where((s) => cls[s.$1] == _right).length;
    final nL = segments.where((s) => cls[s.$1] == _left).length;
    // A tie reads left to right in the PDFium Android and Chrome ship.
    final rtlLine = nR > nL;
    var cur = rtlLine ? _right : _left;
    final out = <List<int>>[];
    for (final (a, b) in segments) {
      final c = cls[a];
      final reverse = c == _right || (c == _neutral && cur == _right);
      if (reverse) {
        cur = _right;
      } else if (c != _weak) {
        cur = _left;
      }
      final seg = chars.sublist(a, b);
      out.add(reverse ? [for (final ch in seg.reversed) _mirror[ch] ?? ch] : seg);
    }
    return String.fromCharCodes([for (final seg in rtlLine ? out.reversed : out) ...seg]);
  }

  static const _mirror = {
    0x28: 0x29, 0x29: 0x28, 0x3C: 0x3E, 0x3E: 0x3C, 0x5B: 0x5D, 0x5D: 0x5B, 0x7B: 0x7D, 0x7D: 0x7B, //
    0xAB: 0xBB, 0xBB: 0xAB, 0x2039: 0x203A, 0x203A: 0x2039,
  };

  static const _neutral = 0, _left = 1, _weak = 2, _right = 3;

  /// The class PDFium's text extraction gives [c]: left (L), weak (EN, AN,
  /// NSM, CS, ES, ET, BN), right (R, AL) or neutral.
  static int _pdfiumClass(int c) {
    if (c >= 0x30 && c <= 0x39) return _weak;
    if ((c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A)) return _left;
    if (c < 0x80) {
      return switch (c) {
        0x2B || 0x2D || 0x23 || 0x24 || 0x25 || 0x2C || 0x2E || 0x2F || 0x3A => _weak,
        _ => _neutral,
      };
    }
    if (c == 0xA0 || c == 0xB0 || c == 0xA2 || c == 0xA3 || c == 0xA5 || c == 0xB1) return _weak;
    if (c >= 0x0300 && c <= 0x036F) return _weak;
    if (c >= 0x0590 && c <= 0x08FF) {
      if ((c >= 0x0660 && c <= 0x066C) || (c >= 0x06F0 && c <= 0x06F9) || c == 0x060C) return _weak;
      if ((c >= 0x0610 && c <= 0x061A) || (c >= 0x064B && c <= 0x065F) || c == 0x0670) return _weak;
      if ((c >= 0x06D6 && c <= 0x06DC) || (c >= 0x06DF && c <= 0x06E4) || c == 0x06E7 || c == 0x06E8) return _weak;
      if (c >= 0x06EA && c <= 0x06ED) return _weak;
      return _right;
    }
    if ((c >= 0xFB1D && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFC)) return _right;
    if (c >= 0x200B && c <= 0x200D) return _weak;
    if (c == 0x200E) return _left;
    if (c == 0x200F) return _right;
    if (c >= 0x2000 && c <= 0x2BFF) return c == 0x2030 || c == 0x2031 ? _weak : _neutral;
    if (c >= 0x00C0 && c != 0xD7 && c != 0xF7) return _left;
    return _neutral;
  }

  static final _objRe = RegExp(r'(\d+) 0 obj');

  static Uint8List? _suppress(Uint8List pdf) {
    // latin1 maps bytes 1:1 to code units, so string offsets are byte offsets.
    final s = latin1.decode(pdf);
    final trailerAt = s.lastIndexOf('trailer');
    if (trailerAt < 0) return null;
    final firstObj = _objRe.firstMatch(s);
    if (firstObj == null) return null;

    final objs = <int, _Obj>{};
    final order = <int>[];
    // Sequential scan, so bytes inside streams are never mistaken for objects.
    var pos = firstObj.start;
    while (pos >= 0 && pos < trailerAt) {
      final m = _objRe.matchAsPrefix(s, pos);
      if (m == null) return null;
      final num = int.parse(m.group(1)!);
      final o = _parseObject(s, m.end);
      if (o == null) return null;
      objs[num] = o;
      order.add(num);
      pos = s.indexOf(_objRe, o.end);
    }

    // Walk the page tree in order.
    final root = _ref(_trailerDict(s, trailerAt), 'Root');
    final pagesRef = root == null ? null : _ref(objs[root]?.dict ?? '', 'Pages');
    if (pagesRef == null) return null;
    final pages = <int>[];
    void walk(int n, int depth) {
      final d = objs[n]?.dict ?? '';
      if (depth > 32) return;
      if (RegExp(r'/Type\s*/Page\b(?!s)').hasMatch(d)) {
        pages.add(n);
        return;
      }
      final kids = RegExp(r'/Kids\s*\[([^\]]*)\]').firstMatch(d);
      if (kids == null) return;
      for (final k in RegExp(r'(\d+) 0 R').allMatches(kids.group(1)!)) {
        walk(int.parse(k.group(1)!), depth + 1);
      }
    }

    walk(pagesRef, 0);

    final replaced = <int, String>{};
    for (final n in pages) {
      for (final c in _contentRefs(objs[n]!.dict)) {
        final o = objs[c];
        if (o?.stream == null || replaced.containsKey(c)) continue;
        // A single space: readers use it instead of the glyphs' own mapping.
        final content = '/Span <</ActualText <FEFF0020>>> BDC\n${_decode(o!)}\nEMC\n';
        final packed = latin1.decode(zlib.encode(latin1.encode(content)));
        var dict = o.dict.replaceFirst(RegExp(r'/Length\s+\d+(\s+0\s+R)?'), '/Length ${packed.length}');
        if (!dict.contains('/FlateDecode')) dict = dict.replaceFirst('<<', '<</Filter /FlateDecode\n');
        replaced[c] = '$dict\nstream\n$packed\nendstream\nendobj\n';
      }
    }
    if (replaced.isEmpty) return null;

    // Rebuild the file with a fresh xref table.
    final out = BytesBuilder(copy: false);
    final header = s.substring(0, firstObj.start);
    out.add(latin1.encode(header));
    final offsets = <int, int>{};
    for (final n in order) {
      offsets[n] = out.length;
      final o = objs[n]!;
      out.add(latin1.encode('$n 0 obj\n'));
      out.add(latin1.encode(replaced[n] ?? '${s.substring(o.bodyStart, o.end).trimLeft()}\n'));
    }
    final size = (offsets.keys.fold<int>(0, (a, b) => a > b ? a : b)) + 1;
    final xrefAt = out.length;
    final x = StringBuffer('xref\n0 $size\n0000000000 65535 f \n');
    for (var n = 1; n < size; n++) {
      final off = offsets[n];
      x.write(off == null ? '0000000000 65535 f \n' : '${off.toString().padLeft(10, '0')} 00000 n \n');
    }
    final trailer = _trailerDict(s, trailerAt).replaceFirst(RegExp(r'/Size\s+\d+'), '/Size $size');
    x.write('trailer\n$trailer\nstartxref\n$xrefAt\n%%EOF\n');
    out.add(latin1.encode(x.toString()));
    return out.takeBytes();
  }

  static _Obj? _parseObject(String s, int from) {
    var i = from;
    while (i < s.length && _isWs(s.codeUnitAt(i))) {
      i++;
    }
    final dictEnd = s.startsWith('<<', i) ? _matchDict(s, i) : -1;
    if (dictEnd < 0) {
      // Not a dictionary (number, array…): keep as is.
      final end = s.indexOf('endobj', i);
      if (end < 0) return null;
      return _Obj(from, end + 6, '', null);
    }
    final dict = s.substring(i, dictEnd);
    var j = dictEnd;
    while (j < s.length && _isWs(s.codeUnitAt(j))) {
      j++;
    }
    if (s.startsWith('stream', j)) {
      j += 6;
      if (s.startsWith('\r\n', j)) {
        j += 2;
      } else if (s.startsWith('\n', j) || s.startsWith('\r', j)) {
        j += 1;
      }
      final len = _length(dict, s);
      if (len == null || j + len > s.length) return null;
      final stream = s.substring(j, j + len);
      final end = s.indexOf('endobj', j + len);
      if (end < 0) return null;
      return _Obj(from, end + 6, dict, stream);
    }
    final end = s.indexOf('endobj', j);
    if (end < 0) return null;
    return _Obj(from, end + 6, dict, null);
  }

  /// End index (exclusive) of the dictionary starting at [i] ("<<").
  static int _matchDict(String s, int i) {
    var depth = 0;
    var k = i;
    while (k < s.length - 1) {
      final c = s[k];
      if (c == '(') {
        // Literal string: skip, honouring escapes and nesting.
        var p = 1;
        k++;
        while (k < s.length && p > 0) {
          final d = s[k];
          if (d == '\\') {
            k++;
          } else if (d == '(') {
            p++;
          } else if (d == ')') {
            p--;
          }
          k++;
        }
        continue;
      }
      if (s.startsWith('<<', k)) {
        depth++;
        k += 2;
        continue;
      }
      if (s.startsWith('>>', k)) {
        depth--;
        k += 2;
        if (depth == 0) return k;
        continue;
      }
      k++;
    }
    return -1;
  }

  static int? _length(String dict, String s) {
    final direct = RegExp(r'/Length\s+(\d+)(\s+0\s+R)?').firstMatch(dict);
    if (direct == null) return null;
    if (direct.group(2) == null) return int.parse(direct.group(1)!);
    final m = RegExp('(?:^|\\s)${direct.group(1)} 0 obj\\s*(\\d+)\\s*endobj').firstMatch(s);
    return m == null ? null : int.parse(m.group(1)!);
  }

  static bool _isWs(int c) => c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09 || c == 0x0C || c == 0x00;

  static String _trailerDict(String s, int trailerAt) {
    final i = s.indexOf('<<', trailerAt);
    final e = _matchDict(s, i);
    return s.substring(i, e);
  }

  static int? _ref(String dict, String key) {
    final m = RegExp('/$key\\s+(\\d+) 0 R').firstMatch(dict);
    return m == null ? null : int.parse(m.group(1)!);
  }

  static List<int> _contentRefs(String dict) {
    final arr = RegExp(r'/Contents\s*\[([^\]]*)\]').firstMatch(dict);
    if (arr != null) {
      return [for (final m in RegExp(r'(\d+) 0 R').allMatches(arr.group(1)!)) int.parse(m.group(1)!)];
    }
    final one = _ref(dict, 'Contents');
    return one == null ? [] : [one];
  }

  static String _decode(_Obj o) {
    final raw = latin1.encode(o.stream!);
    if (o.dict.contains('/FlateDecode')) return latin1.decode(zlib.decode(raw));
    return o.stream!;
  }
}

class _Obj {
  _Obj(this.bodyStart, this.end, this.dict, this.stream);
  final int bodyStart;
  final int end;
  final String dict;
  final String? stream;
}
