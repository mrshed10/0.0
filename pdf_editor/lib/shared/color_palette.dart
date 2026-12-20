import 'package:material_ui/material_ui.dart';

import '../core/utils/color_utils.dart';
import '../l10n/gen/app_localizations.dart';
import 'color/color_editor.dart';
import 'color/eyedropper.dart';

export 'color/color_editor.dart' show showColorEditor, SwatchDot;
export 'color/eyedropper.dart' show EyedropperSource, boundarySource;

const kPaletteColors = <Color>[
  Color(0xFF000000),
  Color(0xFF424242),
  Color(0xFF9E9E9E),
  Color(0xFFFFFFFF),
  Color(0xFFD32F2F),
  Color(0xFFE91E63),
  Color(0xFF9C27B0),
  Color(0xFF3F51B5),
  Color(0xFF1565C0),
  Color(0xFF0097A7),
  Color(0xFF2E7D32),
  Color(0xFF8BC34A),
  Color(0xFFFFEB3B),
  Color(0xFFFFC107),
  Color(0xFFFF9800),
  Color(0xFF795548),
];

/// Quick swatches plus a "custom" button that opens the unified color
/// editor (spectrum, hex, opacity, saved colors, eyedropper).
class ColorPalette extends StatelessWidget {
  const ColorPalette({
    super.key,
    required this.selected,
    required this.onSelected,
    this.colors = kPaletteColors,
    this.size = 28,
    this.allowAlpha = false,
    this.eyedropper,
  });

  final Color selected;
  final ValueChanged<Color> onSelected;
  final List<Color> colors;
  final double size;
  final bool allowAlpha;
  final EyedropperSource? eyedropper;

  @override
  Widget build(BuildContext context) {
    final custom = !colors.any((c) => sameRgb(c, selected));
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final c in colors)
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onSelected(allowAlpha ? c.withValues(alpha: selected.a) : c),
            child: SwatchDot(color: c, size: size, selected: sameRgb(c, selected)),
          ),
        if (custom) SwatchDot(color: selected, size: size, selected: true),
        CustomColorButton(
          size: size,
          color: selected,
          allowAlpha: allowAlpha,
          eyedropper: eyedropper,
          onSelected: onSelected,
        ),
      ],
    );
  }
}

/// Rainbow "+" button that opens the full color editor.
class CustomColorButton extends StatelessWidget {
  const CustomColorButton({
    super.key,
    required this.color,
    required this.onSelected,
    this.size = 28,
    this.allowAlpha = false,
    this.eyedropper,
  });

  final Color color;
  final ValueChanged<Color> onSelected;
  final double size;
  final bool allowAlpha;
  final EyedropperSource? eyedropper;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: AppLocalizations.of(context).customColor,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () async {
          final c = await showColorEditor(context, initial: color, allowAlpha: allowAlpha, eyedropper: eyedropper);
          if (c != null) onSelected(c);
        },
        child: Container(
          width: size,
          height: size,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(
              colors: [
                Color(0xFFFF0000),
                Color(0xFFFFFF00),
                Color(0xFF00FF00),
                Color(0xFF00FFFF),
                Color(0xFF0000FF),
                Color(0xFFFF00FF),
                Color(0xFFFF0000),
              ],
            ),
          ),
          child: Icon(Icons.add, size: size * 0.6, color: Colors.white, shadows: const [Shadow(blurRadius: 3)]),
        ),
      ),
    );
  }
}

/// Opens the unified color editor. Kept for existing call sites.
Future<Color?> showColorPicker(
  BuildContext context,
  Color current, {
  bool allowAlpha = false,
  EyedropperSource? eyedropper,
}) => showColorEditor(context, initial: current, allowAlpha: allowAlpha, eyedropper: eyedropper);
