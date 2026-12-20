import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'text_spec.dart';

/// Draws shaped, bidi-correct text into a Syncfusion [PdfGraphics] with the
/// font embedded in the output file.
abstract class TextEngine {
  String get id;

  /// Whether this engine can run on the current device.
  Future<bool> isAvailable();

  /// Draws [spec] with its top-left corner at [topLeft] (points) and returns
  /// the size of the drawn block.
  ///
  /// Objects that must stay alive until the target document is saved are
  /// registered on [session].
  Future<Size> draw(PdfGraphics graphics, TextSpec spec, Offset topLeft, StampSession session);

  /// Lays out many blocks at once so their fonts are embedded only once in
  /// the target document. Optional: [draw]/[measure] work without it.
  Future<void> prepare(List<TextSpec> specs, StampSession session);

  /// Measures [spec] without drawing.
  Future<Size> measure(TextSpec spec, StampSession session);
}

/// Owns temporary documents/fonts used while stamping one target document.
/// Call [dispose] after the target document has been saved.
class StampSession {
  final List<PdfDocument> _docs = [];
  final Map<String, Object> cache = {};

  void keepAlive(PdfDocument doc) => _docs.add(doc);

  void dispose() {
    for (final d in _docs) {
      d.dispose();
    }
    _docs.clear();
    cache.clear();
  }
}
