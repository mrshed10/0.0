import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:pdfrx/pdfrx.dart' as rx;

import '../storage/app_paths.dart';
import 'pdf_input.dart';

class CoverResult {
  CoverResult({this.coverPath, this.pageCount, this.encrypted = false});
  final String? coverPath;
  final int? pageCount;
  final bool encrypted;
}

enum ExportImageFormat { jpg, png }

/// Rendering with PDFium (via pdfrx): covers and page → image export.
class PdfRenderService {
  /// Opens [input] with its password. The password is offered once: a wrong
  /// one fails with [rx.PdfPasswordException] (there is no guessing).
  static Future<rx.PdfDocument> open(PdfInput input) {
    var offered = false;
    return rx.PdfDocument.openFile(
      input.path,
      passwordProvider: input.password == null
          ? null
          : () {
              if (offered) return null;
              offered = true;
              return input.password;
            },
      useProgressiveLoading: false,
    );
  }

  /// Renders page 1 into a PNG used as the file's cover.
  static Future<CoverResult> generateCover(String path, String id, {String? password, int width = 480}) async {
    rx.PdfDocument? doc;
    try {
      doc = await open(PdfInput(path, password: password));
    } on rx.PdfPasswordException {
      return CoverResult(encrypted: true);
    } catch (_) {
      return CoverResult();
    }
    try {
      if (doc.pages.isEmpty) return CoverResult(pageCount: 0);
      final page = doc.pages.first;
      final height = (width * page.height / page.width).round().clamp(1, width * 4);
      final rendered = await page.render(
        fullWidth: width.toDouble(),
        fullHeight: height.toDouble(),
        width: width,
        height: height,
        backgroundColor: 0xFFFFFFFF,
      );
      if (rendered == null) return CoverResult(pageCount: doc.pages.length);
      final png = await _toPng(rendered);
      final target = p.join(AppPaths.instance.covers.path, '${id}_${DateTime.now().millisecondsSinceEpoch}.png');
      await File(target).writeAsBytes(png, flush: true);
      // Remove previous auto covers of this item.
      for (final f in AppPaths.instance.covers.listSync()) {
        final name = p.basename(f.path);
        if (name.startsWith('${id}_') && !name.contains('_custom_') && f.path != target) {
          try {
            f.deleteSync();
          } catch (_) {}
        }
      }
      return CoverResult(coverPath: target, pageCount: doc.pages.length, encrypted: doc.isEncrypted);
    } finally {
      await doc.dispose();
    }
  }

  static Future<Uint8List> _toPng(rx.PdfImage rendered) async {
    try {
      final image = await rendered.createImage();
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        return data!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    } finally {
      rendered.dispose();
    }
  }

  /// Renders [pageNumber] at [dpi] into raw BGRA pixels.
  static Future<rx.PdfImage?> renderPage(rx.PdfPage page, double dpi, {int maxPixels = 6000}) {
    var scale = dpi / 72.0;
    final longest = (page.width > page.height ? page.width : page.height) * scale;
    if (longest > maxPixels) scale *= maxPixels / longest;
    final w = (page.width * scale).round();
    final h = (page.height * scale).round();
    return page.render(
      fullWidth: w.toDouble(),
      fullHeight: h.toDouble(),
      width: w,
      height: h,
      backgroundColor: 0xFFFFFFFF,
    );
  }

  /// Exports [pages] (1-based) as images into a new folder; returns the files.
  /// [exactPixels] renders every page to that exact size instead of [dpi]
  /// (e.g. 2480 × 3508 for A4 at 300 DPI).
  static Future<List<File>> exportImages(
    PdfInput input, {
    required List<int> pages,
    required ExportImageFormat format,
    double dpi = 150,
    int jpegQuality = 90,
    ({int width, int height})? exactPixels,
    void Function(int done, int total)? onProgress,
  }) async {
    final doc = await open(input);
    final base = p.basenameWithoutExtension(input.path);
    final dir = Directory(AppPaths.uniquePath(AppPaths.instance.exports, base));
    await dir.create(recursive: true);
    final out = <File>[];
    try {
      for (var i = 0; i < pages.length; i++) {
        final page = doc.pages[pages[i] - 1];
        final rendered = exactPixels == null
            ? await renderPage(page, dpi)
            : await page.render(
                fullWidth: exactPixels.width.toDouble(),
                fullHeight: exactPixels.height.toDouble(),
                width: exactPixels.width,
                height: exactPixels.height,
                backgroundColor: 0xFFFFFFFF,
              );
        if (rendered == null) continue;
        Uint8List bytes;
        if (format == ExportImageFormat.png) {
          bytes = await _toPng(rendered);
        } else {
          bytes = await encodeJpegFromBgra(rendered.pixels, rendered.width, rendered.height, jpegQuality);
          rendered.dispose();
        }
        final f = File(p.join(dir.path, '${base}_${pages[i]}.${format.name}'));
        await f.writeAsBytes(bytes, flush: true);
        out.add(f);
        onProgress?.call(i + 1, pages.length);
      }
    } finally {
      await doc.dispose();
    }
    return out;
  }

  /// JPEG-encodes BGRA pixels on a background isolate.
  static Future<Uint8List> encodeJpegFromBgra(Uint8List bgra, int width, int height, int quality) =>
      compute(_encodeJpeg, (bgra, width, height, quality));
}

Uint8List _encodeJpeg((Uint8List, int, int, int) a) {
  final (bgra, width, height, quality) = a;
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: bgra.buffer,
    bytesOffset: bgra.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.bgra,
  );
  return img.encodeJpg(image, quality: quality);
}
