import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import 'signature_pad_screen.dart';
import 'signature_repository.dart';

class SignaturesScreen extends StatelessWidget {
  const SignaturesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<SignatureRepository>();
    return Scaffold(
      appBar: AppBar(title: Text(l.navSignatures)),
      floatingActionButton: FloatingActionButton.extended(
        icon: const Icon(Icons.gesture),
        label: Text(l.newSignature),
        onPressed: () async {
          final e = await Navigator.of(context)
              .push<SignatureEntry>(MaterialPageRoute(builder: (_) => const SignaturePadScreen()));
          if (e != null && context.mounted) showSnack(context, l.signatureSaved);
        },
      ),
      body: repo.items.isEmpty
          ? Center(child: Text(l.noSignatures))
          : GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 320,
                childAspectRatio: 2.2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
              ),
              itemCount: repo.items.length,
              itemBuilder: (_, i) => SignatureTile(
                entry: repo.items[i],
                onDelete: () async {
                  if (await confirmDialog(context, title: l.confirmDeleteTitle, confirmLabel: l.actionDelete)) {
                    await repo.remove(repo.items[i]);
                  }
                },
              ),
            ),
    );
  }
}

class SignatureTile extends StatelessWidget {
  const SignatureTile({super.key, required this.entry, this.onTap, this.onDelete});
  final SignatureEntry entry;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Image.file(File(entry.path), fit: BoxFit.contain),
              ),
            ),
            if (onDelete != null)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.black54),
                  onPressed: onDelete,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet to choose a saved signature (or create a new one).
Future<SignatureEntry?> pickSignature(BuildContext context) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<SignatureEntry>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final repo = ctx.watch<SignatureRepository>();
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.chooseSignature, style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              if (repo.items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(l.noSignatures)),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.5),
                child: GridView.builder(
                  shrinkWrap: true,
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 260,
                    childAspectRatio: 2.2,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: repo.items.length,
                  itemBuilder: (_, i) =>
                      SignatureTile(entry: repo.items[i], onTap: () => Navigator.pop(ctx, repo.items[i])),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.gesture),
                label: Text(l.newSignature),
                onPressed: () async {
                  final e = await Navigator.of(ctx)
                      .push<SignatureEntry>(MaterialPageRoute(builder: (_) => const SignaturePadScreen()));
                  if (e != null && ctx.mounted) Navigator.pop(ctx, e);
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}
