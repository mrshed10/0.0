import 'package:material_ui/material_ui.dart';

import '../../core/pdf/overlay_items.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import 'editor_controller.dart';

/// Bottom sheet listing the editor's layers (top layer first): choose the
/// active layer, show/hide, lock, opacity, rename, reorder, merge, delete.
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
                  subtitle: Text('${l.itemsCount(count)} · ${(layer.opacity * 100).round()}%'),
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
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Text('${l.opacity} · ${active.name}', style: t.textTheme.labelLarge),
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
          ),
        ),
      ],
    );
  }
}
