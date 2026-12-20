import 'package:material_ui/material_ui.dart';

import 'app_module.dart';

/// Placeholders for the planned V2/V3 modules, shown as "coming soon".
/// Replace each entry with a real module (same id) when it ships.
class RoadmapModule implements AppModule {
  @override
  String get id => 'roadmap';

  @override
  List<ToolDescriptor> get tools => [
    ToolDescriptor(
      id: 'ocr',
      icon: Icons.document_scanner_outlined,
      title: (l) => l.toolOcr,
      category: ToolCategory.comingSoon,
    ),
    ToolDescriptor(id: 'cv', icon: Icons.badge_outlined, title: (l) => l.toolCv, category: ToolCategory.comingSoon),
    ToolDescriptor(
      id: 'office',
      icon: Icons.description_outlined,
      title: (l) => l.toolOffice,
      category: ToolCategory.comingSoon,
    ),
    ToolDescriptor(
      id: 'cloud',
      icon: Icons.cloud_outlined,
      title: (l) => l.toolCloud,
      category: ToolCategory.comingSoon,
    ),
  ];
}
