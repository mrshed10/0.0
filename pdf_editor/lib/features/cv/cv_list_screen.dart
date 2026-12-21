import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/cv/cv_model.dart';
import '../../core/cv/cv_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import 'cv_editor_screen.dart';
import 'cv_labels.dart';

/// Saved CVs (with their cover letters).
class CvListScreen extends StatelessWidget {
  const CvListScreen({super.key});

  Future<void> _new(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<CvRepository>();
    final spec = await showModalBottomSheet<_NewCv>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _NewCvSheet(),
    );
    if (spec == null || !context.mounted) return;
    final cv = await repo.create(
      name: '${l.cvDefaultName} — ${sectorLabel(l, spec.sector)}',
      arabic: spec.arabic,
      template: spec.template,
      sector: spec.sector,
      sample: spec.sample,
    );
    if (!context.mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => CvEditorScreen(cvId: cv.id)));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final repo = context.watch<CvRepository>();
    final list = repo.all;
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag()).add_Hm();
    return Scaffold(
      appBar: AppBar(title: Text(l.toolCv)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _new(context),
        icon: const Icon(Icons.add),
        label: Text(l.cvNew),
      ),
      body: list.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.badge_outlined,
                      size: 72,
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 16),
                    Text(l.cvEmpty, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
              children: [
                for (final cv in list)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: cv.design.accent,
                        child: const Icon(Icons.badge_outlined, color: Colors.white),
                      ),
                      title: Text(cv.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${templateLabel(l, cv.template)} • ${date.format(cv.updated)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => CvEditorScreen(cvId: cv.id))),
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) async {
                          if (v == 'rename') {
                            final name = await showTextInputDialog(context, title: l.rename, initial: cv.name);
                            if (name != null && name.trim().isNotEmpty) {
                              cv.name = name.trim();
                              await repo.save(cv);
                            }
                          } else if (v == 'dup') {
                            await repo.duplicate(cv, '${cv.name} (2)');
                          } else if (v == 'delete' && context.mounted) {
                            final ok = await confirmDialog(
                              context,
                              title: l.cvDeleteConfirm,
                              confirmLabel: l.actionDelete,
                            );
                            if (ok) await repo.delete(cv);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'rename', child: Text(l.rename)),
                          PopupMenuItem(value: 'dup', child: Text(l.duplicate)),
                          PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _NewCv {
  const _NewCv(this.arabic, this.template, this.sector, this.sample);
  final bool arabic;
  final CvTemplate template;
  final CvSector sector;
  final bool sample;
}

class _NewCvSheet extends StatefulWidget {
  const _NewCvSheet();

  @override
  State<_NewCvSheet> createState() => _NewCvSheetState();
}

class _NewCvSheetState extends State<_NewCvSheet> {
  late bool _arabic = Directionality.of(context) == TextDirection.rtl;
  CvTemplate _template = CvTemplate.chronological;
  CvSector _sector = CvSector.tech;
  bool _sample = true;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l.cvNew, style: tt.titleLarge),
            const SizedBox(height: 12),
            Text(l.tplContentLanguage, style: tt.labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(l.tplArabicRtl)),
                ButtonSegment(value: false, label: Text(l.tplEnglishLtr)),
              ],
              selected: {_arabic},
              onSelectionChanged: (s) => setState(() => _arabic = s.first),
            ),
            const SizedBox(height: 12),
            Text(l.cvTemplate, style: tt.labelLarge),
            TemplatePicker(value: _template, onChanged: (t) => setState(() => _template = t)),
            const SizedBox(height: 12),
            Text(l.cvSector, style: tt.labelLarge),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in CvSector.values)
                  ChoiceChip(
                    label: Text(sectorLabel(l, s)),
                    selected: _sector == s,
                    onSelected: (_) => setState(() => _sector = s),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.cvStartWithSample),
              subtitle: Text(l.cvSampleNote),
              value: _sample,
              onChanged: (v) => setState(() => _sample = v),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, _NewCv(_arabic, _template, _sector, _sample)),
              icon: const Icon(Icons.arrow_forward),
              label: Text(l.cvCreate),
            ),
          ],
        ),
      ),
    );
  }
}

/// The four CV layouts as selectable cards.
class TemplatePicker extends StatelessWidget {
  const TemplatePicker({super.key, required this.value, required this.onChanged});
  final CvTemplate value;
  final ValueChanged<CvTemplate> onChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (final t in CvTemplate.values)
          Card(
            margin: const EdgeInsets.symmetric(vertical: 3),
            color: value == t ? cs.primaryContainer : null,
            child: ListTile(
              dense: true,
              leading: Icon(value == t ? Icons.radio_button_checked : Icons.radio_button_off),
              title: Text(templateLabel(l, t)),
              subtitle: Text(templateDesc(l, t)),
              onTap: () => onChanged(t),
            ),
          ),
      ],
    );
  }
}
