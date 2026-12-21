import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';
import '../editor/studio_project.dart';
import '../tools/tool_widgets.dart';
import 'studio_templates.dart';
import 'template_kit.dart';
import 'user_templates_section.dart';

/// Accent presets offered for templates and the CV builder.
const kAccentPresets = [
  Color(0xFF1565C0),
  Color(0xFF00695C),
  Color(0xFF2E7D32),
  Color(0xFF6A1B9A),
  Color(0xFFC62828),
  Color(0xFFEF6C00),
  Color(0xFF37474F),
  Color(0xFF8D6E63),
];

/// Library of hand-editable design templates that open in the layers studio.
class TemplatesScreen extends StatelessWidget {
  const TemplatesScreen({super.key});

  Future<void> _create(BuildContext context, StudioTemplate t) async {
    final l = AppLocalizations.of(context);
    final style = await showModalBottomSheet<TemplateStyle>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TemplateOptions(template: t),
    );
    if (style == null || !context.mounted) return;
    final logo = await renderLogoPlaceholder(style.t('شعارك', 'LOGO'), style.accent);
    final s = TemplateStyle(
      arabic: style.arabic,
      accent: style.accent,
      headingFont: style.headingFont,
      bodyFont: style.bodyFont,
      logoPath: logo,
    );
    final doc = buildTemplate(t, s, backName: l.tplLayerBackground, contentName: l.tplLayerContent);
    if (!context.mounted) return;
    await openStudioProject(
      context,
      fileName: '${t.title(l)} ${fileStamp()}.pdf',
      pages: doc.pages,
      layers: doc.layers,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(l.toolTemplates)),
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            sliver: SliverToBoxAdapter(child: Text(l.tplIntro, style: Theme.of(context).textTheme.bodyMedium)),
          ),
          const SliverToBoxAdapter(child: UserTemplatesSection()),
          for (final (title, group) in [
            (l.tplGroupBusiness, StudioTemplate.values.where((t) => !t.education)),
            (l.tplGroupEducation, StudioTemplate.values.where((t) => t.education)),
          ]) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 360,
                  mainAxisExtent: 92,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                delegate: SliverChildListDelegate([
                  for (final t in group)
                    Card(
                      child: InkWell(
                        onTap: () => _create(context, t),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: cs.tertiaryContainer,
                                child: Icon(t.icon, color: cs.onTertiaryContainer),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(t.title(l), style: Theme.of(context).textTheme.titleSmall),
                                    Text(
                                      t.subtitle(l),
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
                    ),
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TemplateOptions extends StatefulWidget {
  const _TemplateOptions({required this.template});
  final StudioTemplate template;

  @override
  State<_TemplateOptions> createState() => _TemplateOptionsState();
}

class _TemplateOptionsState extends State<_TemplateOptions> {
  late bool _arabic = Directionality.of(context) == TextDirection.rtl;
  Color _accent = kAccentPresets.first;
  String _heading = 'cairo';
  String _body = 'cairo';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.template.title(l), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            AccentAndLanguage(
              arabic: _arabic,
              accent: _accent,
              onArabic: (v) => setState(() => _arabic = v),
              onAccent: (c) => setState(() => _accent = c),
            ),
            const SizedBox(height: 12),
            FontDropdown(value: _heading, label: l.tplHeadingFont, onChanged: (v) => setState(() => _heading = v)),
            const SizedBox(height: 16),
            FontDropdown(value: _body, label: l.tplBodyFont, onChanged: (v) => setState(() => _body = v)),
            if (widget.template == StudioTemplate.certificate) ...[
              const SizedBox(height: 12),
              Text(l.tplCertificateHint, style: Theme.of(context).textTheme.bodySmall),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.pop(
                context,
                TemplateStyle(arabic: _arabic, accent: _accent, headingFont: _heading, bodyFont: _body),
              ),
              icon: const Icon(Icons.design_services_outlined),
              label: Text(l.tplOpenInStudio),
            ),
          ],
        ),
      ),
    );
  }
}

/// Content language (Arabic RTL / English LTR) and accent color pickers.
class AccentAndLanguage extends StatelessWidget {
  const AccentAndLanguage({
    super.key,
    required this.arabic,
    required this.accent,
    required this.onArabic,
    required this.onAccent,
  });

  final bool arabic;
  final Color accent;
  final ValueChanged<bool> onArabic;
  final ValueChanged<Color> onAccent;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l.tplContentLanguage, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: true, label: Text(l.tplArabicRtl)),
            ButtonSegment(value: false, label: Text(l.tplEnglishLtr)),
          ],
          selected: {arabic},
          onSelectionChanged: (s) => onArabic(s.first),
        ),
        const SizedBox(height: 12),
        Text(l.tplAccent, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final c in kAccentPresets)
              InkWell(
                customBorder: const CircleBorder(),
                onTap: () => onAccent(c),
                child: SwatchDot(color: c, size: 34, selected: c.toARGB32() == accent.toARGB32()),
              ),
            IconButton.filledTonal(
              tooltip: l.customColor,
              onPressed: () async {
                final c = await showColorPicker(context, accent);
                if (c != null) onAccent(c.withValues(alpha: 1));
              },
              icon: const Icon(Icons.palette_outlined),
            ),
            if (!kAccentPresets.any((c) => c.toARGB32() == accent.toARGB32()))
              SwatchDot(color: accent, size: 34, selected: true),
          ],
        ),
      ],
    );
  }
}
