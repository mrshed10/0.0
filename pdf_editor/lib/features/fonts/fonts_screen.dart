import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/settings_controller.dart';
import '../../core/fonts/app_font.dart';
import '../../core/fonts/font_manager.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';

/// Trusted sources of freely licensed fonts (SIL OFL / Apache).
const _fontSites = [
  ('Google Fonts — Arabic', 'https://fonts.google.com/?subset=arabic'),
  ('Google Noto — Arabic', 'https://notofonts.github.io/arabic/'),
  ('Font Library', 'https://fontlibrary.org/'),
  ('Font Squirrel', 'https://www.fontsquirrel.com/'),
];

class FontsScreen extends StatelessWidget {
  const FontsScreen({super.key});

  Future<void> _importFile(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final files = await FilePicker.pickFiles(type: FileType.any);
    if (!context.mounted) return;
    for (final f in files) {
      if (f.path == null) continue;
      try {
        final font = await FontManager.instance.importFile(f.path!);
        if (context.mounted) showSnack(context, l.fontsImported(font.displayName));
      } catch (_) {
        if (context.mounted) showSnack(context, l.fontsInvalid);
      }
    }
  }

  Future<void> _importUrl(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final url = await showTextInputDialog(
      context,
      title: l.fontsDownloadUrl,
      hint: l.fontsUrlHint,
      textDirection: TextDirection.ltr,
    );
    if (url == null || url.trim().isEmpty || !context.mounted) return;
    final font = await runWithProgress(context, () => FontManager.instance.importFromUrl(url));
    if (font != null && context.mounted) showSnack(context, l.fontsImported(font.displayName));
  }

  void _browse(BuildContext context) {
    final l = AppLocalizations.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (name, url) in _fontSites)
              ListTile(
                leading: const Icon(Icons.open_in_new),
                title: Text(name),
                subtitle: Text(url, textDirection: TextDirection.ltr),
                onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(l.fontsLicenseNote, style: Theme.of(ctx).textTheme.bodySmall),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final fm = context.watch<FontManager>();
    final settings = context.watch<SettingsController>();
    return Scaffold(
      appBar: AppBar(
        title: Text(l.navFonts),
        actions: [
          IconButton(tooltip: l.fontsBrowse, icon: const Icon(Icons.travel_explore), onPressed: () => _browse(context)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _importFile(context),
        icon: const Icon(Icons.upload_file),
        label: Text(l.fontsImport),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.link),
                    label: Text(l.fontsDownloadUrl),
                    onPressed: () => _importUrl(context),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.travel_explore),
                    label: Text(l.fontsBrowse),
                    onPressed: () => _browse(context),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text('${l.fontsLicenseNote} ${l.fontsOtfNote}', style: Theme.of(context).textTheme.bodySmall),
              ),
              _header(context, l.fontsBuiltIn),
              for (final f in fm.builtinFonts) _FontTile(font: f, isDefault: settings.defaultFontId == f.id),
              _header(context, l.fontsUser),
              if (fm.userFonts.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(l.fontsImport, style: Theme.of(context).textTheme.bodySmall),
                ),
              for (final f in fm.userFonts) _FontTile(font: f, isDefault: settings.defaultFontId == f.id),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _FontTile extends StatelessWidget {
  const _FontTile({required this.font, required this.isDefault});
  final AppFont font;
  final bool isDefault;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Card(
      child: ListTile(
        title: Text(font.displayName),
        subtitle: Text(
          l.fontsPreview,
          style: TextStyle(fontFamily: font.family, fontSize: 22),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        leading: IconButton(
          tooltip: l.settingsDefaultFont,
          icon: Icon(isDefault ? Icons.star : Icons.star_border),
          onPressed: () => context.read<SettingsController>().setDefaultFont(font.id),
        ),
        trailing: font.builtin
            ? null
            : IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirmDialog(context, title: l.confirmDeleteTitle, confirmLabel: l.actionDelete)) {
                    await FontManager.instance.remove(font);
                  }
                },
              ),
      ),
    );
  }
}
