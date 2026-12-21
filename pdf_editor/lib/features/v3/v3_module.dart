import 'package:material_ui/material_ui.dart';

import '../../core/modules/app_module.dart';
import '../cloud/cloud_backup_screen.dart';
import '../image_tools/image_compressor_screen.dart';
import '../office/office_import_screen.dart';
import '../office/pdf_text_export_screen.dart';

/// V3 conversion tools. Office files are parsed on the device only.
class V3Module implements AppModule {
  @override
  String get id => 'v3';

  @override
  List<ToolDescriptor> get tools => [
    ToolDescriptor(
      id: 'office-import',
      icon: Icons.file_open_outlined,
      title: (l) => l.toolOfficeImport,
      subtitle: (l) => l.toolOfficeImportDesc,
      category: ToolCategory.convert,
      builder: (_) => const OfficeImportScreen(),
    ),
    ToolDescriptor(
      id: 'text-export',
      icon: Icons.text_snippet_outlined,
      title: (l) => l.toolTextExport,
      subtitle: (l) => l.toolTextExportDesc,
      category: ToolCategory.convert,
      builder: (_) => const PdfTextExportScreen(),
    ),
    ToolDescriptor(
      id: 'image-compress',
      icon: Icons.photo_size_select_large_outlined,
      title: (l) => l.toolImageCompress,
      subtitle: (l) => l.toolImageCompressDesc,
      category: ToolCategory.optimize,
      builder: (_) => const ImageCompressorScreen(),
    ),
    ToolDescriptor(
      id: 'cloud',
      icon: Icons.cloud_outlined,
      title: (l) => l.toolCloud,
      subtitle: (l) => l.toolCloudDesc,
      category: ToolCategory.organize,
      builder: (_) => const CloudBackupScreen(),
    ),
  ];
}
