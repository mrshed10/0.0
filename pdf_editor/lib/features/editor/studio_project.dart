import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/editor/edit_project_store.dart';
import '../../core/pdf/overlay_items.dart';
import '../../core/pdf/pdf_page_service.dart';
import '../../core/storage/library_repository.dart';
import 'editor_controller.dart';
import 'editor_screen.dart';

/// One editable layer of a generated studio project.
class StudioLayer {
  const StudioLayer(this.name, this.items, {this.locked = false});
  final String name;
  final List<OverlayItem> items;
  final bool locked;
}

/// Creates a blank PDF of [pages], stores [layers] as its editable project
/// (every text, shape and image stays movable) and opens it in the editor.
///
/// Used by the studio templates and by OCR ("place text on a page").
Future<void> openStudioProject(
  BuildContext context, {
  required String fileName,
  required List<Size> pages,
  Color background = const Color(0xFFFFFFFF),
  required List<StudioLayer> layers,
}) async {
  final repo = context.read<LibraryRepository>();
  final bytes = PdfPageService.blankDocument(pages, background: background);
  final item = await repo.addBytes(bytes, fileName);
  final editorLayers = <EditorLayer>[];
  final items = <OverlayItem>[];
  for (final (i, l) in layers.indexed) {
    final layer = EditorLayer(id: 'layer-$i-${DateTime.now().microsecondsSinceEpoch}', name: l.name, locked: l.locked);
    editorLayers.add(layer);
    for (final it in l.items) {
      it.layerId = layer.id;
      if (it is TextItem) EditorController.measure(it);
      items.add(it);
    }
  }
  await EditProjectStore.instance.save(
    item.id,
    EditProject(layers: editorLayers, items: items, activeLayerId: editorLayers.last.id, updated: DateTime.now()),
  );
  if (!context.mounted) return;
  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditorScreen(item: item)));
}

/// File-name friendly timestamp (yyyy-MM-dd HH-mm).
String fileStamp() => DateTime.now().toIso8601String().substring(0, 16).replaceAll(':', '-').replaceAll('T', ' ');
