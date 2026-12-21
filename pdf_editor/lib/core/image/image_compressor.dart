import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

/// Output formats of the image compressor.
enum ImgFormat {
  jpg('jpg', 'image/jpeg', 'JPG'),
  png('png', 'image/png', 'PNG'),
  webp('webp', 'image/webp', 'WebP');

  const ImgFormat(this.ext, this.mime, this.label);
  final String ext;
  final String mime;
  final String label;

  static ImgFormat? ofPath(String path) {
    final e = path.toLowerCase().split('.').last;
    return switch (e) {
      'jpg' || 'jpeg' => jpg,
      'png' => png,
      'webp' => webp,
      _ => null,
    };
  }
}

class CompressResult {
  const CompressResult(this.bytes, this.width, this.height, this.format, {this.quality, this.fits = true});
  final Uint8List bytes;
  final int width;
  final int height;
  final ImgFormat format;

  /// Quality used (null for lossless PNG).
  final int? quality;

  /// False when even the smallest attempt is above the target size.
  final bool fits;

  int get length => bytes.length;
}

/// Common upload limits (bytes) offered as quick buttons.
const kImageSizePresets = <int>[100 * 1024, 250 * 1024, 500 * 1024, 1024 * 1024];

/// Encodes one picture at a given longest side and quality.
typedef ImageEncodeFn = Future<CompressResult> Function(int maxSide, int quality);

/// Offline image compressor: JPEG and WebP use Android's fast encoders
/// (a pure-Dart JPEG encoder elsewhere); PNG is encoded in Dart, with
/// optional 256-colour palette reduction.
class ImageCompressor {
  ImageCompressor(this.source);

  final Uint8List source;

  static const _channel = MethodChannel('arabic_pdf/image');

  /// Tests use the pure-Dart path.
  static bool forceFallback = false;

  static bool get _native => !forceFallback && !kIsWeb && Platform.isAndroid;

  /// WebP needs the Android encoder.
  static bool get webpSupported => _native;

  /// Width and height of [bytes] (header only), or null if not an image.
  static (int, int)? dimensions(Uint8List bytes) {
    final info = img.findDecoderForData(bytes)?.startDecode(bytes);
    if (info == null) return null;
    return (info.width, info.height);
  }

  /// Longest side of the source.
  late final int fullSide = () {
    final d = dimensions(source);
    return d == null ? 0 : math.max(d.$1, d.$2);
  }();

  /// One encoding. [quality] 1..100; for PNG, below 100 means palette
  /// (256 colours).
  Future<CompressResult> encode(ImgFormat f, {int quality = 85, int? maxSide}) async {
    final side = maxSide ?? fullSide;
    if (f != ImgFormat.png && _native) {
      final r = await _channel.invokeMapMethod<String, Object?>('encode', {
        'bytes': source,
        'format': f.ext,
        'quality': quality,
        'maxSide': side,
      });
      return CompressResult(r!['bytes']! as Uint8List, r['width']! as int, r['height']! as int, f, quality: quality);
    }
    if (f == ImgFormat.webp) throw UnsupportedError('WebP encoding needs Android');
    final r = await compute(_dartEncode, (source, f.index, quality, side));
    return CompressResult(r.$1, r.$2, r.$3, f, quality: f == ImgFormat.png && quality >= 100 ? null : quality);
  }

  /// Finds the best quality / size whose output is at most [target] bytes.
  Future<CompressResult> toTarget(ImgFormat f, int target) =>
      searchTarget(f, target, fullSide, (side, q) => encode(f, quality: q, maxSide: side));

  Future<void> release() async {
    if (_native) await _channel.invokeMethod<void>('release');
  }
}

/// The size search, separate from the encoders so it can be tested:
/// lossy formats binary-search the quality (35..92), then shrink the picture
/// by 20% steps when even the lowest quality is too big. PNG tries lossless,
/// then a palette, then shrinks.
Future<CompressResult> searchTarget(ImgFormat f, int target, int fullSide, ImageEncodeFn enc) async {
  var side = math.min(fullSide, 4096);
  CompressResult? smallest;
  void note(CompressResult r) {
    if (smallest == null || r.length < smallest!.length) smallest = r;
  }

  for (var step = 0; step < 14 && side >= 48; step++) {
    if (f == ImgFormat.png) {
      final lossless = await enc(side, 100);
      if (lossless.length <= target) return lossless;
      final palette = await enc(side, 80);
      note(palette);
      if (palette.length <= target) return palette;
    } else {
      var lo = 35, hi = 92;
      final low = await enc(side, lo);
      note(low);
      if (low.length <= target) {
        var best = low;
        final top = await enc(side, hi);
        if (top.length <= target) return top;
        // Invariant: lo fits, hi does not.
        while (hi - lo > 4) {
          final mid = (lo + hi) ~/ 2;
          final r = await enc(side, mid);
          if (r.length <= target) {
            lo = mid;
            best = r;
          } else {
            hi = mid;
          }
        }
        return best;
      }
    }
    // Shrink by area roughly in proportion to how far off we are.
    final ratio = target / smallest!.length;
    final factor = ratio < 0.3 ? 0.6 : 0.8;
    side = (side * factor).round();
  }
  final s = smallest!;
  return CompressResult(s.bytes, s.width, s.height, s.format, quality: s.quality, fits: s.length <= target);
}

(Uint8List, int, int) _dartEncode((Uint8List, int, int, int) a) {
  final (bytes, fi, quality, side) = a;
  final f = ImgFormat.values[fi];
  var im = img.decodeImage(bytes);
  if (im == null) throw const FormatException('not an image');
  im = img.bakeOrientation(im);
  final longest = math.max(im.width, im.height);
  if (side > 0 && side < longest) {
    im = im.width >= im.height
        ? img.copyResize(im, width: side, interpolation: img.Interpolation.average)
        : img.copyResize(im, height: side, interpolation: img.Interpolation.average);
  }
  late Uint8List out;
  if (f == ImgFormat.jpg) {
    if (im.hasAlpha) {
      final flat = img.Image(width: im.width, height: im.height);
      img.fill(flat, color: img.ColorRgb8(255, 255, 255));
      im = img.compositeImage(flat, im);
    }
    out = img.encodeJpg(im, quality: quality.clamp(1, 100));
  } else {
    if (quality < 100) im = img.quantize(im, numberOfColors: 256);
    out = img.encodePng(im, level: 9);
  }
  return (out, im.width, im.height);
}
