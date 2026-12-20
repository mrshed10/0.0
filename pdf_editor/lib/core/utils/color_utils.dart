import 'dart:ui';

/// `#RRGGBB`, or `#RRGGBBAA` (CSS order) when [withAlpha] and the color is
/// not opaque.
String colorToHex(Color c, {bool withAlpha = false}) {
  String h(double v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final rgb = '#${h(c.r)}${h(c.g)}${h(c.b)}'.toUpperCase();
  return withAlpha && c.a < 1 ? '$rgb${h(c.a).toUpperCase()}' : rgb;
}

/// Parses `#RGB`, `#RRGGBB` or `#RRGGBBAA` (the `#` is optional).
Color? parseHexColor(String input) {
  var s = input.trim().replaceFirst('#', '');
  if (!RegExp(r'^[0-9a-fA-F]+$').hasMatch(s)) return null;
  if (s.length == 3) s = s.split('').map((c) => '$c$c').join();
  if (s.length == 6) s = '${s}FF';
  if (s.length != 8) return null;
  final v = int.parse(s, radix: 16);
  final rgba = v & 0xFFFFFFFF;
  return Color.fromARGB(rgba & 0xFF, (rgba >> 24) & 0xFF, (rgba >> 16) & 0xFF, (rgba >> 8) & 0xFF);
}

/// Same RGB, ignoring alpha.
bool sameRgb(Color a, Color b) => (a.toARGB32() & 0xFFFFFF) == (b.toARGB32() & 0xFFFFFF);

/// Black or white, whichever reads better on [c].
Color contrastOn(Color c) => c.computeLuminance() > 0.45 ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
