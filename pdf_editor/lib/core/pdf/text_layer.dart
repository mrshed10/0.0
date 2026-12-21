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
    final format = PdfStringFormat(
      textDirection: line.rtl ? PdfTextDirection.rightToLeft : PdfTextDirection.leftToRight,
      alignment: line.rtl ? PdfTextAlignment.right : PdfTextAlignment.left,
      wordWrap: PdfWordWrapType.none,
    );
    // Size the invisible text to cover the drawn line, so selection and search
    // highlights land where the reader sees the words.
    PdfFont font(double size) {
      final key = 'tl|f|${size.toStringAsFixed(2)}';
      return session.cache.putIfAbsent(key, () => PdfTrueTypeFont(bytes, size)) as PdfFont;
    }

    const probe = 20.0;
    final probeFont = font(probe);
    final measured = probeFont.measureString(line.text, format: format).width;
    if (measured <= 0) return;
    // Fit the line's width, and its height by the font's real line height
    // (Syncfusion skips lines that do not fit their bounds vertically).
    final byWidth = probe * r.width / measured;
    final byHeight = probe * r.height / probeFont.height;
    final size = math.max(1.0, math.min(byWidth, byHeight) * 0.98);
    final f = font(double.parse(size.toStringAsFixed(1)));
    final h = f.height;
    final top = r.center.dy - h / 2;
    final slack = r.width * 0.5 + size;
    g.drawString(
      line.text,
      f,
      brush: PdfBrushes.black,
      bounds: Rect.fromLTRB(line.rtl ? r.left - slack : r.left, top, line.rtl ? r.right : r.right + slack, top + h * 2),
      format: format,
    );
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
