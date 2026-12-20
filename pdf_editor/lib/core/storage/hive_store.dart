import 'package:hive_ce_flutter/hive_ce_flutter.dart';

/// Local database built on Hive CE.
///
/// Records are stored as plain maps (no generated adapters) so the schema can
/// grow with new modules (OCR, CV builder, cloud…) without migrations.
class HiveStore {
  static const recentBox = 'recent_files';
  static const fontsBox = 'fonts';
  static const signaturesBox = 'signatures';
  static const settingsBox = 'settings';
  static const documentsBox = 'documents';
  static const editProjectsBox = 'edit_projects';

  static Future<void> init() async {
    await Hive.initFlutter('arabic_pdf_db');
    await Future.wait([
      Hive.openBox<Map>(recentBox),
      Hive.openBox<Map>(fontsBox),
      Hive.openBox<Map>(signaturesBox),
      Hive.openBox(settingsBox),
      Hive.openBox<Map>(documentsBox),
      Hive.openBox<Map>(editProjectsBox),
    ]);
  }

  static Box<Map> get recent => Hive.box<Map>(recentBox);
  static Box<Map> get fonts => Hive.box<Map>(fontsBox);
  static Box<Map> get signatures => Hive.box<Map>(signaturesBox);
  static Box get settings => Hive.box(settingsBox);
  static Box<Map> get documents => Hive.box<Map>(documentsBox);
  static Box<Map> get editProjects => Hive.box<Map>(editProjectsBox);
}
