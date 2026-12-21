import 'package:material_ui/material_ui.dart';

import '../../core/pdf/overlay_items.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import 'editor_controller.dart';
import 'item_style_sheets.dart';

/// Bottom sheet listing the editor's layers (top layer first): choose the
/// active layer, show/hide, lock, opacity, blend mode, rename, reorder,
/// merge, delete; and the active layer's items on the current page.
Future<void> showLayersSheet(BuildContext context, EditorController c) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.55,
      minChildSize: 0.3,
      maxChildSize: 0.9,
      builder: (ctx, scroll) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) => LayersPanel(c: c, scrollController: scroll),
      ),
    ),
  );
}

class LayersPanel extends StatefulWidget {
  const LayersPanel({super.key, required this.c, this.scrollController});
  final EditorController c;
  final ScrollController? scrollController;

  @override
  State<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends State<LayersPanel> {
  EditorController get c => widget.c;
  bool _opacityRecorded = false;

  Future<void> _rename(EditorLayer layer) async {
    final l = AppLocalizations.of(context);
    final name = await showTextInputDialog(context, title: l.renameLayer, initial: layer.name);
    if (name == null || name.trim().isEmpty) return;
    c.updateLayer(layer, () => layer.name = name.trim());
  }

  Future<void> _delete(EditorLayer layer) async {
    final l = AppLocalizations.of(context);
    final hasItems = c.items.any((i) => i.layerId == layer.id);
    if (hasItems) {
      final ok = await confirmDialog(
        context,
        title: l.deleteLayer,
        body: l.deleteLayerConfirm,
        confirmLabel: l.actionDelete,
      );
      if (!ok) return;
    }
    c.deleteLayer(layer.id);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final layers = c.layers;
    final n = layers.length;
    final active = c.activeLayer;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
          child: Row(
            children: [
              Expanded(child: Text(l.layers, style: t.textTheme.titleLarge)),
              FilledButton.tonalIcon(onPressed: c.addLayer, icon: const Icon(Icons.add), label: Text(l.addLayer)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l.layersHint, style: t.textTheme.bodySmall),
        ),
        const SizedBox(height: 4),
        Expanded(
          flex: 3,
          child: ReorderableListView.builder(
            scrollController: widget.scrollController,
            buildDefaultDragHandles: false,
            itemCount: n,
            // Displayed top layer first; the controller keeps bottom-to-top.
            onReorderItem: (from, to) => c.moveLayer(n - 1 - from, n - 1 - to),
            itemBuilder: (ctx, d) {
              final layer = layers[n - 1 - d];
              final count = c.items.where((i) => i.layerId == layer.id).length;
              final isActive = layer.id == active.id;
              return Material(
                key: ValueKey(layer.id),
                color: isActive ? t.colorScheme.secondaryContainer : Colors.transparent,
                child: ListTile(
                  contentPadding: const EdgeInsetsDirectional.only(start: 4, end: 4),
                  onTap: () => c.setActiveLayer(layer.id),
                  leading: IconButton(
                    tooltip: layer.visible ? l.hideLayer : l.showLayer,
                    icon: Icon(layer.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => c.updateLayer(layer, () => layer.visible = !layer.visible),
                  ),
                  title: Text(
                    layer.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: isActive ? FontWeight.w700 : null,
                      color: layer.visible ? null : t.disabledColor,
                    ),
                  ),
                  subtitle: Text(
                    [
                      l.itemsCount(count),
                      '${(layer.opacity * 100).round()}%',
                      if (layer.blend != LayerBlend.normal) blendLabel(l, layer.blend),
                    ].join(' · '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: layer.locked ? l.unlockLayer : l.lockLayer,
                        icon: Icon(layer.locked ? Icons.lock_outline : Icons.lock_open_outlined),
                        onPressed: () => c.updateLayer(layer, () => layer.locked = !layer.locked),
                      ),
                      PopupMenuButton<int>(
                        tooltip: l.moreActions,
                        onSelected: (v) {
                          switch (v) {
                            case 0:
                              _rename(layer);
                            case 1:
                              c.mergeDown(layer.id);
                            case 2:
                              _delete(layer);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 0, child: Text(l.renameLayer)),
                          PopupMenuItem(value: 1, enabled: d < n - 1, child: Text(l.mergeDown)),
                          PopupMenuItem(value: 2, enabled: n > 1, child: Text(l.deleteLayer)),
                        ],
                      ),
                      ReorderableDragStartListener(
                        index: d,
                        child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle)),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text('${l.layerItems} · ${active.name}', style: t.textTheme.labelLarge),
        ),
        Expanded(flex: 2, child: _itemsList(context, active)),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('${l.blendMode} · ${active.name}', style: t.textTheme.labelLarge)),
                    BlendModeField(
                      value: active.blend,
                      onChanged: (b) => c.updateLayer(active, () => active.blend = b),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Text(l.opacity, style: t.textTheme.labelLarge),
                    Expanded(
                      child: Slider(
                        value: active.opacity,
                        divisions: 20,
                        label: '${(active.opacity * 100).round()}%',
                        onChangeStart: (_) => _opacityRecorded = false,
                        onChanged: (v) {
                          // One undo step per drag.
                          c.updateLayer(active, () => active.opacity = v, record: !_opacityRecorded);
                          _opacityRecorded = true;
                        },
                      ),
                    ),
                    Text('${(active.opacity * 100).round()}%'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The active layer's items on the current page, top first: tap to
  /// select, arrows to restack, delete.
  Widget _itemsList(BuildContext context, EditorLayer layer) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final items = c.itemsOnPage(c.page).where((i) => i.layerId == layer.id).toList().reversed.toList();
    if (items.isEmpty) {
      return Center(child: Text(l.noLayerItems, style: t.textTheme.bodySmall));
    }
    final editable = layer.visible && !layer.locked;
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (ctx, k) {
        final it = items[k];
        final (icon, label) = _describe(l, it);
        return ListTile(
          dense: true,
          enabled: editable,
          selected: it.id == c.selectedId,
          leading: Icon(icon),
          title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: it.opacity < 1 || it.blend != LayerBlend.normal || it.rotation != 0
              ? Text(
                  [
                    if (it.opacity < 1) '${(it.opacity * 100).round()}%',
                    if (it.blend != LayerBlend.normal) blendLabel(l, it.blend),
                    if (it.rotation != 0)
                      '\u2066${(it.rotation > 180 ? it.rotation - 360 : it.rotation).round()}°\u2069',
                  ].join(' · '),
                )
              : null,
          onTap: () {
            c.setTool(EditorTool.select);
            c.select(it.id);
            Navigator.maybePop(context);
          },
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: l.stepForward,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_upward),
                onPressed: editable && k > 0 ? () => c.stepItem(it, forward: true) : null,
              ),
              IconButton(
                tooltip: l.stepBackward,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_downward),
                onPressed: editable && k < items.length - 1 ? () => c.stepItem(it, forward: false) : null,
              ),
              IconButton(
                tooltip: l.actionDelete,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, color: editable ? t.colorScheme.error : null),
                onPressed: editable ? () => c.remove(it.id) : null,
              ),
            ],
          ),
        );
      },
    );
  }

  static (IconData, String) _describe(AppLocalizations l, OverlayItem i) => switch (i) {
    TextItem t => (Icons.text_fields, t.text.replaceAll('\n', ' ')),
    NoteItem n => (Icons.sticky_note_2_outlined, n.text.replaceAll('\n', ' ')),
    ImageItem im when im.isStamp => (Icons.approval_outlined, l.toolStamp),
    ImageItem im when im.isSignature => (Icons.gesture, l.toolSignature),
    ImageItem _ => (Icons.image_outlined, l.toolImage),
    InkItem k when k.marker => (Icons.brush_outlined, l.toolMarker),
    InkItem _ => (Icons.draw_outlined, l.toolInk),
    ShapeItem _ => (Icons.category_outlined, l.toolShape),
    MarkupItem m => (
      switch (m.kind) {
        MarkupKind.highlight => Icons.highlight,
        MarkupKind.underline => Icons.format_underlined,
        MarkupKind.strike => Icons.format_strikethrough,
      },
      switch (m.kind) {
        MarkupKind.highlight => l.toolHighlight,
        MarkupKind.underline => l.toolUnderline,
        MarkupKind.strike => l.toolStrike,
      },
    ),
  };
}
