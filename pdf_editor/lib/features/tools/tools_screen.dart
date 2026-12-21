import 'package:material_ui/material_ui.dart';

import '../../app/modules.dart';
import '../../core/modules/app_module.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  String _category(AppLocalizations l, ToolCategory c) => switch (c) {
    ToolCategory.create => l.toolCategoryCreate,
    ToolCategory.organize => l.toolCategoryOrganize,
    ToolCategory.optimize => l.toolCategoryOptimize,
    ToolCategory.edit => l.toolCategoryEdit,
    ToolCategory.convert => l.toolCategoryConvert,
    ToolCategory.comingSoon => l.toolCategoryComingSoon,
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.actionTools)),
      body: CustomScrollView(
        slivers: [
          for (final cat in ToolCategory.values)
            if (moduleRegistry.byCategory(cat).isNotEmpty) ...[
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                sliver: SliverToBoxAdapter(
                  child: Text(_category(l, cat), style: Theme.of(context).textTheme.titleMedium),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverGrid(
                  // One card per row on phones (titles stay readable), two or
                  // more in landscape and on tablets.
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 440,
                    mainAxisExtent: 84,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  delegate: SliverChildListDelegate([
                    for (final t in moduleRegistry.byCategory(cat)) _ToolCard(tool: t),
                  ]),
                ),
              ),
            ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.tool});
  final ToolDescriptor tool;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        onTap: () {
          if (tool.available) {
            Navigator.of(context).push(MaterialPageRoute(builder: tool.builder!));
          } else {
            showSnack(context, l.comingSoon);
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: tool.available ? cs.primaryContainer : cs.surfaceContainerHighest,
                child: Icon(tool.icon, color: tool.available ? cs.onPrimaryContainer : cs.outline),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tool.title(l),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Text(
                      tool.subtitle?.call(l) ?? l.comingSoon,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
