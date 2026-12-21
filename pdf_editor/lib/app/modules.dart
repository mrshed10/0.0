import '../core/modules/app_module.dart';
import '../features/tools/pdf_tools_module.dart';
import '../features/v2/v2_module.dart';
import '../features/v3/v3_module.dart';

/// All feature modules of the app.
final moduleRegistry = ModuleRegistry([PdfToolsModule(), V2Module(), V3Module()]);
