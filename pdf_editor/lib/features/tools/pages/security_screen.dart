import 'package:material_ui/material_ui.dart';

import '../../../core/pdf/pdf_page_service.dart';
import '../../../core/pdf/pdf_stamp_service.dart';
import '../../../l10n/gen/app_localizations.dart';
import '../../../shared/dialogs.dart';
import '../tool_widgets.dart';

/// Unlock (remove a known password) or protect (add a password).
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key, required this.protect});
  final bool protect;

  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  SelectedPdf? _pdf;
  final _pw1 = TextEditingController();
  final _pw2 = TextEditingController();

  Future<void> _run() async {
    final l = AppLocalizations.of(context);
    final pdf = _pdf!;
    if (widget.protect) {
      if (_pw1.text.isEmpty || _pw1.text != _pw2.text) {
        showSnack(context, l.passwordsDontMatch);
        return;
      }
      final bytes = await runWithProgress(context, () async => PdfStampService.protect(pdf.input, _pw1.text));
      if (bytes != null && mounted) await saveToolOutput(context, bytes, '${pdf.baseName} (protected).pdf');
    } else {
      if (pdf.input.password == null) {
        showSnack(context, l.notEncrypted);
        return;
      }
      final bytes = await runWithProgress(context, () => PdfPageService.unlock(pdf.input));
      if (bytes != null && mounted) {
        await saveToolOutput(context, bytes, '${pdf.baseName} (unlocked).pdf');
        if (mounted) showSnack(context, l.unlockDone);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ToolPage(
      title: widget.protect ? l.toolProtect : l.toolUnlock,
      actionLabel: l.run,
      onAction: _pdf == null ? null : _run,
      children: [
        Text(widget.protect ? l.toolProtectDesc : l.toolUnlockDesc),
        const SizedBox(height: 12),
        PdfSourceCard(
          selected: _pdf,
          onPick: () async {
            final s = await choosePdf(context);
            if (s != null) setState(() => _pdf = s);
          },
        ),
        if (!widget.protect) ...[
          const SizedBox(height: 12),
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: ListTile(leading: const Icon(Icons.key_outlined), title: Text(l.unlockLegalNote)),
          ),
        ],
        if (widget.protect) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _pw1,
            obscureText: true,
            decoration: InputDecoration(labelText: l.newPassword),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _pw2,
            obscureText: true,
            decoration: InputDecoration(labelText: l.confirmPassword),
          ),
        ],
      ],
    );
  }
}
