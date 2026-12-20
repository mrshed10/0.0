import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../pdf/overlay_items.dart';
import '../storage/app_paths.dart';
import '../storage/hive_store.dart';

/// Saved, still-editable state of the editor for one library file: layers
/// and the items on them. The PDF itself is only changed when the user
/// flattens ("saves") — until then edits stay non-destructive.
class EditProject {
  EditProject({required this.layers, required this.items, required this.activeLayerId, required this.updated});

  final List<EditorLayer> layers;
  final List<OverlayItem> items;
  final String activeLayerId;
  final DateTime updated;

  bool get isEmpty => items.isEmpty && layers.length <= 1;

  Map<String, dynamic> toMap() => {
    'v': 1,
    'layers': [for (final l in layers) l.toMap()],
    'items': [for (final i in items) i.toMap()],
    'active': activeLayerId,
    'updated': updated.millisecondsSinceEpoch,
  };

  static EditProject fromMap(Map m) {
    final layers = [for (final l in (m['layers'] as List? ?? const [])) EditorLayer.fromMap(l as Map)];
    final items = <OverlayItem>[for (final i in (m['items'] as List? ?? const [])) ?OverlayItem.fromMap(i as Map)];
    return EditProject(
      layers: layers,
      items: items,
      activeLayerId: m['active'] as String? ?? (layers.isEmpty ? '' : layers.last.id),
      updated: DateTime.fromMillisecondsSinceEpoch((m['updated'] as int?) ?? 0),
    );
  }
}

/// Persistence for [EditProject]s, keyed by library item id.
abstract class EditProjectStore {
  static EditProjectStore instance = HiveEditProjectStore();

  EditProject? load(String key);
  Future<void> save(String key, EditProject project);
  Future<void> delete(String key);

  /// Copies an image into the app's persistent assets so a project that is
  /// reopened later still finds it (picker files live in the cache).
  static Future<String> keepImage(String path) async {
    final assets = AppPaths.instance.assets.path;
    if (p.isWithin(assets, path)) return path;
    final ext = p.extension(path).isEmpty ? '.png' : p.extension(path);
    final dest = p.join(assets, 'edit-${const Uuid().v4()}$ext');
    await File(path).copy(dest);
    return dest;
  }

  /// Deletes asset images referenced only by [items].
  static Future<void> deleteImages(Iterable<OverlayItem> items, {Set<String> keep = const {}}) async {
    final assets = AppPaths.instance.assets.path;
    for (final i in items.whereType<ImageItem>()) {
      // Signatures are shared with the signature library: never delete them.
      if (i.isSignature || keep.contains(i.imagePath) || !p.isWithin(assets, i.imagePath)) continue;
      try {
        await File(i.imagePath).delete();
      } catch (_) {}
    }
  }
}

class HiveEditProjectStore extends EditProjectStore {
  @override
  EditProject? load(String key) {
    final m = HiveStore.editProjects.get(key);
    if (m == null) return null;
    try {
      return EditProject.fromMap(m);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(String key, EditProject project) => HiveStore.editProjects.put(key, project.toMap());

  @override
  Future<void> delete(String key) => HiveStore.editProjects.delete(key);
}

class MemoryEditProjectStore extends EditProjectStore {
  final Map<String, Map<String, dynamic>> data = {};

  @override
  EditProject? load(String key) => data[key] == null ? null : EditProject.fromMap(data[key]!);

  @override
  Future<void> save(String key, EditProject project) async => data[key] = project.toMap();

  @override
  Future<void> delete(String key) async => data.remove(key);
}
