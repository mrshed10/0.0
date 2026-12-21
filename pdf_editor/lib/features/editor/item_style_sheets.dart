import 'package:material_ui/material_ui.dart';

import '../../core/pdf/overlay_items.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import 'editor_controller.dart';

String blendLabel(AppLocalizations l, LayerBlend b) => switch (b) {
  LayerBlend.normal => l.blendNormal,
  LayerBlend.multiply => l.blendMultiply,
  LayerBlend.screen => l.blendScreen,
  LayerBlend.overlay => l.blendOverlay,
  LayerBlend.darken => l.blendDarken,
  LayerBlend.lighten => l.blendLighten,
  LayerBlend.colorDodge => l.blendColorDodge,
  LayerBlend.colorBurn => l.blendColorBurn,
  LayerBlend.hardLight => l.blendHardLight,
  LayerBlend.softLight => l.blendSoftLight,
  LayerBlend.difference => l.blendDifference,
  LayerBlend.exclusion => l.blendExclusion,
};

/// Dropdown of the blend modes.
class BlendModeField extends StatelessWidget {
  const BlendModeField({super.key, required this.value, required this.onChanged});
  final LayerBlend value;
  final ValueChanged<LayerBlend> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return DropdownButton<LayerBlend>(
      value: value,
      isDense: true,
      underline: const SizedBox.shrink(),
      items: [for (final b in LayerBlend.values) DropdownMenuItem(value: b, child: Text(blendLabel(l, b)))],
      onChanged: (v) {
        if (v != null) onChanged(v);
      },
    );
  }
}

/// Slider that records one undo step per drag.
class UndoSlider extends StatelessWidget {
  const UndoSlider({
    super.key,
    required this.c,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.divisions,
    this.display,
  });
  final EditorController c;
  final String label;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final String Function(double)? display;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final shown = display?.call(value) ?? value.toStringAsFixed(1);
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: shown,
            onChangeStart: (_) => c.checkpoint(),
            onChanged: onChanged,
          ),
        ),
        SizedBox(width: 52, child: Text('\u2066$shown\u2069', textAlign: TextAlign.center)),
      ],
    );
  }
}

Future<void> _itemSheet(BuildContext context, EditorController c, String id, Widget Function(OverlayItem) body) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    // Keep the page visible while adjusting.
    barrierColor: Colors.black12,
    builder: (ctx) => ListenableBuilder(
      listenable: c,
      builder: (ctx, _) {
        // Undo replaces items with copies: always look the item up by id.
        OverlayItem? item;
        for (final i in c.items) {
          if (i.id == id) item = i;
        }
        if (item == null) return const SizedBox(height: 80);
        return SafeArea(
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: body(item)),
        );
      },
    ),
  );
}

/// Opacity, blend mode, rotation and stacking order of one item.
Future<void> showAppearanceSheet(BuildContext context, EditorController c, OverlayItem item) {
  final l = AppLocalizations.of(context);
  return _itemSheet(context, c, item.id, (it) {
    final t = Theme.of(context);
    var rot = it.rotation % 360;
    if (rot > 180) rot -= 360;
    Widget rotateBtn(IconData icon, String tip, double by) =>
        IconButton.filledTonal(tooltip: tip, icon: Icon(icon), onPressed: () => c.update(it, () => it.rotateBy(by)));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.appearance, style: t.textTheme.titleLarge),
        const SizedBox(height: 8),
        UndoSlider(
          c: c,
          label: l.opacity,
          value: it.opacity,
          min: 0.05,
          max: 1,
          divisions: 19,
          display: (v) => '${(v * 100).round()}%',
          onChanged: (v) {
            it.opacity = v;
            c.touch();
          },
        ),
        Row(
          children: [
            SizedBox(width: 110, child: Text(l.blendMode, style: t.textTheme.labelLarge)),
            Expanded(
              child: BlendModeField(value: it.blend, onChanged: (b) => c.update(it, () => it.blend = b)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (it.rotatable)
          UndoSlider(
            c: c,
            label: l.rotation,
            value: rot,
            min: -180,
            max: 180,
            display: (v) => '${v.round()}°',
            onChanged: (v) {
              var deg = v;
              // Snap to the right angles.
              final snap = (v / 45).round() * 45.0;
              if ((v - snap).abs() < 3) deg = snap;
              it.rotation = deg % 360;
              c.touch();
            },
          )
        else
          Text(l.rotation, style: t.textTheme.labelLarge),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            rotateBtn(Icons.rotate_left, l.rotateLeft, -90),
            rotateBtn(Icons.undo, '-15°', -15),
            if (it.rotatable)
              IconButton.outlined(
                tooltip: l.reset,
                icon: const Icon(Icons.crop_rotate),
                onPressed: it.rotation == 0 ? null : () => c.update(it, () => it.rotation = 0),
              ),
            rotateBtn(Icons.redo, '+15°', 15),
            rotateBtn(Icons.rotate_right, l.rotateRight, 90),
          ],
        ),
        const Divider(height: 24),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 4,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: () => c.reorderItem(it, toFront: true),
              icon: const Icon(Icons.flip_to_front),
              label: Text(l.bringToFront),
            ),
            TextButton.icon(
              onPressed: () => c.stepItem(it, forward: true),
              icon: const Icon(Icons.arrow_upward),
              label: Text(l.stepForward),
            ),
            TextButton.icon(
              onPressed: () => c.stepItem(it, forward: false),
              icon: const Icon(Icons.arrow_downward),
              label: Text(l.stepBackward),
            ),
            TextButton.icon(
              onPressed: () => c.reorderItem(it, toFront: false),
              icon: const Icon(Icons.flip_to_back),
              label: Text(l.sendToBack),
            ),
          ],
        ),
      ],
    );
  });
}

/// Letter and line spacing and shadow of a text item.
Future<void> showTextStyleSheet(
  BuildContext context,
  EditorController c,
  TextItem item, {
  EyedropperSource? eyedropper,
}) {
  final l = AppLocalizations.of(context);
  return _itemSheet(context, c, item.id, (i) {
    final it = i as TextItem;
    final t = Theme.of(context);
    void live(void Function() change) => c.update(it, change, record: false);
    final shadow = it.shadowColor;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.textStyle, style: t.textTheme.titleLarge),
        const SizedBox(height: 8),
        UndoSlider(
          c: c,
          label: l.letterSpacing,
          value: it.letterSpacing,
          min: -0.05,
          max: 0.5,
          divisions: 55,
          display: (v) => v.toStringAsFixed(2),
          onChanged: (v) => live(() => it.letterSpacing = v.abs() < 0.005 ? 0 : v),
        ),
        Text(l.letterSpacingHint, style: t.textTheme.bodySmall),
        const SizedBox(height: 8),
        UndoSlider(
          c: c,
          label: l.lineSpacing,
          value: it.lineHeight,
          min: 0.8,
          max: 3,
          divisions: 22,
          display: (v) => '×${v.toStringAsFixed(1)}',
          onChanged: (v) => live(() => it.lineHeight = v),
        ),
        const Divider(height: 20),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.shadow),
          value: shadow != null,
          secondary: shadow == null
              ? null
              : IconButton(
                  tooltip: l.color,
                  icon: SwatchDot(color: shadow, size: 28),
                  onPressed: () async {
                    final col = await showColorPicker(context, shadow, allowAlpha: true, eyedropper: eyedropper);
                    if (col != null) c.update(it, () => it.shadowColor = col);
                  },
                ),
          onChanged: (v) => c.update(it, () => it.shadowColor = v ? const Color(0x80000000) : null),
        ),
        if (shadow != null) ...[
          UndoSlider(
            c: c,
            label: '${l.shadowOffset} ↔',
            value: it.shadowOffset.dx,
            min: -8,
            max: 8,
            divisions: 32,
            onChanged: (v) => live(() => it.shadowOffset = Offset(v, it.shadowOffset.dy)),
          ),
          UndoSlider(
            c: c,
            label: '${l.shadowOffset} ↕',
            value: it.shadowOffset.dy,
            min: -8,
            max: 8,
            divisions: 32,
            onChanged: (v) => live(() => it.shadowOffset = Offset(it.shadowOffset.dx, v)),
          ),
        ],
        const Divider(height: 20),
        UndoSlider(
          c: c,
          label: l.opacity,
          value: it.opacity,
          min: 0.05,
          max: 1,
          divisions: 19,
          display: (v) => '${(v * 100).round()}%',
          onChanged: (v) => live(() => it.opacity = v),
        ),
      ],
    );
  });
}
