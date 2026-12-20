import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../../core/arabic/arabic_text_service.dart';
import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_engine.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/pdf/pdf_input.dart';
import '../../core/pdf/pdf_stamp_service.dart';
import '../../core/storage/library_repository.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../../shared/pdf_access.dart';

/// Lists the AcroForm fields of a PDF and lets the user fill them.
class FormFillScreen extends StatefulWidget {
  const FormFillScreen({super.key, required this.item});
  final LibraryItem item;

  @override
  State<FormFillScreen> createState() => _FormFillScreenState();
}

class _FieldState {
  _FieldState(this.index, this.name, this.kind);
  final int index;
  final String name;
  final String kind; // text, check, radio, combo, list
  String text = '';
  bool checked = false;
  int selected = -1;
  Set<int> selectedSet = {};
  List<String> options = [];
  bool multiline = false;
  bool readOnly = false;
}

class _FormFillScreenState extends State<FormFillScreen> {
  PdfInput? _input;
  List<_FieldState>? _fields;
  bool _flatten = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final input = await PdfAccess.resolve(context, widget.item.path);
    if (input == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      final doc = PdfStampService.load(input);
      final fields = <_FieldState>[];
      final form = doc.form;
      for (var i = 0; i < form.fields.count; i++) {
        final f = form.fields[i];
        final name = f.name ?? 'Field ${i + 1}';
        _FieldState? s;
        if (f is sf.PdfTextBoxField) {
          s = _FieldState(i, name, 'text')
            ..text = f.text
            ..multiline = f.multiline;
        } else if (f is sf.PdfCheckBoxField) {
          s = _FieldState(i, name, 'check')..checked = f.isChecked;
        } else if (f is sf.PdfRadioButtonListField) {
          s = _FieldState(i, name, 'radio')
            ..options = [for (var k = 0; k < f.items.count; k++) f.items[k].value]
            ..selected = f.selectedIndex;
        } else if (f is sf.PdfComboBoxField) {
          s = _FieldState(i, name, 'combo')
            ..options = [for (var k = 0; k < f.items.count; k++) f.items[k].text]
            ..selected = f.selectedIndex;
        } else if (f is sf.PdfListBoxField) {
          s = _FieldState(i, name, 'list')
            ..options = [for (var k = 0; k < f.items.count; k++) f.items[k].text]
            ..selectedSet = f.selectedIndexes.toSet();
        }
        if (s != null) {
          s.readOnly = f.readOnly;
          fields.add(s);
        }
      }
      doc.dispose();
      setState(() {
        _input = input;
        _fields = fields;
      });
    } catch (_) {
      setState(() => _failed = true);
    }
  }

  Future<Uint8List> _apply() async {
    final doc = PdfStampService.load(_input!);
    final session = StampSession();
    try {
      final engine = await ArabicTextService.instance.engine();
      final fm = FontManager.instance;
      final arabicFont = fm.byId(FontManager.defaultFontId);
      final form = doc.form;
      TextSpec flattenSpec(sf.PdfTextBoxField tf, String text) => TextSpec(
        text: text,
        fontPath: arabicFont.path,
        fontSize: (tf.bounds.height * 0.6).clamp(6.0, 14.0),
        width: tf.bounds.width - 4,
      );
      if (_flatten) {
        // Render all values in one batch so the font is embedded only once.
        await engine.prepare([
          for (final s in _fields!)
            if (!s.readOnly && s.kind == 'text' && s.text.isNotEmpty && form.fields[s.index].page != null)
              flattenSpec(form.fields[s.index] as sf.PdfTextBoxField, s.text),
        ], session);
      }
      for (final s in _fields!) {
        final f = form.fields[s.index];
        if (s.readOnly) continue;
        switch (s.kind) {
          case 'text':
            final tf = f as sf.PdfTextBoxField;
            if (_flatten && s.text.isNotEmpty && f.page != null) {
              // Draw the value with the Arabic engine, then flatten the field empty.
              final spec = flattenSpec(tf, s.text);
              final measured = await engine.measure(spec, session);
              final dy = s.multiline ? 2.0 : (tf.bounds.height - measured.height) / 2;
              await engine.draw(f.page!.graphics, spec, Offset(tf.bounds.left + 2, tf.bounds.top + dy), session);
              tf.text = '';
            } else {
              if (Bidi.containsArabic(s.text)) {
                tf.font = sf.PdfTrueTypeFont(File(arabicFont.path).readAsBytesSync(), 11);
                tf.textAlignment = sf.PdfTextAlignment.right;
              }
              tf.text = s.text;
            }
          case 'check':
            (f as sf.PdfCheckBoxField).isChecked = s.checked;
          case 'radio':
            if (s.selected >= 0) (f as sf.PdfRadioButtonListField).selectedIndex = s.selected;
          case 'combo':
            if (s.selected >= 0) (f as sf.PdfComboBoxField).selectedIndex = s.selected;
          case 'list':
            (f as sf.PdfListBoxField).selectedIndexes = s.selectedSet.toList()..sort();
        }
      }
      if (_flatten) {
        form.flattenAllFields();
      } else {
        form.setDefaultAppearance(false);
      }
      return Uint8List.fromList(doc.saveSync());
    } finally {
      doc.dispose();
      session.dispose();
    }
  }

  Future<void> _save({required bool share}) async {
    final l = AppLocalizations.of(context);
    final repo = context.read<LibraryRepository>();
    final bytes = await runWithProgress(context, _apply, message: l.saving);
    if (bytes == null || !mounted) return;
    final base = p.basenameWithoutExtension(widget.item.name);
    final created = await repo.addBytes(bytes, '$base (filled).pdf');
    if (!mounted) return;
    if (share) {
      await FileActions.share([created.path]);
    } else {
      FileActions.showResult(context, created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final fields = _fields;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.actionFillForm),
        actions: [
          if (fields != null && fields.isNotEmpty) ...[
            IconButton(
              tooltip: l.actionShare,
              icon: const Icon(Icons.share_outlined),
              onPressed: () => _save(share: true),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton(onPressed: () => _save(share: false), child: Text(l.actionSave)),
            ),
          ],
        ],
      ),
      body: _failed
          ? Center(child: Text(l.errorOpenFile))
          : fields == null
          ? const Center(child: CircularProgressIndicator())
          : fields.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l.formNoFields, textAlign: TextAlign.center),
              ),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(l.formFieldsCount(fields.length), style: Theme.of(context).textTheme.titleSmall),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _flatten,
                      onChanged: (v) => setState(() => _flatten = v),
                      title: Text(l.formFlatten),
                    ),
                    const Divider(),
                    for (final f in fields) _buildField(f),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildField(_FieldState f) {
    final enabled = !f.readOnly;
    switch (f.kind) {
      case 'text':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: TextFormField(
            initialValue: f.text,
            enabled: enabled,
            minLines: 1,
            maxLines: f.multiline ? 5 : 1,
            decoration: InputDecoration(labelText: f.name),
            onChanged: (v) => setState(() => f.text = v),
            textDirection: Bidi.toFlutter(TextDir.auto, f.text),
          ),
        );
      case 'check':
        return CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: f.checked,
          title: Text(f.name),
          onChanged: enabled ? (v) => setState(() => f.checked = v ?? false) : null,
        );
      case 'radio':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(f.name, style: Theme.of(context).textTheme.labelLarge),
            ),
            RadioGroup<int>(
              groupValue: f.selected,
              onChanged: (v) {
                if (enabled) setState(() => f.selected = v ?? -1);
              },
              child: Column(
                children: [
                  for (var i = 0; i < f.options.length; i++)
                    RadioListTile<int>(
                      contentPadding: EdgeInsets.zero,
                      value: i,
                      enabled: enabled,
                      title: Text(f.options[i]),
                    ),
                ],
              ),
            ),
          ],
        );
      case 'combo':
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: DropdownButtonFormField<int>(
            initialValue: f.selected >= 0 && f.selected < f.options.length ? f.selected : null,
            decoration: InputDecoration(labelText: f.name),
            items: [for (var i = 0; i < f.options.length; i++) DropdownMenuItem(value: i, child: Text(f.options[i]))],
            onChanged: enabled ? (v) => setState(() => f.selected = v ?? -1) : null,
          ),
        );
      default:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(f.name, style: Theme.of(context).textTheme.labelLarge),
            ),
            for (var i = 0; i < f.options.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: f.selectedSet.contains(i),
                title: Text(f.options[i]),
                onChanged: enabled
                    ? (v) => setState(() => v == true ? f.selectedSet.add(i) : f.selectedSet.remove(i))
                    : null,
              ),
          ],
        );
    }
  }
}
