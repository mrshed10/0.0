import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:provider/provider.dart';

import 'app/app.dart';
import 'app/settings_controller.dart';
import 'core/notebook/notebook_repository.dart';
import 'core/backup/backup_service.dart';
import 'core/cv/cv_repository.dart';
import 'core/document/doc_repository.dart';
import 'core/sheet/sheet_repository.dart';
import 'core/slides/deck_repository.dart';
import 'core/fonts/font_manager.dart';
import 'core/storage/app_paths.dart';
import 'core/templates/user_templates.dart';
import 'core/storage/hive_store.dart';
import 'core/storage/library_repository.dart';
import 'features/signatures/signature_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  await AppPaths.init();
  // A backup chosen in Settings is restored now, before the database opens.
  await BackupService.instance.applyPending();
  await HiveStore.init();
  await BackupService.instance.remapPaths(HiveStore.all);
  await FontManager.instance.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsController()),
        ChangeNotifierProvider(create: (_) => LibraryRepository()),
        ChangeNotifierProvider(create: (_) => SignatureRepository()),
        ChangeNotifierProvider(create: (_) => DocRepository()),
        ChangeNotifierProvider(create: (_) => SheetRepository()),
        ChangeNotifierProvider(create: (_) => DeckRepository()),
        ChangeNotifierProvider(create: (_) => NotebookRepository()),
        ChangeNotifierProvider(create: (_) => CvRepository()),
        ChangeNotifierProvider(create: (_) => UserTemplateRepository()),
        ChangeNotifierProvider.value(value: FontManager.instance),
      ],
      child: const ArabicPdfApp(),
    ),
  );
}
