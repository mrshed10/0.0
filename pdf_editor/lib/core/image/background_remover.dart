import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Options for turning a photo of a signature or stamp into a transparent
/// PNG.
class CutoutOptions {
  const CutoutOptions({this.removeWhite = true, this.sensitivity = 0.5, this.trim = true, this.maxSide = 1600});

  /// Make the white / light paper background transparent.
  final bool removeWhite;

  /// 0..1: higher also removes greyish paper (shadows, beige paper).
  final double sensitivity;

  /// Crop to the visible ink.
  final bool trim;
  final int maxSide;
}

/// Pure-Dart background removal (no AI): pixels lighter than a threshold
/// become transparent, with a soft edge so ink lines stay smooth.
class BackgroundRemover {
  /// [bytes] JPG/PNG/WebP → transparent PNG, or null if not an image.
  static Uint8List? cutout(Uint8List bytes, [CutoutOptions o = const CutoutOptions()]) {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return null;
    var im = img.bakeOrientation(decoded);
    if (im.width > o.maxSide || im.height > o.maxSide) {
      im = im.width >= im.height ? img.copyResize(im, width: o.maxSide) : img.copyResize(im, height: o.maxSide);
    }
    im = im.convert(numChannels: 4);
    if (o.removeWhite) _removeLight(im, o.sensitivity);
    if (o.trim) im = _trim(im);
    return img.encodePng(im, level: 6);
  }

  /// Paper brightness is estimated from the image border, so dim photos of
  /// white paper also work.
  static void _removeLight(img.Image im, double sensitivity) {
    final paper = _paperLuminance(im);
    // Pixels at least this light are fully transparent; a ramp below it.
    final full = (paper - 8 - sensitivity * 60).clamp(90.0, 250.0);
    final ramp = 40.0 + sensitivity * 30;
    for (final px in im) {
      final lum = 0.299 * px.r + 0.587 * px.g + 0.114 * px.b;
      final sat = math.max(px.r, math.max(px.g, px.b)) - math.min(px.r, math.min(px.g, px.b));
      // Coloured ink (blue pen, red stamp) is kept even when light.
      final colourful = sat > 60;
      double alpha;
      if (lum >= full && !colourful) {
        alpha = 0;
      } else if (lum > full - ramp && !colourful) {
        alpha = (full - lum) / ramp;
      } else {
        alpha = 1;
      }
      px.a = (px.a * alpha).round();
    }
  }

  static double _paperLuminance(img.Image im) {
    final values = <double>[];
    final stepX = math.max(1, im.width ~/ 40), stepY = math.max(1, im.height ~/ 40);
    void sample(int x, int y) {
      final px = im.getPixel(x, y);
      values.add(0.299 * px.r + 0.587 * px.g + 0.114 * px.b);
    }

    for (var x = 0; x < im.width; x += stepX) {
      sample(x, 0);
      sample(x, im.height - 1);
    }
    for (var y = 0; y < im.height; y += stepY) {
      sample(0, y);
      sample(im.width - 1, y);
    }
    values.sort();
    // Median border brightness; never below mid grey.
    return math.max(150, values[values.length ~/ 2]);
  }

  static img.Image _trim(img.Image im) {
    var minX = im.width, minY = im.height, maxX = -1, maxY = -1;
    for (final px in im) {
      if (px.a > 24) {
        if (px.x < minX) minX = px.x;
        if (px.x > maxX) maxX = px.x;
        if (px.y < minY) minY = px.y;
        if (px.y > maxY) maxY = px.y;
      }
    }
    if (maxX < 0) return im;
    const pad = 6;
    minX = math.max(0, minX - pad);
    minY = math.max(0, minY - pad);
    maxX = math.min(im.width - 1, maxX + pad);
    maxY = math.min(im.height - 1, maxY + pad);
    return img.copyCrop(im, x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1);
  }
}
