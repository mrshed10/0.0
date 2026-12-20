import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/app_paths.dart';
import '../storage/hive_store.dart';
import 'doc_model.dart';

/// Stores document drafts (Hive) so they stay editable.
class DocRepository extends ChangeNotifier {
  static const _uuid = Uuid();

  String newId() => _uuid.v4();

  List<RichDoc> get all {
    final list = [for (final m in HiveStore.documents.values) RichDoc.fromMap(m)];
    list.sort((a, b) => b.updated.compareTo(a.updated));
    return list;
  }

  RichDoc? byId(String id) {
    final m = HiveStore.documents.get(id);
    return m == null ? null : RichDoc.fromMap(m);
  }

  RichDoc create({required String title, required bool rtl, required String fontId}) {
    final doc = RichDoc(
      id: newId(),
      title: title,
      updated: DateTime.now(),
      setup: PageSetup(rtl: rtl, fontId: fontId),
      blocks: [
        DocBlock(id: newId(), type: BlockType.heading1),
        DocBlock(id: newId()),
      ],
    );
    save(doc);
    return doc;
  }

  Future<void> save(RichDoc doc, {bool touch = true}) async {
    if (touch) doc.updated = DateTime.now();
    await HiveStore.documents.put(doc.id, doc.toMap());
    notifyListeners();
  }

  Future<RichDoc> duplicate(RichDoc doc, String title) async {
    final copy = RichDoc.fromMap(doc.toMap());
    final d = RichDoc(
      id: newId(),
      title: title,
      updated: DateTime.now(),
      setup: copy.setup,
      blocks: [for (final b in copy.blocks) b.copyWith(id: newId())],
    );
    // Images are shared files; copy them so deleting one doc keeps the other.
    for (final b in d.blocks) {
      if (b.imagePath != null && File(b.imagePath!).existsSync()) {
        b.imagePath = await copyAsset(b.imagePath!);
      }
    }
    await save(d);
    return d;
  }

  Future<void> delete(RichDoc doc) async {
    for (final b in doc.blocks) {
      if (b.imagePath != null && p.isWithin(AppPaths.instance.assets.path, b.imagePath!)) {
        try {
          await File(b.imagePath!).delete();
        } catch (_) {}
      }
    }
    await HiveStore.documents.delete(doc.id);
    notifyListeners();
  }

  /// Copies an image into the app's persistent assets folder.
  Future<String> copyAsset(String path) async {
    final ext = p.extension(path).isEmpty ? '.jpg' : p.extension(path);
    final dest = p.join(AppPaths.instance.assets.path, '${newId()}$ext');
    await File(path).copy(dest);
    return dest;
  }
}
