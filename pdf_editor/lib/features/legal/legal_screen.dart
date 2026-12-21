import 'package:material_ui/material_ui.dart';

import '../../l10n/gen/app_localizations.dart';
import 'legal_texts.dart';

/// Full Terms of Use / Privacy Policy, readable in Arabic or English
/// whatever the app language is.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  bool? _arabic;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final arabic = _arabic ?? Localizations.localeOf(context).languageCode == 'ar';
    final sections = legalSections(widget.doc, arabic: arabic);
    final title = switch (widget.doc) {
      LegalDoc.terms => arabic ? 'شروط الاستخدام وإخلاء المسؤولية' : 'Terms of Use & Disclaimer',
      LegalDoc.privacy => arabic ? 'سياسة الخصوصية' : 'Privacy Policy',
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.doc == LegalDoc.terms ? l.legalTerms : l.legalPrivacy),
        actions: [
          TextButton(onPressed: () => setState(() => _arabic = !arabic), child: Text(arabic ? 'English' : 'العربية')),
        ],
      ),
      body: Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: SelectionArea(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                children: [
                  Text(title, style: t.textTheme.headlineSmall),
                  const SizedBox(height: 4),
                  Text(
                    arabic ? 'تاريخ السريان: $kLegalDateAr' : 'Effective date: $kLegalDateEn',
                    style: t.textTheme.bodySmall,
                  ),
                  for (final (heading, body) in sections) ...[
                    const SizedBox(height: 20),
                    Text(heading, style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.primary)),
                    const SizedBox(height: 6),
                    Text(body, style: t.textTheme.bodyMedium?.copyWith(height: 1.7)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

void openLegal(BuildContext context, LegalDoc doc) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => LegalScreen(doc: doc)));
