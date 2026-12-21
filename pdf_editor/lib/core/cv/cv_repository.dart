import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/app_paths.dart';
import '../storage/hive_store.dart';
import 'cv_model.dart';
import 'cv_samples.dart';

/// Locally stored CVs (Hive). Nothing is uploaded anywhere.
class CvRepository extends ChangeNotifier {
  static const _uuid = Uuid();

  List<CvData> get all {
    final list = [for (final m in HiveStore.cvs.values) CvData.fromMap(m)];
    list.sort((a, b) => b.updated.compareTo(a.updated));
    return list;
  }

  CvData? byId(String id) {
    final m = HiveStore.cvs.get(id);
    return m == null ? null : CvData.fromMap(m);
  }

  /// A new CV pre-filled with the sector's guide content.
  Future<CvData> create({
    required String name,
    required bool arabic,
    required CvTemplate template,
    required CvSector sector,
    bool sample = true,
  }) async {
    final cv = CvData(
      id: _uuid.v4(),
      name: name,
      updated: DateTime.now(),
      arabic: arabic,
      template: template,
      sector: sector,
      design: CvDesign(),
    );
    if (sample) applyCvSample(cv);
    await save(cv);
    return cv;
  }

  Future<void> save(CvData cv) async {
    cv.updated = DateTime.now();
    await HiveStore.cvs.put(cv.id, cv.toMap());
    notifyListeners();
  }

  Future<CvData> duplicate(CvData cv, String name) async {
    final copy = CvData.fromMap({...cv.toMap(), 'id': _uuid.v4(), 'name': name});
    if (copy.photoPath != null && File(copy.photoPath!).existsSync()) copy.photoPath = await keepImage(copy.photoPath!);
    await save(copy);
    return copy;
  }

  /// Saves a CV made from a template file ([CvTemplateFile.decode]).
  Future<CvData> importTemplate(Map<String, Object?> map, {String? name}) async {
    final cv = CvData.fromMap({...map, 'id': _uuid.v4()});
    if (name != null && name.trim().isNotEmpty) cv.name = name.trim();
    if (cv.name.trim().isEmpty) cv.name = 'CV';
    await save(cv);
    return cv;
  }

  Future<void> delete(CvData cv) async {
    final photo = cv.photoPath;
    if (photo != null && p.isWithin(AppPaths.instance.assets.path, photo)) {
      try {
        await File(photo).delete();
      } catch (_) {}
    }
    await HiveStore.cvs.delete(cv.id);
    notifyListeners();
  }

  /// Copies a picked photo into the app's persistent assets.
  static Future<String> keepImage(String path) async {
    final ext = p.extension(path).isEmpty ? '.jpg' : p.extension(path);
    final dest = p.join(AppPaths.instance.assets.path, 'cv-${_uuid.v4()}$ext');
    await File(path).copy(dest);
    return dest;
  }
}
