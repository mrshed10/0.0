import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/color_utils.dart';
import '../../l10n/gen/app_localizations.dart';

/// Supplies the picture the eyedropper samples from (e.g. a capture of the
/// page being edited). Returns null when nothing can be captured.
typedef EyedropperSource = Future<ui.Image?> Function();

/// Captures what a [RepaintBoundary] with [key] currently shows.
EyedropperSource boundarySource(GlobalKey key) => () async {
  final ctx = key.currentContext;
  if (ctx == null) return null;
  final boundary = ctx.findRenderObject();
  if (boundary is! RenderRepaintBoundary) return null;
  final ratio = MediaQuery.maybeDevicePixelRatioOf(ctx) ?? 2;
  return boundary.toImage(pixelRatio: ratio);
};

/// Lets the user choose a picture from the gallery to sample from.
Future<ui.Image?> pickGalleryImage() async {
  final x = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (x == null) return null;
  final codec = await ui.instantiateImageCodec(await x.readAsBytes(), targetWidth: 2000, allowUpscaling: false);
  final frame = await codec.getNextFrame();
  codec.dispose();
  return frame.image;
}

/// Shows [image] full screen with a magnifying loupe; returns the picked
/// color, or null if cancelled. Takes ownership of [image].
Future<Color?> pickColorFromImage(BuildContext context, ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  if (data == null || !context.mounted) {
    image.dispose();
    return null;
  }
  final color = await Navigator.of(context).push<Color>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => EyedropperScreen(image: image, pixels: data),
    ),
  );
  image.dispose();
  return color;
}

class EyedropperScreen extends StatefulWidget {
  const EyedropperScreen({super.key, required this.image, required this.pixels});
  final ui.Image image;
  final ByteData pixels;

  @override
  State<EyedropperScreen> createState() => _EyedropperScreenState();
}

class _EyedropperScreenState extends State<EyedropperScreen> {
  /// Sample point in image pixels.
  late Offset _pt = Offset(widget.image.width / 2, widget.image.height / 2);

  /// Finger position on screen (for the loupe), null when not touching.
  Offset? _finger;

  Color _colorAt(Offset p) {
    final x = p.dx.floor().clamp(0, widget.image.width - 1);
    final y = p.dy.floor().clamp(0, widget.image.height - 1);
    final i = (y * widget.image.width + x) * 4;
    final d = widget.pixels;
    return Color.fromARGB(255, d.getUint8(i), d.getUint8(i + 1), d.getUint8(i + 2));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final color = _colorAt(_pt);
    return Scaffold(
      backgroundColor: const Color(0xFF111111),
      appBar: AppBar(
        title: Text(l.eyedropper),
        backgroundColor: const Color(0xFF111111),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, cons) {
                final iw = widget.image.width.toDouble(), ih = widget.image.height.toDouble();
                final s = math.min(cons.maxWidth / iw, cons.maxHeight / ih);
                final size = Size(iw * s, ih * s);
                final origin = Offset((cons.maxWidth - size.width) / 2, (cons.maxHeight - size.height) / 2);
                void update(Offset local) {
                  final p = (local - origin) / s;
                  setState(() {
                    _finger = local;
                    _pt = Offset(p.dx.clamp(0, iw - 1), p.dy.clamp(0, ih - 1));
                  });
                }

                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => update(d.localPosition),
                  onPanStart: (d) => update(d.localPosition),
                  onPanUpdate: (d) => update(d.localPosition),
                  onPanEnd: (_) => setState(() => _finger = null),
                  onTapUp: (_) => setState(() => _finger = null),
                  child: ClipRect(
                    child: CustomPaint(
                      size: Size(cons.maxWidth, cons.maxHeight),
                      painter: _EyedropperPainter(
                        image: widget.image,
                        origin: origin,
                        scale: s,
                        point: _pt,
                        finger: _finger,
                        color: color,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          Material(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.black26),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(l.eyedropperHint, style: Theme.of(context).textTheme.bodySmall),
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(colorToHex(color), style: Theme.of(context).textTheme.titleMedium),
                          ),
                        ],
                      ),
                    ),
                    TextButton(onPressed: () => Navigator.pop(context), child: Text(l.actionCancel)),
                    const SizedBox(width: 4),
                    FilledButton.icon(
                      onPressed: () => Navigator.pop(context, color),
                      icon: const Icon(Icons.check),
                      label: Text(l.useColor),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EyedropperPainter extends CustomPainter {
  _EyedropperPainter({
    required this.image,
    required this.origin,
    required this.scale,
    required this.point,
    required this.finger,
    required this.color,
  });

  final ui.Image image;
  final Offset origin;
  final double scale;
  final Offset point;
  final Offset? finger;
  final Color color;

  static const _loupe = 56.0; // radius
  static const _zoom = 10.0; // screen pixels per image pixel inside the loupe

  @override
  void paint(Canvas canvas, Size size) {
    final src = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
    final dst = origin & Size(image.width * scale, image.height * scale);
    canvas.drawImageRect(image, src, dst, Paint()..filterQuality = FilterQuality.medium);

    final target = origin + point * scale;
    // Loupe above the finger (below it near the top edge), kept on screen.
    final anchor = finger ?? target;
    var cy = anchor.dy - _loupe - 40;
    if (cy - _loupe < 0) cy = anchor.dy + _loupe + 40;
    final c = Offset(
      anchor.dx.clamp(_loupe, math.max(_loupe, size.width - _loupe)),
      cy.clamp(_loupe, math.max(_loupe, size.height - _loupe)),
    );

    // Crosshair at the sample point.
    final cross = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawCircle(target, 7, cross);
    canvas.drawCircle(target, 8.5, cross..color = Colors.black54);

    // Loupe: magnified pixels around the sample point.
    final circle = Rect.fromCircle(center: c, radius: _loupe);
    canvas.save();
    canvas.clipPath(Path()..addOval(circle));
    final half = _loupe / _zoom;
    final srcRect = Rect.fromCenter(
      center: Offset(point.dx.floorToDouble() + 0.5, point.dy.floorToDouble() + 0.5),
      width: half * 2,
      height: half * 2,
    );
    canvas.drawRect(circle, Paint()..color = const Color(0xFF333333));
    canvas.drawImageRect(image, srcRect, circle, Paint()..filterQuality = FilterQuality.none);
    // Center pixel frame.
    canvas.drawRect(
      Rect.fromCenter(center: c, width: _zoom, height: _zoom),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = contrastOn(color),
    );
    canvas.restore();
    canvas.drawCircle(
      c,
      _loupe,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = color,
    );
    canvas.drawCircle(
      c,
      _loupe + 3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white,
    );
    canvas.drawCircle(
      c,
      _loupe + 4.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black54,
    );
  }

  @override
  bool shouldRepaint(_EyedropperPainter old) =>
      old.point != point || old.finger != finger || old.origin != origin || old.scale != scale;
}
