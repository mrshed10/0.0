import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/app_paths.dart';
import '../../l10n/gen/app_localizations.dart';
import '../dialogs.dart';

enum ImageEditMode { crop, perspective }

enum ImageFilterKind { original, gray, document }

/// Opens the image editor (crop, manual 4-corner perspective correction,
/// rotation, filters). Returns the path of a new image file, or null when
/// cancelled. The original file is never modified.
Future<String?> editImage(BuildContext context, String path, {ImageEditMode mode = ImageEditMode.crop}) async {
  final result = await Navigator.of(context).push<Object>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ImageEditScreen(path: path, initialMode: mode),
    ),
  );
  return result as String?;
}

/// Lets the user choose a crop rectangle on [path] shown rotated by
/// [quarterTurns]; returns it normalized to the rotated image (or null).
Future<Rect?> pickCropRect(BuildContext context, String path, {int quarterTurns = 0, Rect? initial}) async {
  final result = await Navigator.of(context).push<Object>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ImageEditScreen(path: path, cropOnly: true, initialTurns: quarterTurns, initialCrop: initial),
    ),
  );
  return result as Rect?;
}

/// Parameters of an edit, in coordinates normalized to the *rotated* image.
class ImageEditSpec {
  const ImageEditSpec({
    required this.quarterTurns,
    required this.mode,
    required this.crop,
    required this.corners,
    required this.filter,
  });

  final int quarterTurns;
  final ImageEditMode mode;
  final Rect crop;

  /// Top-left, top-right, bottom-right, bottom-left.
  final List<Offset> corners;
  final ImageFilterKind filter;

  bool get isIdentity =>
      quarterTurns % 4 == 0 &&
      filter == ImageFilterKind.original &&
      (mode == ImageEditMode.crop
          ? crop == const Rect.fromLTWH(0, 0, 1, 1)
          : _same(corners, const [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)]));

  static bool _same(List<Offset> a, List<Offset> b) {
    for (var i = 0; i < 4; i++) {
      if ((a[i] - b[i]).distance > 1e-4) return false;
    }
    return true;
  }
}

/// Applies [spec] to a decoded image (pure function, runs in an isolate).
img.Image applyImageEdit(img.Image source, ImageEditSpec spec) {
  var im = img.bakeOrientation(source);
  final q = spec.quarterTurns % 4;
  if (q != 0) im = img.copyRotate(im, angle: 90 * q);
  final w = im.width.toDouble(), h = im.height.toDouble();
  if (spec.mode == ImageEditMode.crop) {
    final r = spec.crop;
    final x = (r.left * w).round().clamp(0, im.width - 1);
    final y = (r.top * h).round().clamp(0, im.height - 1);
    final cw = (r.width * w).round().clamp(1, im.width - x);
    final ch = (r.height * h).round().clamp(1, im.height - y);
    if (x != 0 || y != 0 || cw != im.width || ch != im.height) {
      im = img.copyCrop(im, x: x, y: y, width: cw, height: ch);
    }
  } else {
    final c = [for (final o in spec.corners) Offset(o.dx * w, o.dy * h)];
    double d(Offset a, Offset b) => (a - b).distance;
    var outW = math.max(d(c[0], c[1]), d(c[3], c[2]));
    var outH = math.max(d(c[0], c[3]), d(c[1], c[2]));
    const maxSide = 4000.0;
    final k = math.min(1.0, maxSide / math.max(outW, outH));
    outW = math.max(1, outW * k);
    outH = math.max(1, outH * k);
    img.Point pt(Offset o) => img.Point(o.dx, o.dy);
    im = img.copyRectify(
      im,
      topLeft: pt(c[0]),
      topRight: pt(c[1]),
      bottomRight: pt(c[2]),
      bottomLeft: pt(c[3]),
      interpolation: img.Interpolation.linear,
      toImage: img.Image(width: outW.round(), height: outH.round(), numChannels: im.numChannels),
    );
  }
  switch (spec.filter) {
    case ImageFilterKind.original:
      break;
    case ImageFilterKind.gray:
      im = img.grayscale(im);
    case ImageFilterKind.document:
      im = img.grayscale(im);
      im = img.normalize(im, min: 0, max: 255);
      im = img.adjustColor(im, contrast: 1.5, brightness: 1.08);
  }
  return im;
}

Future<String> _process(Map<String, Object> args) async {
  final bytes = File(args['in']! as String).readAsBytesSync();
  final src = img.decodeImage(bytes);
  if (src == null) throw const FormatException('Unsupported image');
  final out = applyImageEdit(src, args['spec']! as ImageEditSpec);
  final png = args['png']! as bool;
  final encoded = png ? img.encodePng(out, level: 6) : img.encodeJpg(out, quality: 92);
  final path = args['out']! as String;
  File(path).writeAsBytesSync(encoded, flush: true);
  return path;
}

class ImageEditScreen extends StatefulWidget {
  const ImageEditScreen({
    super.key,
    required this.path,
    this.initialMode = ImageEditMode.crop,
    this.cropOnly = false,
    this.initialTurns = 0,
    this.initialCrop,
  });
  final String path;
  final ImageEditMode initialMode;

  /// Only choose a crop rectangle: [Navigator.pop] returns a [Rect]
  /// (normalized) instead of processing the image.
  final bool cropOnly;
  final int initialTurns;
  final Rect? initialCrop;

  @override
  State<ImageEditScreen> createState() => _ImageEditScreenState();
}

enum _Aspect { free, square, portrait, landscape, a4 }

class _ImageEditScreenState extends State<ImageEditScreen> {
  ui.Image? _image;
  bool _failed = false;
  late ImageEditMode _mode = widget.cropOnly ? ImageEditMode.crop : widget.initialMode;
  late int _turns = widget.initialTurns % 4;
  late Rect _crop = widget.initialCrop ?? const Rect.fromLTWH(0, 0, 1, 1);
  List<Offset> _corners = _defaultCorners;
  ImageFilterKind _filter = ImageFilterKind.original;
  _Aspect _aspect = _Aspect.free;

  static const _defaultCorners = [Offset(0, 0), Offset(1, 0), Offset(1, 1), Offset(0, 1)];

  // Drag state.
  int? _corner; // perspective corner index
  int? _cropHandle; // 0..7 handles, 8 = move

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await File(widget.path).readAsBytes();
      // Preview at screen resolution; EXIF orientation is applied by the codec.
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: 1800, allowUpscaling: false);
      final frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() => _image = frame.image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  /// Size of the image after rotation (pixels).
  Size get _rotatedSize {
    final im = _image!;
    return _turns.isOdd
        ? Size(im.height.toDouble(), im.width.toDouble())
        : Size(im.width.toDouble(), im.height.toDouble());
  }

  void _rotate(int delta) {
    // Rotate the selection with the image so it keeps framing the same area.
    Offset rot(Offset o) => delta == 1 ? Offset(1 - o.dy, o.dx) : Offset(o.dy, 1 - o.dx);
    setState(() {
      _turns = (_turns + delta) % 4;
      _crop = Rect.fromPoints(rot(_crop.topLeft), rot(_crop.bottomRight));
      final c = [for (final o in _corners) rot(o)];
      // Keep the corner order TL, TR, BR, BL after rotation.
      _corners = delta == 1 ? [c[3], c[0], c[1], c[2]] : [c[1], c[2], c[3], c[0]];
      if (_aspect != _Aspect.free) _applyAspect();
    });
  }

  double? get _ratio => switch (_aspect) {
    _Aspect.free => null,
    _Aspect.square => 1,
    _Aspect.portrait => 3 / 4,
    _Aspect.landscape => 4 / 3,
    _Aspect.a4 => 1 / math.sqrt2,
  };

  /// Fits the largest centered crop with the chosen aspect ratio (in pixels).
  void _applyAspect() {
    final ratio = _ratio;
    if (ratio == null || _image == null) return;
    final s = _rotatedSize;
    final cur = Rect.fromLTRB(
      _crop.left * s.width,
      _crop.top * s.height,
      _crop.right * s.width,
      _crop.bottom * s.height,
    );
    var w = cur.width, h = w / ratio;
    if (h > cur.height) {
      h = cur.height;
      w = h * ratio;
    }
    if (w < 20 || h < 20) {
      w = s.width;
      h = w / ratio;
      if (h > s.height) {
        h = s.height;
        w = h * ratio;
      }
    }
    final c = cur.center;
    var r = Rect.fromCenter(center: c, width: w, height: h);
    r = r.shift(
      Offset(
        math.max(0, -r.left) - math.max(0, r.right - s.width),
        math.max(0, -r.top) - math.max(0, r.bottom - s.height),
      ),
    );
    _crop = Rect.fromLTRB(r.left / s.width, r.top / s.height, r.right / s.width, r.bottom / s.height);
  }

  void _reset() => setState(() {
    _crop = const Rect.fromLTWH(0, 0, 1, 1);
    _corners = _defaultCorners;
    _aspect = _Aspect.free;
    _filter = ImageFilterKind.original;
    _turns = widget.cropOnly ? widget.initialTurns % 4 : 0;
  });

  Future<void> _done() async {
    if (widget.cropOnly) {
      Navigator.pop(context, _crop);
      return;
    }
    final spec = ImageEditSpec(quarterTurns: _turns, mode: _mode, crop: _crop, corners: _corners, filter: _filter);
    if (spec.isIdentity) {
      Navigator.pop(context, widget.path);
      return;
    }
    final l = AppLocalizations.of(context);
    final png = p.extension(widget.path).toLowerCase() == '.png' && _filter == ImageFilterKind.original;
    final out = p.join(
      AppPaths.instance.work.path,
      'edit-${DateTime.now().microsecondsSinceEpoch}${png ? '.png' : '.jpg'}',
    );
    final result = await runWithProgress(
      context,
      () => compute(_process, {'in': widget.path, 'out': out, 'spec': spec, 'png': png}),
      message: l.processing,
    );
    if (result != null && mounted) Navigator.pop(context, result);
  }

  // --------------------------------------------------------------- layout

  Rect _imageRect(Size area) {
    final s = _rotatedSize;
    const pad = 28.0;
    final k = math.min((area.width - 2 * pad) / s.width, (area.height - 2 * pad) / s.height);
    final w = s.width * k, h = s.height * k;
    return Rect.fromLTWH((area.width - w) / 2, (area.height - h) / 2, w, h);
  }

  Offset _toNorm(Offset local, Rect r) =>
      Offset(((local.dx - r.left) / r.width).clamp(0.0, 1.0), ((local.dy - r.top) / r.height).clamp(0.0, 1.0));

  Offset _fromNorm(Offset n, Rect r) => Offset(r.left + n.dx * r.width, r.top + n.dy * r.height);

  List<Offset> _cropHandles(Rect r) {
    final c = Rect.fromLTRB(
      r.left + _crop.left * r.width,
      r.top + _crop.top * r.height,
      r.left + _crop.right * r.width,
      r.top + _crop.bottom * r.height,
    );
    return [
      c.topLeft,
      c.topCenter,
      c.topRight,
      c.centerRight,
      c.bottomRight,
      c.bottomCenter,
      c.bottomLeft,
      c.centerLeft,
    ];
  }

  void _onStart(Offset local, Rect r) {
    const hit = 36.0;
    if (_mode == ImageEditMode.perspective) {
      var best = -1;
      var bestD = double.infinity;
      for (var i = 0; i < 4; i++) {
        final d = (_fromNorm(_corners[i], r) - local).distance;
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      _corner = bestD <= hit * 1.5 ? best : null;
    } else {
      final hs = _cropHandles(r);
      var best = -1;
      var bestD = double.infinity;
      for (var i = 0; i < hs.length; i++) {
        // Corner handles win ties over edge handles.
        final d = (hs[i] - local).distance - (i.isEven ? 6 : 0);
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      if (bestD <= hit) {
        _cropHandle = best;
      } else {
        final c = Rect.fromPoints(hs[0], hs[4]);
        _cropHandle = c.contains(local) ? 8 : null;
      }
    }
  }

  void _onUpdate(Offset local, Offset delta, Rect r) {
    if (_corner != null) {
      setState(() {
        _corners = List.of(_corners)..[_corner!] = _toNorm(local, r);
      });
      return;
    }
    final h = _cropHandle;
    if (h == null) return;
    final dn = Offset(delta.dx / r.width, delta.dy / r.height);
    var c = _crop;
    const minSize = 0.05;
    if (h == 8) {
      var dx = dn.dx, dy = dn.dy;
      dx = dx.clamp(-c.left, 1 - c.right);
      dy = dy.clamp(-c.top, 1 - c.bottom);
      setState(() => _crop = c.shift(Offset(dx, dy)));
      return;
    }
    var l = c.left, t = c.top, rr = c.right, b = c.bottom;
    final n = _toNorm(local, r);
    if (h == 0 || h == 6 || h == 7) l = math.min(n.dx, rr - minSize);
    if (h == 2 || h == 3 || h == 4) rr = math.max(n.dx, l + minSize);
    if (h == 0 || h == 1 || h == 2) t = math.min(n.dy, b - minSize);
    if (h == 4 || h == 5 || h == 6) b = math.max(n.dy, t + minSize);
    final ratio = _ratio;
    if (ratio != null) {
      // Keep the aspect ratio (in pixels): adjust the dependent side.
      final s = _rotatedSize;
      final pxW = (rr - l) * s.width;
      final pxH = (b - t) * s.height;
      final vertical = h == 1 || h == 5;
      if (vertical) {
        final w = pxH * ratio / s.width;
        final cx = (l + rr) / 2;
        l = cx - w / 2;
        rr = cx + w / 2;
      } else {
        final hh = pxW / ratio / s.height;
        if (h == 0 || h == 2 || h == 1) {
          t = b - hh;
        } else {
          b = t + hh;
        }
      }
      if (l < 0 || rr > 1 || t < 0 || b > 1) return;
    }
    setState(() => _crop = Rect.fromLTRB(l, t, rr, b));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: const Color(0xFF15171A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF15171A),
        foregroundColor: Colors.white,
        title: Text(widget.cropOnly ? l.crop : l.editImage),
        leading: IconButton(
          tooltip: l.actionCancel,
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: _reset,
            style: TextButton.styleFrom(foregroundColor: Colors.white70),
            child: Text(l.reset),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.icon(
              onPressed: _image == null ? null : _done,
              icon: const Icon(Icons.check),
              label: Text(l.actionDone),
            ),
          ),
        ],
      ),
      body: _failed
          ? Center(
              child: Text(l.errorOpenFile, style: const TextStyle(color: Colors.white)),
            )
          : _image == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, cons) {
                      final area = Size(cons.maxWidth, cons.maxHeight);
                      final r = _imageRect(area);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (d) => _onStart(d.localPosition, r),
                        onPanUpdate: (d) => _onUpdate(d.localPosition, d.delta, r),
                        onPanEnd: (_) {
                          _corner = null;
                          _cropHandle = null;
                        },
                        child: CustomPaint(
                          size: area,
                          painter: _EditPainter(
                            image: _image!,
                            turns: _turns,
                            rect: r,
                            mode: _mode,
                            crop: _crop,
                            corners: _corners,
                            filter: _filter,
                            accent: cs.primary,
                            activeCorner: _corner,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    _mode == ImageEditMode.crop ? l.cropHint : l.perspectiveHint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70),
                  ),
                ),
                _controls(l),
              ],
            ),
    );
  }

  Widget _controls(AppLocalizations l) {
    const fg = Colors.white;
    return SafeArea(
      top: false,
      child: Theme(
        data: Theme.of(context)
            .copyWith(colorScheme: Theme.of(context).colorScheme.copyWith(brightness: Brightness.dark)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_mode == ImageEditMode.crop)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (a, label) in [
                        (_Aspect.free, l.aspectFree),
                        (_Aspect.square, '1:1'),
                        (_Aspect.portrait, '3:4'),
                        (_Aspect.landscape, '4:3'),
                        (_Aspect.a4, 'A4'),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: _aspect == a,
                            onSelected: (_) => setState(() {
                              _aspect = a;
                              _applyAspect();
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              if (!widget.cropOnly) const SizedBox(height: 6),
              if (!widget.cropOnly)
                Row(
                  children: [
                    Expanded(
                      child: SegmentedButton<ImageEditMode>(
                        style: SegmentedButton.styleFrom(foregroundColor: fg),
                        segments: [
                          ButtonSegment(value: ImageEditMode.crop, icon: const Icon(Icons.crop), label: Text(l.crop)),
                          ButtonSegment(
                            value: ImageEditMode.perspective,
                            icon: const Icon(Icons.crop_free),
                            label: Text(l.perspective),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (s) => setState(() => _mode = s.first),
                      ),
                    ),
                    IconButton(
                      tooltip: l.rotateLeft,
                      color: fg,
                      icon: const Icon(Icons.rotate_left),
                      onPressed: () => _rotate(3),
                    ),
                    IconButton(
                      tooltip: l.rotateRight,
                      color: fg,
                      icon: const Icon(Icons.rotate_right),
                      onPressed: () => _rotate(1),
                    ),
                    PopupMenuButton<ImageFilterKind>(
                      tooltip: l.filter,
                      initialValue: _filter,
                      icon: const Icon(Icons.filter_b_and_w_outlined, color: fg),
                      onSelected: (f) => setState(() => _filter = f),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: ImageFilterKind.original, child: Text(l.filterOriginal)),
                        PopupMenuItem(value: ImageFilterKind.gray, child: Text(l.filterGray)),
                        PopupMenuItem(value: ImageFilterKind.document, child: Text(l.filterDocument)),
                      ],
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Color matrices matching [applyImageEdit]'s filters (for the preview).
ColorFilter? previewFilter(ImageFilterKind f) {
  const g = [0.299, 0.587, 0.114];
  switch (f) {
    case ImageFilterKind.original:
      return null;
    case ImageFilterKind.gray:
      return ColorFilter.matrix([
        g[0], g[1], g[2], 0, 0, //
        g[0], g[1], g[2], 0, 0,
        g[0], g[1], g[2], 0, 0,
        0, 0, 0, 1, 0,
      ]);
    case ImageFilterKind.document:
      const c = 1.5;
      const off = (1 - c) * 128 + 12;
      return ColorFilter.matrix([
        g[0] * c, g[1] * c, g[2] * c, 0, off, //
        g[0] * c, g[1] * c, g[2] * c, 0, off,
        g[0] * c, g[1] * c, g[2] * c, 0, off,
        0, 0, 0, 1, 0,
      ]);
  }
}

class _EditPainter extends CustomPainter {
  _EditPainter({
    required this.image,
    required this.turns,
    required this.rect,
    required this.mode,
    required this.crop,
    required this.corners,
    required this.filter,
    required this.accent,
    required this.activeCorner,
  });

  final ui.Image image;
  final int turns;
  final Rect rect;
  final ImageEditMode mode;
  final Rect crop;
  final List<Offset> corners;
  final ImageFilterKind filter;
  final Color accent;
  final int? activeCorner;

  Offset _pt(Offset n) => Offset(rect.left + n.dx * rect.width, rect.top + n.dy * rect.height);

  @override
  void paint(Canvas canvas, Size size) {
    // Image, rotated around the target rect's center.
    canvas.save();
    canvas.translate(rect.center.dx, rect.center.dy);
    canvas.rotate(turns * math.pi / 2);
    final w = turns.isOdd ? rect.height : rect.width;
    final h = turns.isOdd ? rect.width : rect.height;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    final cf = previewFilter(filter);
    if (cf != null) paint.colorFilter = cf;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      paint,
    );
    canvas.restore();

    final shade = Paint()..color = const Color(0x99000000);
    final line = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final knob = Paint()..color = Colors.white;
    final knobBorder = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    if (mode == ImageEditMode.crop) {
      final c = Rect.fromPoints(_pt(crop.topLeft), _pt(crop.bottomRight));
      final outside = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect)
        ..addRect(c);
      canvas.drawPath(outside, shade);
      canvas.drawRect(c, line);
      // Rule-of-thirds grid.
      final grid = Paint()
        ..color = Colors.white38
        ..strokeWidth = 1;
      for (var i = 1; i < 3; i++) {
        canvas.drawLine(Offset(c.left + c.width * i / 3, c.top), Offset(c.left + c.width * i / 3, c.bottom), grid);
        canvas.drawLine(Offset(c.left, c.top + c.height * i / 3), Offset(c.right, c.top + c.height * i / 3), grid);
      }
      final thick = Paint()
        ..color = Colors.white
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      const len = 18.0;
      for (final (corner, dx, dy) in [
        (c.topLeft, 1.0, 1.0),
        (c.topRight, -1.0, 1.0),
        (c.bottomRight, -1.0, -1.0),
        (c.bottomLeft, 1.0, -1.0),
      ]) {
        canvas.drawLine(corner, corner + Offset(len * dx, 0), thick);
        canvas.drawLine(corner, corner + Offset(0, len * dy), thick);
      }
      for (final m in [c.topCenter, c.bottomCenter, c.centerLeft, c.centerRight]) {
        canvas.drawCircle(m, 6, knob);
      }
    } else {
      final pts = [for (final o in corners) _pt(o)];
      final quad = Path()..addPolygon(pts, true);
      final outside = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect)
        ..addPath(quad, Offset.zero);
      canvas.drawPath(outside, shade);
      canvas.drawPath(
        quad,
        Paint()
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      for (var i = 0; i < 4; i++) {
        final r = i == activeCorner ? 15.0 : 12.0;
        canvas.drawCircle(pts[i], r, knob);
        canvas.drawCircle(pts[i], r, knobBorder);
      }
      // Magnifier for the corner being dragged, so it can be placed precisely.
      if (activeCorner != null) {
        final target = pts[activeCorner!];
        const lr = 52.0;
        var center = target + const Offset(0, -90);
        if (center.dy - lr < 0) center = target + const Offset(0, 90);
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: center, radius: lr)));
        canvas.drawColor(Colors.black, BlendMode.src);
        canvas.translate(center.dx, center.dy);
        canvas.scale(3);
        canvas.translate(-target.dx, -target.dy);
        canvas.save();
        canvas.translate(rect.center.dx, rect.center.dy);
        canvas.rotate(turns * math.pi / 2);
        canvas.drawImageRect(
          image,
          Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          paint,
        );
        canvas.restore();
        canvas.drawPath(
          quad,
          Paint()
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        canvas.restore();
        canvas.drawCircle(center, lr, line..strokeWidth = 2);
        canvas.drawLine(center - const Offset(8, 0), center + const Offset(8, 0), line);
        canvas.drawLine(center - const Offset(0, 8), center + const Offset(0, 8), line);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _EditPainter old) => true;
}
