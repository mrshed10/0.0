import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/color_utils.dart';
import '../../l10n/gen/app_localizations.dart';
import 'color_store.dart';
import 'eyedropper.dart';

/// Material-style preset palette: one row per hue family, light → dark.
const kPresetRows = <List<Color>>[
  [Color(0xFFFFFFFF), Color(0xFFE0E0E0), Color(0xFF9E9E9E), Color(0xFF616161), Color(0xFF212121), Color(0xFF000000)],
  [Color(0xFFFFCDD2), Color(0xFFEF9A9A), Color(0xFFE53935), Color(0xFFD32F2F), Color(0xFFB71C1C), Color(0xFF7F0000)],
  [Color(0xFFF8BBD0), Color(0xFFF06292), Color(0xFFE91E63), Color(0xFFC2185B), Color(0xFF880E4F), Color(0xFF560027)],
  [Color(0xFFE1BEE7), Color(0xFFBA68C8), Color(0xFF9C27B0), Color(0xFF7B1FA2), Color(0xFF4A148C), Color(0xFF12005E)],
  [Color(0xFFC5CAE9), Color(0xFF7986CB), Color(0xFF3F51B5), Color(0xFF303F9F), Color(0xFF1A237E), Color(0xFF0D2A6B)],
  [Color(0xFFBBDEFB), Color(0xFF64B5F6), Color(0xFF2196F3), Color(0xFF1565C0), Color(0xFF0D47A1), Color(0xFF002171)],
  [Color(0xFFB2EBF2), Color(0xFF4DD0E1), Color(0xFF00BCD4), Color(0xFF0097A7), Color(0xFF006064), Color(0xFF00363A)],
  [Color(0xFFC8E6C9), Color(0xFF81C784), Color(0xFF4CAF50), Color(0xFF2E7D32), Color(0xFF1B5E20), Color(0xFF003300)],
  [Color(0xFFF0F4C3), Color(0xFFDCE775), Color(0xFFCDDC39), Color(0xFF8BC34A), Color(0xFF689F38), Color(0xFF33691E)],
  [Color(0xFFFFF9C4), Color(0xFFFFF176), Color(0xFFFFEB3B), Color(0xFFFFC107), Color(0xFFFFA000), Color(0xFFFF6F00)],
  [Color(0xFFFFE0B2), Color(0xFFFFB74D), Color(0xFFFF9800), Color(0xFFF57C00), Color(0xFFE65100), Color(0xFFBF360C)],
  [Color(0xFFD7CCC8), Color(0xFFA1887F), Color(0xFF795548), Color(0xFF5D4037), Color(0xFF3E2723), Color(0xFF1B0000)],
];

/// Opens the unified color editor (spectrum, RGB, swatches, opacity, hex,
/// recent and saved colors, eyedropper). Returns null when cancelled.
///
/// [eyedropper] samples from something on screen (e.g. the page being
/// edited); the eyedropper can always sample from a gallery image too.
Future<Color?> showColorEditor(
  BuildContext context, {
  required Color initial,
  bool allowAlpha = true,
  EyedropperSource? eyedropper,
}) async {
  var current = initial;
  final original = initial;
  while (true) {
    if (!context.mounted) return null;
    final result = await showModalBottomSheet<ColorEditorResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
        child: ColorEditor(
          original: original,
          initial: current,
          allowAlpha: allowAlpha,
          hasScreenSource: eyedropper != null,
          onResult: (r) => Navigator.pop(ctx, r),
        ),
      ),
    );
    if (result == null || !context.mounted) return null;
    switch (result.action) {
      case ColorEditorAction.done:
        ColorStore.instance.addRecent(result.color);
        return result.color;
      case ColorEditorAction.screen:
      case ColorEditorAction.gallery:
        current = result.color;
        final image = result.action == ColorEditorAction.screen ? await eyedropper!() : await pickGalleryImage();
        if (image == null || !context.mounted) continue;
        final picked = await pickColorFromImage(context, image);
        if (picked != null) current = picked.withValues(alpha: allowAlpha ? current.a : 1);
    }
  }
}

enum ColorEditorAction { done, screen, gallery }

class ColorEditorResult {
  const ColorEditorResult(this.action, this.color);
  final ColorEditorAction action;
  final Color color;
}

enum _Mode { spectrum, rgb, swatches }

/// The editor body (used inside [showColorEditor]'s sheet).
class ColorEditor extends StatefulWidget {
  const ColorEditor({
    super.key,
    required this.original,
    required this.initial,
    required this.onResult,
    this.allowAlpha = true,
    this.hasScreenSource = false,
  });

  final Color original;
  final Color initial;
  final bool allowAlpha;
  final bool hasScreenSource;
  final ValueChanged<ColorEditorResult> onResult;

  @override
  State<ColorEditor> createState() => _ColorEditorState();
}

class _ColorEditorState extends State<ColorEditor> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hex = TextEditingController(text: colorToHex(widget.initial));
  _Mode _mode = _Mode.spectrum;

  Color get _color => _hsv.toColor();

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor v, {bool updateHex = true}) {
    setState(() => _hsv = v);
    if (updateHex) _hex.text = colorToHex(v.toColor());
  }

  void _setColor(Color c, {bool keepAlpha = true}) {
    final a = keepAlpha ? _hsv.alpha : c.a;
    var hsv = HSVColor.fromColor(c.withValues(alpha: a));
    // Keep the hue on greys so the spectrum doesn't jump.
    if (hsv.saturation == 0 || hsv.value == 0) hsv = hsv.withHue(_hsv.hue);
    _setHsv(hsv);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final store = ColorStore.instance;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                _Preview(before: widget.original, after: _color),
                const Spacer(),
                IconButton.filledTonal(
                  tooltip: widget.hasScreenSource ? l.eyedropperFromPage : l.eyedropperFromImage,
                  icon: const Icon(Icons.colorize),
                  onPressed: () => widget.onResult(
                    ColorEditorResult(
                      widget.hasScreenSource ? ColorEditorAction.screen : ColorEditorAction.gallery,
                      _color,
                    ),
                  ),
                ),
                if (widget.hasScreenSource)
                  IconButton(
                    tooltip: l.eyedropperFromImage,
                    icon: const Icon(Icons.add_photo_alternate_outlined),
                    onPressed: () => widget.onResult(ColorEditorResult(ColorEditorAction.gallery, _color)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<_Mode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: _Mode.spectrum, icon: const Icon(Icons.gradient), label: Text(l.colorSpectrum)),
                ButtonSegment(value: _Mode.rgb, icon: const Icon(Icons.tune), label: const Text('RGB')),
                ButtonSegment(
                  value: _Mode.swatches,
                  icon: const Icon(Icons.palette_outlined),
                  label: Text(l.colorSwatches),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: (s) => setState(() => _mode = s.first),
            ),
            const SizedBox(height: 12),
            // Color math is direction-independent: keep the controls LTR.
            Directionality(
              textDirection: TextDirection.ltr,
              child: switch (_mode) {
                _Mode.spectrum => Column(
                  children: [
                    _SvSquare(hsv: _hsv, onChanged: _setHsv),
                    const SizedBox(height: 14),
                    _HueBar(hsv: _hsv, onChanged: _setHsv),
                  ],
                ),
                _Mode.rgb => _RgbSliders(color: _color, onChanged: (c) => _setColor(c)),
                _Mode.swatches => _PresetGrid(selected: _color, onSelected: (c) => _setColor(c)),
              },
            ),
            if (widget.allowAlpha) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(width: 72, child: Text(l.opacity, style: t.textTheme.labelLarge)),
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: _AlphaBar(hsv: _hsv, onChanged: (v) => _setHsv(v, updateHex: false)),
                    ),
                  ),
                  SizedBox(width: 48, child: Text('${(_hsv.alpha * 100).round()}%', textAlign: TextAlign.end)),
                ],
              ),
            ],
            const SizedBox(height: 10),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _hex,
                decoration: const InputDecoration(labelText: 'HEX', prefixIcon: Icon(Icons.tag), isDense: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
                  LengthLimitingTextInputFormatter(9),
                ],
                onChanged: (v) {
                  final c = parseHexColor(v);
                  if (c != null) {
                    final keep = v.replaceFirst('#', '').length != 8;
                    final hsv = HSVColor.fromColor(keep ? c.withValues(alpha: _hsv.alpha) : c);
                    setState(() => _hsv = hsv.saturation == 0 ? hsv.withHue(_hsv.hue) : hsv);
                  }
                },
              ),
            ),
            if (store.recent.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(l.recentColors, style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              _SwatchWrap(colors: store.recent, selected: _color, onTap: (c) => _setColor(c, keepAlpha: false)),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: Text(l.savedColors, style: t.textTheme.labelLarge)),
                TextButton.icon(
                  onPressed: store.isSaved(_color) ? null : () => store.save(_color),
                  icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                  label: Text(l.saveColor),
                ),
              ],
            ),
            if (store.saved.isEmpty)
              Text(l.savedColorsEmpty, style: t.textTheme.bodySmall)
            else
              _SwatchWrap(
                colors: store.saved,
                selected: _color,
                onTap: (c) => _setColor(c, keepAlpha: false),
                onLongPress: (c) => store.unsave(c),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(l.actionCancel)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () => widget.onResult(ColorEditorResult(ColorEditorAction.done, _color)),
                    child: Text(l.actionDone),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- pieces

class _Preview extends StatelessWidget {
  const _Preview({required this.before, required this.after});
  final Color before;
  final Color after;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 44,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black26),
      ),
      child: CustomPaint(
        painter: CheckerPainter(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: ColoredBox(color: before)),
            Expanded(child: ColoredBox(color: after)),
          ],
        ),
      ),
    );
  }
}

/// Transparency checkerboard.
class CheckerPainter extends CustomPainter {
  CheckerPainter({this.cell = 6});
  final double cell;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final p = Paint()..color = const Color(0xFFCCCCCC);
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = (y.isEven ? 0 : 1); x * cell < size.width; x += 2) {
        canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), p);
      }
    }
  }

  @override
  bool shouldRepaint(CheckerPainter oldDelegate) => oldDelegate.cell != cell;
}

class _SvSquare extends StatelessWidget {
  const _SvSquare({required this.hsv, required this.onChanged});
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        final size = Size(cons.maxWidth, 180);
        void update(Offset p) {
          final s = (p.dx / size.width).clamp(0.0, 1.0);
          final v = 1 - (p.dy / size.height).clamp(0.0, 1.0);
          onChanged(hsv.withSaturation(s).withValue(v));
        }

        return GestureDetector(
          onPanDown: (d) => update(d.localPosition),
          onPanUpdate: (d) => update(d.localPosition),
          child: CustomPaint(size: size, painter: _SvPainter(hsv)),
        );
      },
    );
  }
}

class _SvPainter extends CustomPainter {
  _SvPainter(this.hsv);
  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12));
    canvas.save();
    canvas.clipRRect(r);
    final hue = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor();
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = LinearGradient(colors: [Colors.white, hue]).createShader(Offset.zero & size),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Color(0xFF000000)],
        ).createShader(Offset.zero & size),
    );
    canvas.restore();
    final p = Offset(hsv.saturation * size.width, (1 - hsv.value) * size.height);
    canvas.drawCircle(p, 10, Paint()..color = hsv.withAlpha(1).toColor());
    canvas.drawCircle(
      p,
      10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
    canvas.drawCircle(
      p,
      11.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black38,
    );
  }

  @override
  bool shouldRepaint(_SvPainter old) => old.hsv != hsv;
}

/// A horizontal gradient track with a round thumb.
class _GradientBar extends StatelessWidget {
  const _GradientBar({
    required this.value,
    required this.onChanged,
    required this.colors,
    this.checker = false,
    this.thumb,
  });
  final double value;
  final ValueChanged<double> onChanged;
  final List<Color> colors;
  final bool checker;
  final Color? thumb;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) {
        const h = 28.0;
        void update(Offset p) => onChanged((p.dx / cons.maxWidth).clamp(0.0, 1.0));
        return GestureDetector(
          onPanDown: (d) => update(d.localPosition),
          onPanUpdate: (d) => update(d.localPosition),
          child: CustomPaint(size: Size(cons.maxWidth, h), painter: _GradientBarPainter(value, colors, checker, thumb)),
        );
      },
    );
  }
}

class _GradientBarPainter extends CustomPainter {
  _GradientBarPainter(this.value, this.colors, this.checker, this.thumb);
  final double value;
  final List<Color> colors;
  final bool checker;
  final Color? thumb;

  @override
  void paint(Canvas canvas, Size size) {
    final track = RRect.fromRectAndRadius(Rect.fromLTWH(0, 4, size.width, size.height - 8), const Radius.circular(10));
    canvas.save();
    canvas.clipRRect(track);
    if (checker) CheckerPainter(cell: 5).paint(canvas, size);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = LinearGradient(colors: colors).createShader(Offset.zero & size),
    );
    canvas.restore();
    final x = (value * size.width).clamp(size.height / 2, size.width - size.height / 2);
    final c = Offset(x, size.height / 2);
    if (thumb != null) canvas.drawCircle(c, size.height / 2 - 2, Paint()..color = thumb!);
    canvas.drawCircle(
      c,
      size.height / 2 - 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
    canvas.drawCircle(
      c,
      size.height / 2 - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black38,
    );
  }

  @override
  bool shouldRepaint(_GradientBarPainter old) => old.value != value || old.thumb != thumb || old.colors != colors;
}

class _HueBar extends StatelessWidget {
  const _HueBar({required this.hsv, required this.onChanged});
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  static final _hues = [for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble() % 360, 1, 1).toColor()];

  @override
  Widget build(BuildContext context) => _GradientBar(
    value: hsv.hue / 360,
    colors: _hues,
    thumb: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
    onChanged: (v) => onChanged(hsv.withHue(math.min(359.9, v * 360))),
  );
}

class _AlphaBar extends StatelessWidget {
  const _AlphaBar({required this.hsv, required this.onChanged});
  final HSVColor hsv;
  final ValueChanged<HSVColor> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = hsv.withAlpha(1).toColor();
    return _GradientBar(
      value: hsv.alpha,
      checker: true,
      colors: [c.withValues(alpha: 0), c],
      thumb: hsv.toColor(),
      onChanged: (v) => onChanged(hsv.withAlpha((v * 100).round() / 100)),
    );
  }
}

class _RgbSliders extends StatelessWidget {
  const _RgbSliders({required this.color, required this.onChanged});
  final Color color;
  final ValueChanged<Color> onChanged;

  int _ch(double v) => (v * 255).round();

  @override
  Widget build(BuildContext context) {
    final r = _ch(color.r), g = _ch(color.g), b = _ch(color.b);
    Widget row(String label, int value, List<Color> colors, Color Function(int) make) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(width: 22, child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
          Expanded(
            child: _GradientBar(
              value: value / 255,
              colors: colors,
              thumb: make(value),
              onChanged: (v) => onChanged(make((v * 255).round())),
            ),
          ),
          SizedBox(width: 40, child: Text('$value', textAlign: TextAlign.end)),
        ],
      ),
    );
    return Column(
      children: [
        row('R', r, [
          Color.fromARGB(255, 0, g, b),
          Color.fromARGB(255, 255, g, b),
        ], (v) => Color.fromARGB(255, v, g, b)),
        row('G', g, [
          Color.fromARGB(255, r, 0, b),
          Color.fromARGB(255, r, 255, b),
        ], (v) => Color.fromARGB(255, r, v, b)),
        row('B', b, [
          Color.fromARGB(255, r, g, 0),
          Color.fromARGB(255, r, g, 255),
        ], (v) => Color.fromARGB(255, r, g, v)),
      ],
    );
  }
}

class _PresetGrid extends StatelessWidget {
  const _PresetGrid({required this.selected, required this.onSelected});
  final Color selected;
  final ValueChanged<Color> onSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final row in kPresetRows)
          Row(
            children: [
              for (final c in row)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: AspectRatio(
                      aspectRatio: 2,
                      child: InkWell(
                        onTap: () => onSelected(c),
                        child: Container(
                          decoration: BoxDecoration(
                            color: c,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: sameRgb(c, selected) ? Theme.of(context).colorScheme.primary : Colors.black12,
                              width: sameRgb(c, selected) ? 3 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _SwatchWrap extends StatelessWidget {
  const _SwatchWrap({required this.colors, required this.selected, required this.onTap, this.onLongPress});
  final List<Color> colors;
  final Color selected;
  final ValueChanged<Color> onTap;
  final ValueChanged<Color>? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final c in colors)
          Tooltip(
            message: colorToHex(c, withAlpha: true),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onTap(c),
              onLongPress: onLongPress == null ? null : () => onLongPress!(c),
              child: SwatchDot(color: c, size: 32, selected: c.toARGB32() == selected.toARGB32()),
            ),
          ),
      ],
    );
  }
}

/// A round color swatch that shows transparency over a checkerboard.
class SwatchDot extends StatelessWidget {
  const SwatchDot({super.key, required this.color, this.size = 28, this.selected = false});
  final Color color;
  final double size;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: selected ? cs.primary : Colors.black26, width: selected ? 3 : 1),
      ),
      child: ClipOval(
        child: CustomPaint(
          painter: color.a < 1 ? CheckerPainter(cell: 4) : null,
          child: ColoredBox(color: color),
        ),
      ),
    );
  }
}
