import 'package:material_ui/material_ui.dart';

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

/// A compact row/grid of color swatches.
class ColorPalette extends StatelessWidget {
  const ColorPalette({
    super.key,
    required this.selected,
    required this.onSelected,
    this.colors = kPaletteColors,
    this.size = 28,
  });

  final Color selected;
  final ValueChanged<Color> onSelected;
  final List<Color> colors;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final c in colors)
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () => onSelected(c),
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.toARGB32() == selected.withValues(alpha: 1).toARGB32()
                      ? Theme.of(context).colorScheme.primary
                      : Colors.black26,
                  width: c.toARGB32() == selected.withValues(alpha: 1).toARGB32() ? 3 : 1,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<Color?> showColorPicker(BuildContext context, Color current) {
  return showModalBottomSheet<Color>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: ColorPalette(selected: current, size: 40, onSelected: (c) => Navigator.pop(ctx, c)),
      ),
    ),
  );
}
