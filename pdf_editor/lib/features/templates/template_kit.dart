import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/overlay_items.dart';
import '../../core/storage/app_paths.dart';
import '../editor/studio_project.dart';

/// Choices made before a template is generated.
class TemplateStyle {
  const TemplateStyle({
    required this.arabic,
    required this.accent,
    required this.headingFont,
    required this.bodyFont,
    this.logoPath,
  });

  /// Content language and direction (Arabic = RTL layout, mirrored).
  final bool arabic;
  final Color accent;
  final String headingFont;
  final String bodyFont;

  /// Placeholder logo image (replace it in the editor).
  final String? logoPath;

  /// Light tint of the accent for table headers and boxes.
  Color get tint => Color.lerp(accent, const Color(0xFFFFFFFF), 0.86)!;

  /// A darker accent for text on white.
  Color get deep => Color.lerp(accent, const Color(0xFF000000), 0.25)!;

  String t(String ar, String en) => arabic ? ar : en;
}

/// Small layout DSL: coordinates are measured from the *start* edge (right
/// in Arabic, left in English), so one definition gives both mirrored
/// layouts. Units are PDF points.
class TemplateCanvas {
  TemplateCanvas(this.style, this.pageSize);

  final TemplateStyle style;
  final Size pageSize;
  int page = 1;
  final _uuid = const Uuid();

  final background = <OverlayItem>[];
  final content = <OverlayItem>[];

  static const ink = Color(0xFF212121);
  static const muted = Color(0xFF616161);
  static const rule = Color(0xFFBDBDBD);

  double _x(double x, double w) => style.arabic ? pageSize.width - x - w : x;

  String _id() => _uuid.v4();

  TextItem text(
    String s,
    double x,
    double y,
    double w, {
    double size = 11,
    bool bold = false,
    Color color = ink,
    bool heading = false,
    TextAlignX align = TextAlignX.start,
    double lineHeight = 1.25,
    double letterSpacing = 0,
  }) {
    final item = TextItem(
      id: _id(),
      page: page,
      position: Offset(_x(x, w), y),
      width: w,
      text: s,
      fontId: heading ? style.headingFont : style.bodyFont,
      fontSize: size,
      bold: bold,
      color: color,
      align: align,
      direction: style.arabic ? TextDir.rtl : TextDir.ltr,
      lineHeight: lineHeight,
      letterSpacing: letterSpacing,
    );
    content.add(item);
    return item;
  }

  /// Filled / outlined rectangle; [back] puts it on the background layer.
  ShapeItem box(
    double x,
    double y,
    double w,
    double h, {
    Color? fill,
    Color? stroke,
    double strokeWidth = 1,
    bool back = true,
    ShapeKind shape = ShapeKind.rectangle,
    bool dashed = false,
  }) {
    final left = _x(x, w);
    final item = ShapeItem(
      id: _id(),
      page: page,
      shape: shape,
      start: Offset(left, y),
      end: Offset(left + w, y + h),
      strokeColor: stroke ?? fill ?? ink,
      fillColor: fill,
      strokeWidth: stroke == null ? 0.1 : strokeWidth,
      dashed: dashed,
    );
    (back ? background : content).add(item);
    return item;
  }

  ShapeItem line(
    double x1,
    double y1,
    double x2,
    double y2, {
    Color color = rule,
    double width = 0.8,
    bool back = true,
  }) {
    final a = style.arabic ? pageSize.width - x1 : x1;
    final b = style.arabic ? pageSize.width - x2 : x2;
    final item = ShapeItem(
      id: _id(),
      page: page,
      shape: ShapeKind.line,
      start: Offset(a, y1),
      end: Offset(b, y2),
      strokeColor: color,
      strokeWidth: width,
    );
    (back ? background : content).add(item);
    return item;
  }

  /// The placeholder logo (an image item the user replaces).
  void logo(double x, double y, double size) {
    final path = style.logoPath;
    if (path == null) return;
    content.add(ImageItem(id: _id(), page: page, rect: Rect.fromLTWH(_x(x, size), y, size, size), imagePath: path));
  }

  /// A row of cells; [widths] from the start edge, text aligned per column.
  void row(
    List<String> cells,
    double x,
    double y,
    List<double> widths, {
    double size = 10,
    bool bold = false,
    Color color = ink,
    List<TextAlignX>? aligns,
  }) {
    var cx = x;
    for (var i = 0; i < cells.length; i++) {
      text(
        cells[i],
        cx + 4,
        y,
        widths[i] - 8,
        size: size,
        bold: bold,
        color: color,
        align: aligns?[i] ?? TextAlignX.start,
      );
      cx += widths[i];
    }
  }

  List<StudioLayer> layers(String backgroundName, String contentName) => [
    StudioLayer(backgroundName, background),
    StudioLayer(contentName, content),
  ];
}

/// Renders the "your logo" placeholder into the assets folder.
Future<String> renderLogoPlaceholder(String label, Color accent) async {
  const px = 360.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final r = RRect.fromRectAndRadius(const Rect.fromLTWH(8, 8, px - 16, px - 16), const Radius.circular(48));
  canvas.drawRRect(r, Paint()..color = Color.lerp(accent, const Color(0xFFFFFFFF), 0.82)!);
  canvas.drawRRect(
    r,
    Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10,
  );
  final tp = TextPainter(
    text: TextSpan(
      text: label,
      style: TextStyle(
        fontFamily: FontManager.instance.byId('cairo').family,
        fontSize: 64,
        fontWeight: FontWeight.w700,
        color: accent,
      ),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
  )..layout(maxWidth: px - 40);
  tp.paint(canvas, Offset((px - tp.width) / 2, (px - tp.height) / 2));
  tp.dispose();
  final picture = recorder.endRecording();
  final image = await picture.toImage(px.toInt(), px.toInt());
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final path = p.join(AppPaths.instance.assets.path, 'logo-${const Uuid().v4()}.png');
  await File(path).writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return path;
}
