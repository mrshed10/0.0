import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/storage/app_paths.dart';
import '../../core/storage/hive_store.dart';
import '../../core/utils/safe_io.dart';

class SignatureEntry {
  SignatureEntry({required this.id, required this.path, required this.createdAt});
  final String id;
  final String path;
  final DateTime createdAt;
}

/// Saved signatures (transparent PNGs) stored locally for reuse.
class SignatureRepository extends ChangeNotifier {
  SignatureRepository() {
    for (final m in HiveStore.signatures.values) {
      final e = SignatureEntry(
        id: m['id'] as String,
        path: m['path'] as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(m['createdAt'] as int),
      );
      if (File(e.path).existsSync()) _items.add(e);
    }
    _items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  final List<SignatureEntry> _items = [];
  List<SignatureEntry> get items => List.unmodifiable(_items);

  Future<SignatureEntry> add(Uint8List png) async {
    final id = const Uuid().v4();
    final path = p.join(AppPaths.instance.signatures.path, '$id.png');
    await writeFileAtomic(File(path), png);
    final e = SignatureEntry(id: id, path: path, createdAt: DateTime.now());
    await HiveStore.signatures.put(id, {'id': id, 'path': path, 'createdAt': e.createdAt.millisecondsSinceEpoch});
    _items.insert(0, e);
    notifyListeners();
    return e;
  }

  Future<void> remove(SignatureEntry e) async {
    _items.removeWhere((x) => x.id == e.id);
    await HiveStore.signatures.delete(e.id);
    try {
      await File(e.path).delete();
    } catch (_) {}
    notifyListeners();
  }
}
