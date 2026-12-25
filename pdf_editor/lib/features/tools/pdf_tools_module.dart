import 'package:material_ui/material_ui.dart';

import '../notebook/notebooks_screen.dart';
import '../../core/modules/app_module.dart';
import '../document/documents_screen.dart';
import '../sheet/sheets_screen.dart';
import '../slides/decks_screen.dart';
import 'pages/compress_screen.dart';
import 'pages/images_to_pdf_screen.dart';
import 'pages/merge_screen.dart';
import 'pages/organize_pages_screen.dart';
import 'pages/page_numbers_screen.dart';
import 'pages/pdf_to_images_screen.dart';
import 'pages/security_screen.dart';
import 'pages/split_screen.dart';
import 'pages/watermark_screen.dart';

/// V1 offline PDF tools.
class PdfToolsModule implements AppModule {
  @override
  String get id => 'pdf_tools';

  @override
  List<ToolDescriptor> get tools => [
    ToolDescriptor(
      id: 'create_document',
      icon: Icons.edit_document,
      title: (l) => l.toolCreateDocument,
      subtitle: (l) => l.toolCreateDocumentDesc,
      category: ToolCategory.create,
      builder: (_) => const DocumentsScreen(),
    ),
    ToolDescriptor(
      id: 'spreadsheets',
      icon: Icons.table_chart_outlined,
      title: (l) => l.toolSpreadsheets,
      subtitle: (l) => l.toolSpreadsheetsDesc,
      category: ToolCategory.create,
      builder: (_) => const SheetsScreen(),
    ),
    ToolDescriptor(
      id: 'presentations',
      icon: Icons.slideshow_outlined,
      title: (l) => l.toolPresentations,
      subtitle: (l) => l.toolPresentationsDesc,
      category: ToolCategory.create,
      builder: (_) => const DecksScreen(),
    ),
    ToolDescriptor(
      id: 'notebooks',
      icon: Icons.menu_book_outlined,
      title: (l) => l.toolNotebooks,
      subtitle: (l) => l.toolNotebooksDesc,
      category: ToolCategory.create,
      builder: (_) => const NotebooksScreen(),
    ),
    ToolDescriptor(
      id: 'merge',
      icon: Icons.merge_type,
      title: (l) => l.toolMerge,
      subtitle: (l) => l.toolMergeDesc,
      category: ToolCategory.organize,
      builder: (_) => const MergeScreen(),
    ),
    ToolDescriptor(
      id: 'split',
      icon: Icons.call_split,
      title: (l) => l.toolSplit,
      subtitle: (l) => l.toolSplitDesc,
      category: ToolCategory.organize,
      builder: (_) => const SplitScreen(),
    ),
    ToolDescriptor(
      id: 'organize',
      icon: Icons.dashboard_customize_outlined,
      title: (l) => l.toolOrganize,
      subtitle: (l) => l.toolOrganizeDesc,
      category: ToolCategory.organize,
      builder: (_) => const OrganizePagesScreen(),
    ),
    ToolDescriptor(
      id: 'compress',
      icon: Icons.compress,
      title: (l) => l.toolCompress,
      subtitle: (l) => l.toolCompressDesc,
      category: ToolCategory.optimize,
      builder: (_) => const CompressScreen(),
    ),
    ToolDescriptor(
      id: 'unlock',
      icon: Icons.lock_open,
      title: (l) => l.toolUnlock,
      subtitle: (l) => l.toolUnlockDesc,
      category: ToolCategory.optimize,
      builder: (_) => const SecurityScreen(protect: false),
    ),
    ToolDescriptor(
      id: 'protect',
      icon: Icons.lock_outline,
      title: (l) => l.toolProtect,
      subtitle: (l) => l.toolProtectDesc,
      category: ToolCategory.optimize,
      builder: (_) => const SecurityScreen(protect: true),
    ),
    ToolDescriptor(
      id: 'page_numbers',
      icon: Icons.format_list_numbered,
      title: (l) => l.toolPageNumbers,
      subtitle: (l) => l.toolPageNumbersDesc,
      category: ToolCategory.edit,
      builder: (_) => const PageNumbersScreen(),
    ),
    ToolDescriptor(
      id: 'watermark',
      icon: Icons.branding_watermark_outlined,
      title: (l) => l.toolWatermark,
      subtitle: (l) => l.toolWatermarkDesc,
      category: ToolCategory.edit,
      builder: (_) => const WatermarkScreen(),
    ),
    ToolDescriptor(
      id: 'images_to_pdf',
      icon: Icons.photo_library_outlined,
      title: (l) => l.toolImagesToPdf,
      subtitle: (l) => l.toolImagesToPdfDesc,
      category: ToolCategory.convert,
      builder: (_) => const ImagesToPdfScreen(),
    ),
    ToolDescriptor(
      id: 'pdf_to_images',
      icon: Icons.image_outlined,
      title: (l) => l.toolPdfToImages,
      subtitle: (l) => l.toolPdfToImagesDesc,
      category: ToolCategory.convert,
      builder: (_) => const PdfToImagesScreen(),
    ),
  ];
}
