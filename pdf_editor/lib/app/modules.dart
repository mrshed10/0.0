import '../core/modules/app_module.dart';
import '../core/modules/roadmap_module.dart';
import '../features/tools/pdf_tools_module.dart';

/// All feature modules of the app. Add V2/V3 modules here.
final moduleRegistry = ModuleRegistry([PdfToolsModule(), RoadmapModule()]);
