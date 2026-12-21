import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../legal/legal_screen.dart';
import '../legal/legal_texts.dart';
import '../cloud/cloud_backup_screen.dart';
import '../../app/settings_controller.dart';
import '../../core/fonts/font_manager.dart';
import '../../l10n/gen/app_localizations.dart';
import '../ocr/ocr_packs_dialog.dart';
import 'about_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final s = context.watch<SettingsController>();
    final fm = context.watch<FontManager>();
    return Scaffold(
      appBar: AppBar(title: Text(l.navSettings)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              _section(context, l.settingsLanguage),
              RadioGroup<String>(
                groupValue: s.localeCode,
                onChanged: (v) => s.setLocale(v!),
                child: Column(
                  children: [
                    RadioListTile(value: 'system', title: Text(l.settingsLanguageSystem)),
                    const RadioListTile(value: 'ar', title: Text('العربية')),
                    const RadioListTile(value: 'en', title: Text('English')),
                  ],
                ),
              ),
              _section(context, l.settingsTheme),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      label: Text(l.themeSystem),
                      icon: const Icon(Icons.brightness_auto),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      label: Text(l.themeLight),
                      icon: const Icon(Icons.light_mode),
                    ),
                    ButtonSegment(value: ThemeMode.dark, label: Text(l.themeDark), icon: const Icon(Icons.dark_mode)),
                  ],
                  selected: {s.themeMode},
                  onSelectionChanged: (v) => s.setThemeMode(v.first),
                ),
              ),
              _section(context, l.settingsDefaultFont),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButtonFormField<String>(
                  initialValue: fm.byId(s.defaultFontId).id,
                  items: [
                    for (final f in fm.all)
                      DropdownMenuItem(
                        value: f.id,
                        child: Text(f.displayName, style: TextStyle(fontFamily: f.family)),
                      ),
                  ],
                  onChanged: (v) => s.setDefaultFont(v!),
                ),
              ),
              _section(context, l.settingsArabicEngine),
              RadioGroup<String>(
                groupValue: s.engine,
                onChanged: (v) => s.setEngine(v!),
                child: Column(
                  children: [
                    RadioListTile(value: 'native', title: Text(l.engineNative)),
                    RadioListTile(value: 'compat', title: Text(l.engineCompat)),
                  ],
                ),
              ),
              const Divider(height: 32),
              ListTile(
                leading: const Icon(Icons.translate),
                title: Text(l.ocrPacksTitle),
                subtitle: Text(l.ocrPacksSettingsDesc),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showDialog<void>(context: context, builder: (_) => const OcrPacksDialog()),
              ),
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(l.cloudTitle),
                subtitle: Text(l.cloudSettingsDesc),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CloudBackupScreen())),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(l.legalTerms),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openLegal(context, LegalDoc.terms),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: Text(l.legalPrivacy),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => openLegal(context, LegalDoc.privacy),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(l.settingsAbout),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutScreen())),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
