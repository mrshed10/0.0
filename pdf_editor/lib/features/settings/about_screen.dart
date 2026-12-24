import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import '../legal/legal_screen.dart';
import '../legal/legal_texts.dart';

/// App information, including the developer's name.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const version = '4.0.0';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.settingsAbout)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Icon(Icons.picture_as_pdf, size: 88, color: t.colorScheme.primary),
              const SizedBox(height: 12),
              Text(l.appTitle, textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
              Text(l.aboutVersion(version), textAlign: TextAlign.center, style: t.textTheme.bodyMedium),
              const SizedBox(height: 24),
              Text(l.aboutDescription, textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
              const SizedBox(height: 24),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person_outline),
                  title: Text(l.aboutDeveloper),
                  subtitle: Text(l.developerName, style: t.textTheme.titleMedium),
                ),
              ),
              Card(
                child: ListTile(leading: const Icon(Icons.shield_outlined), title: Text(l.aboutPrivacy)),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(l.legalTerms),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openLegal(context, LegalDoc.terms),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.privacy_tip_outlined),
                  title: Text(l.legalPrivacy),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openLegal(context, LegalDoc.privacy),
                ),
              ),
              Card(
                child: ListTile(leading: const Icon(Icons.back_hand_outlined), title: Text(l.aboutNoAi)),
              ),
              Card(
                child: ListTile(leading: const Icon(Icons.document_scanner_outlined), title: Text(l.aboutOcrEngine)),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.article_outlined),
                  title: Text(l.aboutLicenses),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: l.appTitle,
                    applicationVersion: version,
                    applicationLegalese: '© ${DateTime.now().year} ${l.developerName}',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
