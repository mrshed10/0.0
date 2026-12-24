import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../storage/hive_store.dart';
import 'sheet_model.dart';

/// Stores spreadsheets (Hive) so they stay editable.
class SheetRepository extends ChangeNotifier {
  static const _uuid = Uuid();

  String newId() => _uuid.v4();

  List<Workbook> get all {
    final list = [for (final m in HiveStore.workbooks.values) Workbook.fromMap(m)];
    list.sort((a, b) => b.updated.compareTo(a.updated));
    return list;
  }

  Workbook? byId(String id) {
    final m = HiveStore.workbooks.get(id);
    return m == null ? null : Workbook.fromMap(m);
  }

  /// A new workbook with one empty sheet named [sheetName].
  /// The workbook last opened from the library file at [path].
  Workbook? bySource(String path) {
    for (final w in all) {
      if (w.source == path) return w;
    }
    return null;
  }

  Workbook create({required String title, required String sheetName, required bool rtl}) {
    final b = Workbook(
      id: newId(),
      title: title,
      updated: DateTime.now(),
      sheets: [Sheet(name: sheetName, rtl: rtl, freezeRow: true)],
    );
    save(b);
    return b;
  }

  Future<void> save(Workbook b, {bool touch = true}) async {
    if (touch) b.updated = DateTime.now();
    await HiveStore.workbooks.put(b.id, b.toMap());
    notifyListeners();
  }

  Future<Workbook> duplicate(Workbook b, String title) async {
    final copy = Workbook.fromMap(b.toMap());
    final d = Workbook(id: newId(), title: title, updated: DateTime.now(), sheets: copy.sheets, active: copy.active);
    await save(d);
    return d;
  }

  Future<void> delete(Workbook b) async {
    await HiveStore.workbooks.delete(b.id);
    notifyListeners();
  }
}
