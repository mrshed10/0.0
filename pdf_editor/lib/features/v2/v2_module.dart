import 'package:material_ui/material_ui.dart';

import '../../core/modules/app_module.dart';
import '../cv/cv_list_screen.dart';
import '../ocr/ocr_screen.dart';
import '../templates/templates_screen.dart';

/// V2 creative tools: everything is made by hand and runs offline
/// (no generative AI, no cloud). OCR is a conversion tool only.
class V2Module implements AppModule {
  @override
  String get id => 'v2';

  @override
  List<ToolDescriptor> get tools => [
    ToolDescriptor(
      id: 'cv',
      icon: Icons.badge_outlined,
      title: (l) => l.toolCv,
      subtitle: (l) => l.toolCvDesc,
      category: ToolCategory.create,
      builder: (_) => const CvListScreen(),
    ),
    ToolDescriptor(
      id: 'templates',
      icon: Icons.dashboard_outlined,
      title: (l) => l.toolTemplates,
      subtitle: (l) => l.toolTemplatesDesc,
      category: ToolCategory.create,
      builder: (_) => const TemplatesScreen(),
    ),
    ToolDescriptor(
      id: 'ocr',
      icon: Icons.document_scanner_outlined,
      title: (l) => l.toolOcr,
      subtitle: (l) => l.toolOcrDesc,
      category: ToolCategory.convert,
      builder: (_) => const OcrScreen(),
    ),
  ];
}
