import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';

enum ToolCategory { create, organize, optimize, edit, convert, comingSoon }

/// A tool card shown on the Tools screen.
class ToolDescriptor {
  const ToolDescriptor({
    required this.id,
    required this.icon,
    required this.title,
    required this.category,
    this.subtitle,
    this.builder,
  });

  final String id;
  final IconData icon;
  final String Function(AppLocalizations l) title;
  final String Function(AppLocalizations l)? subtitle;
  final ToolCategory category;

  /// Null means "coming soon" (not available in this version).
  final WidgetBuilder? builder;

  bool get available => builder != null;
}

/// A feature module. New versions (V2: OCR, CV/ATS; V3: Office, cloud) add
/// modules to the registry without touching existing screens.
abstract class AppModule {
  String get id;
  List<ToolDescriptor> get tools;
}

class ModuleRegistry {
  ModuleRegistry(this.modules);
  final List<AppModule> modules;

  List<ToolDescriptor> get tools => [for (final m in modules) ...m.tools];

  List<ToolDescriptor> byCategory(ToolCategory c) => tools.where((t) => t.category == c).toList();
}
