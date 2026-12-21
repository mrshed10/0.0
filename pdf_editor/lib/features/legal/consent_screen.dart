import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/settings_controller.dart';
import '../../l10n/gen/app_localizations.dart';
import 'legal_screen.dart';
import 'legal_texts.dart';

/// Shown once, on first launch (and again only if the terms change
/// materially). The answer is stored on the device.
class ConsentScreen extends StatelessWidget {
  const ConsentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final settings = context.read<SettingsController>();
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    Widget point(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: t.colorScheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: t.textTheme.bodyLarge?.copyWith(height: 1.6))),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              children: [
                Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: TextButton.icon(
                      icon: const Icon(Icons.language),
                      label: Text(arabic ? 'English' : 'العربية'),
                      onPressed: () => settings.setLocale(arabic ? 'en' : 'ar'),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    children: [
                      Icon(Icons.picture_as_pdf, size: 72, color: t.colorScheme.primary),
                      const SizedBox(height: 12),
                      Text(l.appTitle, textAlign: TextAlign.center, style: t.textTheme.headlineSmall),
                      Text(
                        '${l.aboutDeveloper}: ${l.developerName}',
                        textAlign: TextAlign.center,
                        style: t.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 24),
                      Text(l.consentTitle, style: t.textTheme.titleLarge),
                      const SizedBox(height: 8),
                      point(Icons.phone_android, l.consentLocal),
                      point(Icons.person_outline, l.consentResponsibility),
                      point(Icons.gavel_outlined, l.consentProhibited),
                      point(Icons.key_outlined, l.consentPasswords),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          ActionChip(
                            avatar: const Icon(Icons.description_outlined, size: 18),
                            label: Text(l.legalTerms),
                            onPressed: () => openLegal(context, LegalDoc.terms),
                          ),
                          ActionChip(
                            avatar: const Icon(Icons.shield_outlined, size: 18),
                            label: Text(l.legalPrivacy),
                            onPressed: () => openLegal(context, LegalDoc.privacy),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                  child: Column(
                    children: [
                      Text(l.consentFooter, textAlign: TextAlign.center, style: t.textTheme.bodySmall),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 52,
                        child: FilledButton.icon(
                          icon: const Icon(Icons.check),
                          label: Text(l.consentAccept),
                          onPressed: () => settings.acceptConsent(kConsentVersion),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
