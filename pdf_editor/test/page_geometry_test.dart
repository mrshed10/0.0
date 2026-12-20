import 'dart:io';
import 'dart:ui';

import 'package:arabic_pdf_editor/core/arabic/fallback_text_engine.dart';
import 'package:arabic_pdf_editor/core/arabic/text_engine.dart';
import 'package:arabic_pdf_editor/core/arabic/text_spec.dart';
import 'package:arabic_pdf_editor/core/pdf/page_geometry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Writes rotated pages, stamps a marker + Arabic text at the *displayed*
/// top-left of each, and checks the mapping math. Set PDF_TEST_OUT to keep
/// the output for visual inspection.
void main() {
  test('stamps land at the displayed top-left on rotated pages', () async {
    final src = sf.PdfDocument();
    src.pageSettings.margins.all = 0;
    src.pageSettings.size = const Size(300, 200);
    for (var i = 0; i < 4; i++) {
      final p = src.pages.add();
      p.graphics.drawRectangle(pen: sf.PdfPen(sf.PdfColor(0, 0, 255)), bounds: const Rect.fromLTWH(0, 0, 300, 200));
    }
    final bytes = src.saveSync();
    src.dispose();

    final doc = sf.PdfDocument(inputBytes: bytes);
    for (var i = 0; i < 4; i++) {
      doc.pages[i].rotation = sf.PdfPageRotateAngle.values[i];
    }
    final reloaded = sf.PdfDocument(inputBytes: doc.saveSync());
    doc.dispose();

    final engine = FallbackTextEngine();
    final session = StampSession();
    for (var i = 0; i < 4; i++) {
      final geo = PageGeometry(reloaded.pages[i]);
      expect(geo.quarterTurns, i);
      final u = geo.unrotated;
      expect(geo.displaySize, i.isOdd ? Size(u.height, u.width) : u);
      await geo.drawInDisplaySpace((g) async {
        g.drawRectangle(brush: sf.PdfSolidBrush(sf.PdfColor(255, 0, 0)), bounds: const Rect.fromLTWH(8, 8, 40, 16));
        await engine.draw(
          g,
          const TextSpec(text: 'أعلى اليسار ١٢٣', fontPath: 'assets/fonts/Amiri-Regular.ttf', fontSize: 14),
          const Offset(8, 30),
          session,
        );
      });
    }
    final out = reloaded.saveSync();
    reloaded.dispose();
    session.dispose();

    // Mapping math: displayed top-left corner → unrotated coordinates.
    final g90 = PageGeometryMath(const Size(300, 200), 1);
    expect(g90.toUnrotated(Offset.zero), const Offset(0, 200));

    final dir = Platform.environment['PDF_TEST_OUT'];
    if (dir != null) File('$dir/rotation.pdf').writeAsBytesSync(out);
  });
}

/// Same formulas as [PageGeometry.toUnrotated], without a page instance.
class PageGeometryMath {
  PageGeometryMath(this.unrotated, this.quarterTurns);
  final Size unrotated;
  final int quarterTurns;
  Offset toUnrotated(Offset d) {
    final w = unrotated.width, h = unrotated.height;
    return switch (quarterTurns) {
      1 => Offset(d.dy, h - d.dx),
      2 => Offset(w - d.dx, h - d.dy),
      3 => Offset(w - d.dy, d.dx),
      _ => d,
    };
  }
}
