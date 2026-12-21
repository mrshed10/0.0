import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../arabic/text_spec.dart';
import '../pdf/overlay_items.dart';
import 'ooxml.dart';

/// Slides converted to studio pages: shapes and pictures on the background
/// layer, every text box as a separate editable text item.
class SlideDeck {
  final pages = <Size>[];
  final background = <OverlayItem>[];
  final content = <OverlayItem>[];
}

/// 2D mapping from a group's child space to slide points.
class _Xf {
  const _Xf(this.sx, this.sy, this.tx, this.ty);
  static const identity = _Xf(1 / 12700, 1 / 12700, 0, 0);
  final double sx, sy, tx, ty;
  Rect map(double x, double y, double w, double h) => Rect.fromLTWH(tx + x * sx, ty + y * sy, w * sx, h * sy);
}

/// Reads `.pptx` slides locally: positioned text boxes (with size, weight,
/// colour, alignment and right-to-left), filled shapes, lines, pictures,
/// tables, group shapes and solid backgrounds. Theme colours are resolved;
/// placeholder positions come from the slide layout or master.
class PptxImporter {
  PptxImporter({required this.newId, required this.saveImage, required this.fontId});

  final String Function() newId;
  final Future<String> Function(String name, Uint8List bytes) saveImage;
  final String fontId;

  late OoxmlPackage _pkg;
  final _theme = <String, int>{};
  final deck = SlideDeck();
  int _page = 0;

  static const _images = {'.png', '.jpg', '.jpeg', '.gif', '.bmp', '.webp'};

  Future<SlideDeck> parse(Uint8List bytes) async {
    _pkg = OoxmlPackage.decode(bytes);
    final pres = _pkg.xml('ppt/presentation.xml');
    if (pres == null) throw const OfficeFormatException('missing ppt/presentation.xml');
    final sz = pres.el('sldSz');
    final size = Size(
      (double.tryParse(sz?.at('cx') ?? '') ?? 9144000) / 12700,
      (double.tryParse(sz?.at('cy') ?? '') ?? 6858000) / 12700,
    );
    final rels = _pkg.rels('ppt/presentation.xml');
    final slides = [
      for (final s in pres.el('sldIdLst')?.els('sldId') ?? const <XmlElement>[])
        if (rels[s.rid ?? ''] != null) rels[s.rid]!,
    ];
    if (slides.isEmpty) throw const OfficeFormatException('no slides');
    for (final path in slides) {
      final slide = _pkg.xml(path);
      if (slide == null || slide.at('show') == '0') continue;
      deck.pages.add(size);
      _page = deck.pages.length;
      await _slide(path, slide, size);
    }
    return deck;
  }

  // ------------------------------------------------------------ structure

  Future<void> _slide(String path, XmlElement slide, Size size) async {
    final rels = _pkg.rels(path);
    final layoutPath = _relOfType(path, 'slideLayout');
    final layout = layoutPath == null ? null : _pkg.xml(layoutPath);
    final masterPath = layoutPath == null ? null : _relOfType(layoutPath, 'slideMaster');
    final master = masterPath == null ? null : _pkg.xml(masterPath);
    if (_theme.isEmpty && masterPath != null) _readTheme(masterPath);

    // Background: slide, then layout, then master.
    for (final src in [slide, layout, master]) {
      final fill = src?.el('cSld')?.el('bg')?.el('bgPr')?.el('solidFill');
      final c = _color(fill);
      if (c != null) {
        deck.background.add(_rect(Offset.zero & size, fill: Color(c)));
        break;
      }
      if (src?.el('cSld')?.el('bg') != null) break;
    }
    final tree = slide.el('cSld')?.el('spTree');
    if (tree == null) return;
    final ctx = _Ctx(rels, [layout, master]);
    await _tree(tree, _Xf.identity, ctx);
  }

  String? _relOfType(String part, String type) {
    final dir = p.posix.dirname(part);
    final root = _pkg.xml(p.posix.join(dir, '_rels', '${p.posix.basename(part)}.rels'));
    for (final r in root?.els('Relationship') ?? const <XmlElement>[]) {
      if ((r.at('Type') ?? '').endsWith('/$type')) {
        final t = r.at('Target')!;
        return t.startsWith('/') ? t.substring(1) : p.posix.normalize(p.posix.join(dir, t));
      }
    }
    return null;
  }

  void _readTheme(String masterPath) {
    final themePath = _relOfType(masterPath, 'theme');
    final scheme = themePath == null ? null : _pkg.xml(themePath)?.all('clrScheme').firstOrNull;
    for (final c in scheme?.childElements ?? const <XmlElement>[]) {
      final v = c.el('srgbClr')?.at('val') ?? c.el('sysClr')?.at('lastClr');
      final n = hexColor(v);
      if (n != null) _theme[c.localName] = n;
    }
  }

  Future<void> _tree(XmlElement tree, _Xf xf, _Ctx ctx) async {
    for (final e in tree.childElements) {
      switch (e.localName) {
        case 'sp':
          _shape(e, xf, ctx);
        case 'cxnSp':
          _connector(e, xf);
        case 'pic':
          await _picture(e, xf, ctx);
        case 'graphicFrame':
          _table(e, xf);
        case 'grpSp':
          final g = e.el('grpSpPr')?.el('xfrm');
          final off = g?.el('off'), ext = g?.el('ext'), chOff = g?.el('chOff'), chExt = g?.el('chExt');
          if (off == null || ext == null || chOff == null || chExt == null) {
            await _tree(e, xf, ctx);
            break;
          }
          double d(XmlElement? n, String a) => double.tryParse(n?.at(a) ?? '') ?? 0;
          final cw = d(chExt, 'cx'), ch = d(chExt, 'cy');
          final kx = cw == 0 ? 1.0 : d(ext, 'cx') / cw, ky = ch == 0 ? 1.0 : d(ext, 'cy') / ch;
          final inner = _Xf(
            xf.sx * kx,
            xf.sy * ky,
            xf.tx + xf.sx * (d(off, 'x') - d(chOff, 'x') * kx),
            xf.ty + xf.sy * (d(off, 'y') - d(chOff, 'y') * ky),
          );
          await _tree(e, inner, ctx);
      }
    }
  }

  Rect? _xfrm(XmlElement? xfrm, _Xf xf) {
    final off = xfrm?.el('off'), ext = xfrm?.el('ext');
    if (off == null || ext == null) return null;
    double d(XmlElement n, String a) => double.tryParse(n.at(a) ?? '') ?? 0;
    return xf.map(d(off, 'x'), d(off, 'y'), d(ext, 'cx'), d(ext, 'cy'));
  }

  /// Placeholder geometry inherited from the layout / master.
  ({Rect? rect, XmlElement? source}) _placeholder(XmlElement sp, _Xf xf, _Ctx ctx) {
    final ph = sp.el('nvSpPr')?.el('nvPr')?.el('ph');
    if (ph == null) return (rect: null, source: null);
    final idx = ph.at('idx'), type = ph.at('type') ?? 'body';
    for (final parent in ctx.inherited) {
      for (final cand in parent?.all('sp') ?? const <XmlElement>[]) {
        final cph = cand.el('nvSpPr')?.el('nvPr')?.el('ph');
        if (cph == null) continue;
        final same = (idx != null && cph.at('idx') == idx) || (cph.at('type') ?? 'body') == type;
        if (!same) continue;
        final r = _xfrm(cand.el('spPr')?.el('xfrm'), _Xf.identity);
        if (r != null) return (rect: r, source: cand);
      }
    }
    return (rect: null, source: null);
  }

  // --------------------------------------------------------------- shapes

  void _shape(XmlElement sp, _Xf xf, _Ctx ctx) {
    final spPr = sp.el('spPr');
    var rect = _xfrm(spPr?.el('xfrm'), xf);
    final ph = sp.el('nvSpPr')?.el('nvPr')?.el('ph');
    if (rect == null && ph != null) rect = _placeholder(sp, xf, ctx).rect;
    if (rect == null || rect.width <= 0 || rect.height <= 0) return;

    final geom = spPr?.el('prstGeom')?.at('prst') ?? 'rect';
    final fill = spPr?.el('noFill') != null ? null : _color(spPr?.el('solidFill'));
    final ln = spPr?.el('ln');
    final stroke = ln?.el('noFill') != null ? null : _color(ln?.el('solidFill'));
    final strokeW = (double.tryParse(ln?.at('w') ?? '') ?? 12700) / 12700;
    if (geom == 'line' || geom.startsWith('straightConnector')) {
      if (stroke != null) deck.background.add(_lineItem(rect, Color(stroke), strokeW));
    } else if (fill != null || stroke != null) {
      deck.background.add(
        ShapeItem(
          id: newId(),
          page: _page,
          shape: geom == 'ellipse' ? ShapeKind.ellipse : ShapeKind.rectangle,
          start: rect.topLeft,
          end: rect.bottomRight,
          strokeColor: Color(stroke ?? fill!),
          fillColor: fill == null ? null : Color(fill),
          strokeWidth: stroke == null ? 0.1 : strokeW,
        ),
      );
    }
    final body = sp.el('txBody');
    if (body != null) _text(body, rect, ph == null ? null : (ph.at('type') ?? 'body'));
  }

  void _connector(XmlElement e, _Xf xf) {
    final rect = _xfrm(e.el('spPr')?.el('xfrm'), xf);
    final ln = e.el('spPr')?.el('ln');
    final c = _color(ln?.el('solidFill')) ?? _theme['tx1'] ?? _theme['dk1'] ?? 0xFF000000;
    if (rect != null) {
      deck.background.add(_lineItem(rect, Color(c), (double.tryParse(ln?.at('w') ?? '') ?? 12700) / 12700));
    }
  }

  Future<void> _picture(XmlElement pic, _Xf xf, _Ctx ctx) async {
    final rect = _xfrm(pic.el('spPr')?.el('xfrm'), xf);
    final embed = pic.el('blipFill')?.el('blip')?.at('embed');
    final target = embed == null ? null : ctx.rels[embed];
    if (rect == null || target == null) return;
    if (!_images.contains(p.posix.extension(target).toLowerCase())) return;
    final data = _pkg.bytes(target);
    if (data == null) return;
    final path = await saveImage(p.posix.basename(target), data);
    deck.background.add(ImageItem(id: newId(), page: _page, rect: rect, imagePath: path));
  }

  void _table(XmlElement frame, _Xf xf) {
    final tbl = frame.all('tbl').firstOrNull;
    final rect = _xfrm(frame.el('xfrm'), xf);
    if (tbl == null || rect == null) return;
    final cols = [
      for (final g in tbl.el('tblGrid')?.els('gridCol') ?? const <XmlElement>[])
        (double.tryParse(g.at('w') ?? '') ?? 0) * xf.sx,
    ];
    var y = rect.top;
    final grid = Color(_theme['tx1'] ?? _theme['dk1'] ?? 0xFF616161).withValues(alpha: 0.5);
    for (final tr in tbl.els('tr')) {
      final h = (double.tryParse(tr.at('h') ?? '') ?? 370840) * xf.sy;
      var x = rect.left;
      for (final (i, tc) in tr.els('tc').indexed) {
        final w = i < cols.length ? cols[i] : 0.0;
        final cell = Rect.fromLTWH(x, y, w, h);
        final fill = _color(tc.el('tcPr')?.el('solidFill'));
        if (fill != null) deck.background.add(_rect(cell, fill: Color(fill)));
        final body = tc.el('txBody');
        if (body != null) _text(body, cell.deflate(2), null, defaultSize: 12);
        x += w;
      }
      deck.background.add(_lineItem(Rect.fromLTWH(rect.left, y + h, x - rect.left, 0), grid, 0.6));
      y += h;
    }
  }

  // ----------------------------------------------------------------- text

  void _text(XmlElement body, Rect box, String? phType, {double? defaultSize}) {
    final bodyPr = body.el('bodyPr');
    double inset(String a, double d) => (double.tryParse(bodyPr?.at(a) ?? '') ?? d) / 12700;
    final l = inset('lIns', 91440), r = inset('rIns', 91440), t = inset('tIns', 45720), b = inset('bIns', 45720);
    final placeholderBullets = phType == null ? false : (phType == 'body' || phType == 'obj');
    final fallback =
        defaultSize ??
        switch (phType) {
          'ctrTitle' => 40.0,
          'title' => 32.0,
          'subTitle' => 20.0,
          'body' || 'obj' => 18.0,
          _ => 16.0,
        };

    final lines = <String>[];
    double? size;
    var allBold = true, anyRun = false, rtl = false;
    int? color;
    String? algn;
    for (final para in body.els('p')) {
      final pPr = para.el('pPr');
      algn ??= pPr?.at('algn');
      if (pPr?.at('rtl') == '1') rtl = true;
      final buf = StringBuffer();
      for (final e in para.childElements) {
        if (e.localName == 'r' || e.localName == 'fld') {
          final rPr = e.el('rPr');
          final txt = e.el('t')?.innerText ?? '';
          if (txt.isEmpty) continue;
          anyRun = true;
          size ??= (double.tryParse(rPr?.at('sz') ?? '') ?? 0) / 100;
          if (rPr?.at('b') != '1') allBold = false;
          color ??= _color(rPr?.el('solidFill'));
          buf.write(txt);
        } else if (e.localName == 'br') {
          buf.write('\n');
        }
      }
      final text = buf.toString();
      final level = int.tryParse(pPr?.at('lvl') ?? '') ?? 0;
      final bullet = pPr?.el('buNone') != null
          ? null
          : (pPr?.el('buChar')?.at('char') ?? (placeholderBullets ? '•' : null));
      lines.add(text.trim().isEmpty ? '' : '${'   ' * level}${bullet == null ? '' : '$bullet '}$text');
    }
    while (lines.isNotEmpty && lines.last.isEmpty) {
      lines.removeLast();
    }
    if (!anyRun || lines.isEmpty) return;
    final text = lines.join('\n');
    final fontSize = (size == null || size == 0) ? fallback : size;
    rtl = rtl || mostlyArabic(text);
    final align = switch (algn) {
      'ctr' => TextAlignX.center,
      'r' => rtl ? TextAlignX.start : TextAlignX.end,
      'l' => rtl ? TextAlignX.end : TextAlignX.start,
      _ => phType == 'ctrTitle' || phType == 'subTitle' ? TextAlignX.center : TextAlignX.start,
    };
    final width = math.max(20.0, box.width - l - r);
    final estHeight = lines.length * fontSize * 1.3;
    final anchor = bodyPr?.at('anchor') ?? (phType == 'ctrTitle' || phType == 'title' ? 'ctr' : 't');
    final inner = box.height - t - b;
    final y = switch (anchor) {
      'ctr' => box.top + t + math.max(0, (inner - estHeight) / 2),
      'b' => box.top + t + math.max(0, inner - estHeight),
      _ => box.top + t,
    };
    deck.content.add(
      TextItem(
        id: newId(),
        page: _page,
        position: Offset(box.left + l, y.toDouble()),
        width: width,
        text: text,
        fontId: fontId,
        fontSize: fontSize,
        bold: allBold,
        color: Color(color ?? _theme['tx1'] ?? _theme['dk1'] ?? 0xFF000000),
        align: align,
        direction: rtl ? TextDir.rtl : TextDir.ltr,
        lineHeight: 1.2,
      ),
    );
  }

  // --------------------------------------------------------------- colour

  int? _color(XmlElement? fill) {
    if (fill == null) return null;
    final srgb = fill.el('srgbClr');
    if (srgb != null) return hexColor(srgb.at('val'));
    final scheme = fill.el('schemeClr')?.at('val');
    if (scheme != null) {
      final key = switch (scheme) {
        'tx1' => 'dk1',
        'bg1' => 'lt1',
        'tx2' => 'dk2',
        'bg2' => 'lt2',
        _ => scheme,
      };
      final base = _theme[key];
      if (base == null) return null;
      // lumMod / lumOff tints are common in themes: apply them roughly.
      final node = fill.el('schemeClr')!;
      final mod = (double.tryParse(node.el('lumMod')?.at('val') ?? '') ?? 100000) / 100000;
      final off = (double.tryParse(node.el('lumOff')?.at('val') ?? '') ?? 0) / 100000;
      if (mod == 1 && off == 0) return base;
      int ch(int v) => ((v / 255 * mod + off).clamp(0.0, 1.0) * 255).round();
      return 0xFF000000 | ch((base >> 16) & 0xFF) << 16 | ch((base >> 8) & 0xFF) << 8 | ch(base & 0xFF);
    }
    final sys = fill.el('sysClr')?.at('lastClr');
    return hexColor(sys);
  }

  ShapeItem _rect(Rect r, {required Color fill}) => ShapeItem(
    id: newId(),
    page: _page,
    shape: ShapeKind.rectangle,
    start: r.topLeft,
    end: r.bottomRight,
    strokeColor: fill,
    fillColor: fill,
    strokeWidth: 0.1,
  );

  ShapeItem _lineItem(Rect r, Color c, double w) => ShapeItem(
    id: newId(),
    page: _page,
    shape: ShapeKind.line,
    start: r.topLeft,
    end: r.bottomRight,
    strokeColor: c,
    strokeWidth: w,
  );
}

class _Ctx {
  _Ctx(this.rels, this.inherited);
  final Map<String, String> rels;
  final List<XmlElement?> inherited;
}
