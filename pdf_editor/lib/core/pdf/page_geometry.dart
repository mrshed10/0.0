import 'dart:ui';

import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Maps between the *displayed* page space (what the user sees, rotation
/// applied, origin top-left) and Syncfusion's unrotated page space.
class PageGeometry {
  PageGeometry(this.page) : unrotated = page.size, quarterTurns = page.rotation.index;

  final sf.PdfPage page;
  final Size unrotated;

  /// Clockwise /Rotate of the page in quarter turns.
  final int quarterTurns;

  Size get displaySize => quarterTurns.isOdd ? Size(unrotated.height, unrotated.width) : unrotated;

  /// Converts a displayed point to unrotated page coordinates.
  Offset toUnrotated(Offset d) {
    final w = unrotated.width, h = unrotated.height;
    switch (quarterTurns) {
      case 1:
        return Offset(d.dy, h - d.dx);
      case 2:
        return Offset(w - d.dx, h - d.dy);
      case 3:
        return Offset(w - d.dy, d.dx);
      default:
        return d;
    }
  }

  Rect rectToUnrotated(Rect r) => Rect.fromPoints(toUnrotated(r.topLeft), toUnrotated(r.bottomRight));

  /// Runs [draw] with the graphics transformed so it can use displayed
  /// coordinates directly.
  Future<T> drawInDisplaySpace<T>(Future<T> Function(sf.PdfGraphics g) draw) async {
    final g = page.graphics;
    final state = g.save();
    final w = unrotated.width, h = unrotated.height;
    switch (quarterTurns) {
      case 1:
        g.translateTransform(0, h);
        g.rotateTransform(-90);
      case 2:
        g.translateTransform(w, h);
        g.rotateTransform(180);
      case 3:
        g.translateTransform(w, 0);
        g.rotateTransform(90);
    }
    try {
      return await draw(g);
    } finally {
      g.restore(state);
    }
  }
}

sf.PdfColor toPdfColor(Color c) =>
    sf.PdfColor((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round(), (c.a * 255).round());
