import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/cv/cv_model.dart';
import '../../l10n/gen/app_localizations.dart';
import '../tools/tool_widgets.dart';

/// Ready-made "Label" names for personal detail fields, in the CV's
/// content language.
List<String> cvFieldSuggestions(bool arabic) => arabic
    ? const [
        'الجنسية',
        'تاريخ الميلاد',
        'مكان الميلاد',
        'الحالة الاجتماعية',
        'رخصة القيادة',
        'الجنس',
        'رقم الهوية',
        'الخدمة العسكرية',
        'العنوان',
      ]
    : const [
        'Nationality',
        'Date of birth',
        'Place of birth',
        'Marital status',
        'Driving licence',
        'Gender',
        'ID number',
        'Military service',
        'Address',
      ];

/// Ready-made titles for extra sections.
List<String> cvSectionSuggestions(bool arabic) => arabic
    ? const ['العمل التطوعي', 'الدورات التدريبية', 'الجوائز', 'المنشورات', 'العضويات', 'المعرّفون', 'معلومات إضافية']
    : const ['Volunteering', 'Training courses', 'Awards', 'Publications', 'Memberships', 'References', 'Additional'];

/// Result of [showCvSectionDialog].
class CvSectionEdit {
  const CvSectionEdit(this.title, this.fontId);

  /// Empty = default title.
  final String title;

  /// Null = the CV's fonts.
  final String? fontId;
}

/// Rename a section and choose its font.
Future<CvSectionEdit?> showCvSectionDialog(
  BuildContext context, {
  required String title,
  required String defaultTitle,
  String? fontId,
  bool arabic = true,
}) => showDialog<CvSectionEdit>(
  context: context,
  builder: (_) => _SectionDialog(title: title, defaultTitle: defaultTitle, fontId: fontId, arabic: arabic),
);

class _SectionDialog extends StatefulWidget {
  const _SectionDialog({required this.title, required this.defaultTitle, this.fontId, required this.arabic});
  final String title;
  final String defaultTitle;
  final String? fontId;
  final bool arabic;

  @override
  State<_SectionDialog> createState() => _SectionDialogState();
}

class _SectionDialogState extends State<_SectionDialog> {
  late final _title = TextEditingController(text: widget.title);
  late String? _font = widget.fontId;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.cvSectionOptions),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l.cvSectionTitle,
                hintText: widget.defaultTitle,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: l.cvSectionTitleReset,
                  icon: const Icon(Icons.restart_alt),
                  onPressed: () => _title.clear(),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l.cvSectionOwnFont),
              value: _font != null,
              onChanged: (v) => setState(() => _font = v ? 'cairo' : null),
            ),
            if (_font != null) FontDropdown(value: _font!, onChanged: (v) => setState(() => _font = v)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.actionCancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, CvSectionEdit(_title.text.trim(), _font)),
          child: Text(l.actionOk),
        ),
      ],
    );
  }
}

/// Add a section: title (with suggestions) and layout.
Future<CvCustomSection?> showAddCvSectionDialog(BuildContext context, {required bool arabic}) =>
    showDialog<CvCustomSection>(
      context: context,
      builder: (_) => _AddSectionDialog(arabic: arabic),
    );

class _AddSectionDialog extends StatefulWidget {
  const _AddSectionDialog({required this.arabic});
  final bool arabic;

  @override
  State<_AddSectionDialog> createState() => _AddSectionDialogState();
}

class _AddSectionDialogState extends State<_AddSectionDialog> {
  final _title = TextEditingController();
  CvCustomKind _kind = CvCustomKind.bullets;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.cvAddSection),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              textDirection: widget.arabic ? TextDirection.rtl : TextDirection.ltr,
              decoration: InputDecoration(labelText: l.cvSectionTitle, border: const OutlineInputBorder()),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in cvSectionSuggestions(widget.arabic))
                  ActionChip(label: Text(s), onPressed: () => setState(() => _title.text = s)),
              ],
            ),
            const SizedBox(height: 12),
            Text(l.cvSectionLayout, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            SegmentedButton<CvCustomKind>(
              segments: [
                ButtonSegment(
                  value: CvCustomKind.bullets,
                  icon: const Icon(Icons.format_list_bulleted),
                  label: Text(l.cvKindBullets),
                ),
                ButtonSegment(value: CvCustomKind.text, icon: const Icon(Icons.notes), label: Text(l.cvKindText)),
                ButtonSegment(
                  value: CvCustomKind.fields,
                  icon: const Icon(Icons.table_rows_outlined),
                  label: Text(l.cvKindFields),
                ),
              ],
              selected: {_kind},
              onSelectionChanged: (s) => setState(() => _kind = s.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l.actionCancel)),
        FilledButton(
          onPressed: _title.text.trim().isEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  CvCustomSection(id: const Uuid().v4(), title: _title.text.trim(), kind: _kind),
                ),
          child: Text(l.actionOk),
        ),
      ],
    );
  }
}

/// "Label: value" rows edited as two fields each, with quick-add chips.
/// The text stays one "Label: value" line per row.
class CvFieldsEditor extends StatefulWidget {
  const CvFieldsEditor({super.key, required this.text, required this.onChanged, required this.arabic});
  final String text;
  final ValueChanged<String> onChanged;
  final bool arabic;

  @override
  State<CvFieldsEditor> createState() => _CvFieldsEditorState();
}

class _Row {
  _Row(String label, String value)
    : label = TextEditingController(text: label),
      value = TextEditingController(text: value);
  final TextEditingController label;
  final TextEditingController value;

  void dispose() {
    label.dispose();
    value.dispose();
  }
}

class _CvFieldsEditorState extends State<CvFieldsEditor> {
  late final List<_Row> _rows = [
    for (final line in widget.text.split('\n'))
      if (line.trim().isNotEmpty)
        line.contains(':')
            ? _Row(line.substring(0, line.indexOf(':')).trim(), line.substring(line.indexOf(':') + 1).trim())
            : _Row('', line.trim()),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _emit() => widget.onChanged(
    [
      for (final r in _rows)
        if (r.label.text.trim().isNotEmpty || r.value.text.trim().isNotEmpty)
          r.label.text.trim().isEmpty ? r.value.text.trim() : '${r.label.text.trim()}: ${r.value.text.trim()}',
    ].join('\n'),
  );

  void _add(String label) {
    setState(() => _rows.add(_Row(label, '')));
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final dir = widget.arabic ? TextDirection.rtl : TextDirection.ltr;
    final used = {for (final r in _rows) r.label.text.trim()};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in _rows.indexed)
          Padding(
            key: ObjectKey(r),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: r.label,
                    textDirection: dir,
                    decoration: InputDecoration(
                      labelText: l.cvFieldLabel,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => _emit(),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: r.value,
                    textDirection: dir,
                    decoration: InputDecoration(
                      labelText: l.cvFieldValue,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (_) => _emit(),
                  ),
                ),
                IconButton(
                  tooltip: l.actionDelete,
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    setState(() => _rows.removeAt(i).dispose());
                    _emit();
                  },
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in cvFieldSuggestions(widget.arabic))
              if (!used.contains(s))
                ActionChip(avatar: const Icon(Icons.add, size: 16), label: Text(s), onPressed: () => _add(s)),
            ActionChip(
              avatar: const Icon(Icons.edit_note, size: 16),
              label: Text(l.cvCustomField),
              onPressed: () => _add(''),
            ),
          ],
        ),
      ],
    );
  }
}
