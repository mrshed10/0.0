import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart' as rx;
import 'package:provider/provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

import '../../core/cv/cv_document.dart';
import '../../core/cv/cv_model.dart';
import '../../core/cv/cv_repository.dart';
import '../../core/cv/cv_samples.dart';
import '../../core/document/doc_render_service.dart';
import '../../core/fonts/font_manager.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_result_sheet.dart';
import '../../shared/image_edit/image_edit_screen.dart';
import '../document/doc_preview_screen.dart';
import '../signatures/signatures_screen.dart';
import '../templates/templates_screen.dart' show AccentAndLanguage;
import '../tools/tool_widgets.dart';
import 'cv_labels.dart';
import 'cv_list_screen.dart' show TemplatePicker, exportCvTemplate;
import 'cv_section_widgets.dart';

/// Manual CV + cover letter editor with a live A4 preview. Every word is
/// typed by the user; the optional sample text is a fixed guide.
class CvEditorScreen extends StatefulWidget {
  const CvEditorScreen({super.key, required this.cvId});
  final String cvId;

  @override
  State<CvEditorScreen> createState() => _CvEditorScreenState();
}

class _CvEditorScreenState extends State<CvEditorScreen> {
  late CvData cv;
  late CvRepository _repo;

  /// Bumped when the data is replaced wholesale, to rebuild the form fields.
  int _formRev = 0;
  Timer? _saveTimer;
  Timer? _renderTimer;

  Uint8List? _pdf;
  int _pages = 0;
  int _renderRev = 0;
  bool _rendering = false;
  bool _letter = false;

  @override
  void initState() {
    super.initState();
    _repo = context.read<CvRepository>();
    cv = _repo.byId(widget.cvId)!;
    WidgetsBinding.instance.addPostFrameCallback((_) => _render());
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive ?? false) _repo.save(cv);
    _saveTimer?.cancel();
    _renderTimer?.cancel();
    super.dispose();
  }

  void _changed({bool rebuildForm = false}) {
    setState(() {
      if (rebuildForm) _formRev++;
    });
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 500), () => _repo.save(cv));
    _renderTimer?.cancel();
    _renderTimer = Timer(const Duration(milliseconds: 900), _render);
  }

  Future<void> _render() async {
    final rev = ++_renderRev;
    if (mounted) setState(() => _rendering = true);
    try {
      final doc = await CvDocument.fitted(cv, letter: _letter);
      final bytes = await DocRenderService.render(doc);
      final pdf = sf.PdfDocument(inputBytes: bytes);
      final pages = pdf.pages.count;
      pdf.dispose();
      if (!mounted || rev != _renderRev) return;
      setState(() {
        _pdf = bytes;
        _pages = pages;
      });
    } catch (_) {
      // Keep the last good preview.
    } finally {
      if (mounted && rev == _renderRev) setState(() => _rendering = false);
    }
  }

  Future<void> _export({required bool letter}) async {
    final doc = await runWithProgress(context, () => CvDocument.fitted(cv, letter: letter));
    if (doc == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => DocPreviewScreen(doc: doc)));
  }

  Future<void> _chooseExport() async {
    final l = AppLocalizations.of(context);
    final letter = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.badge_outlined),
              title: Text(l.cvExportCv),
              subtitle: Text(l.cvExportHint),
              onTap: () => Navigator.pop(ctx, false),
            ),
            ListTile(
              leading: const Icon(Icons.mail_outline),
              title: Text(l.cvExportLetter),
              subtitle: Text(l.cvExportHint),
              onTap: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );
    if (letter != null && mounted) await _export(letter: letter);
  }

  Future<void> _clearSample() async {
    final l = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l.cvClearContent,
      body: l.cvClearContentConfirm,
      confirmLabel: l.cvClear,
    );
    if (!ok) return;
    cv.clearContent();
    _changed(rebuildForm: true);
  }

  Future<void> _loadSample() async {
    final l = AppLocalizations.of(context);
    final ok = await confirmDialog(
      context,
      title: l.cvLoadSample,
      body: l.cvLoadSampleConfirm,
      confirmLabel: l.actionOk,
    );
    if (!ok) return;
    applyCvSample(cv);
    _changed(rebuildForm: true);
  }

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 95);
    if (x == null || !mounted) return;
    final cropped = await editImage(context, x.path);
    final kept = await CvRepository.keepImage(cropped ?? x.path);
    cv.photoPath = kept;
    cv.design.showPhoto = true;
    _changed();
  }

  Future<void> _pickSignature() async {
    final s = await pickSignature(context);
    if (s == null) return;
    cv.signaturePath = s.path;
    cv.design.showSignature = true;
    _changed();
  }

  // -------------------------------------------------------------- fields

  TextDirection get _dir => cv.arabic ? TextDirection.rtl : TextDirection.ltr;

  Widget _field(
    String key,
    String label,
    String value,
    ValueChanged<String> onChanged, {
    int lines = 1,
    bool ltr = false,
    String? hint,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: TextFormField(
      key: ValueKey('$key-$_formRev'),
      initialValue: value,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 6,
      keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : TextInputType.text),
      textDirection: ltr ? TextDirection.ltr : _dir,
      decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), isDense: true),
      onChanged: (v) {
        onChanged(v);
        _changed();
      },
    ),
  );

  Widget _sectionTile(CvSection s, List<Widget> children, {bool initiallyExpanded = false}) {
    final l = AppLocalizations.of(context);
    final shown = cv.shows(s);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: initiallyExpanded,
        leading: IconButton(
          tooltip: shown ? l.cvHideSection : l.cvShowSection,
          icon: Icon(shown ? Icons.visibility_outlined : Icons.visibility_off_outlined),
          onPressed: () {
            shown ? cv.hidden.add(s) : cv.hidden.remove(s);
            _changed();
          },
        ),
        title: Text(
          cv.customTitle(s) ?? sectionLabel(l, s),
          style: TextStyle(
            color: shown ? null : Theme.of(context).disabledColor,
            fontFamily: cv.fonts[s.name] == null ? null : FontManager.instance.byId(cv.fonts[s.name]!).family,
          ),
        ),
        subtitle: cv.customTitle(s) == null ? null : Text(sectionLabel(l, s)),
        trailing: IconButton(
          tooltip: l.cvSectionOptions,
          icon: const Icon(Icons.tune),
          onPressed: () => _editSection(s),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: children,
      ),
    );
  }

  Future<void> _editSection(CvSection s) async {
    final e = await showCvSectionDialog(
      context,
      title: cv.customTitle(s) ?? '',
      defaultTitle: CvDocument(cv).defaultSectionTitle(s),
      fontId: cv.fonts[s.name],
      arabic: cv.arabic,
    );
    if (e == null) return;
    e.title.isEmpty ? cv.titles.remove(s.name) : cv.titles[s.name] = e.title;
    e.fontId == null ? cv.fonts.remove(s.name) : cv.fonts[s.name] = e.fontId!;
    _changed();
  }

  Future<void> _addSection() async {
    final c = await showAddCvSectionDialog(context, arabic: cv.arabic);
    if (c == null) return;
    cv.custom.add(c);
    _changed(rebuildForm: true);
  }

  Widget _customTile(int i, CvCustomSection c) {
    final l = AppLocalizations.of(context);
    final disabled = Theme.of(context).disabledColor;
    return Card(
      key: ObjectKey(c),
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: c.content.isEmpty,
        leading: IconButton(
          tooltip: c.hidden ? l.cvShowSection : l.cvHideSection,
          icon: Icon(c.hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
          onPressed: () {
            c.hidden = !c.hidden;
            _changed();
          },
        ),
        title: Text(
          c.title,
          style: TextStyle(
            color: c.hidden ? disabled : null,
            fontFamily: c.fontId == null ? null : FontManager.instance.byId(c.fontId!).family,
          ),
        ),
        subtitle: Text(l.cvCustomSection),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            switch (v) {
              case 'edit':
                final e = await showCvSectionDialog(
                  context,
                  title: c.title,
                  defaultTitle: c.title,
                  fontId: c.fontId,
                  arabic: cv.arabic,
                );
                if (e == null) return;
                if (e.title.isNotEmpty) c.title = e.title;
                c.fontId = e.fontId;
                _changed();
              case 'up':
                cv.custom.insert(i - 1, cv.custom.removeAt(i));
                _changed(rebuildForm: true);
              case 'down':
                cv.custom.insert(i + 1, cv.custom.removeAt(i));
                _changed(rebuildForm: true);
              case 'delete':
                final ok = await confirmDialog(context, title: l.cvDeleteSection, confirmLabel: l.actionDelete);
                if (!ok) return;
                cv.custom.removeAt(i);
                _changed(rebuildForm: true);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit', child: Text(l.cvSectionOptions)),
            if (i > 0) PopupMenuItem(value: 'up', child: Text(l.moveUp)),
            if (i < cv.custom.length - 1) PopupMenuItem(value: 'down', child: Text(l.moveDown)),
            PopupMenuItem(value: 'delete', child: Text(l.actionDelete)),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          if (c.kind == CvCustomKind.fields)
            CvFieldsEditor(
              key: ValueKey('cf-${c.id}-$_formRev'),
              text: c.content,
              arabic: cv.arabic,
              onChanged: (v) {
                c.content = v;
                _changed();
              },
            )
          else
            _field(
              'cs-${c.id}',
              c.title,
              c.content,
              (v) => c.content = v,
              lines: 3,
              hint: c.kind == CvCustomKind.bullets ? l.cvOnePerLine : null,
            ),
        ],
      ),
    );
  }

  Future<void> _saveTemplate() async {
    final l = AppLocalizations.of(context);
    final withContent = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(l.cvTemplateWithContent),
              subtitle: Text(l.cvTemplatePrivacy),
              onTap: () => Navigator.pop(c, true),
            ),
            ListTile(
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: Text(l.cvTemplateLayoutOnly),
              onTap: () => Navigator.pop(c, false),
            ),
          ],
        ),
      ),
    );
    if (withContent == null || !mounted) return;
    final file = await exportCvTemplate(cv, withContent: withContent);
    if (mounted) await showFileResultSheet(context, file);
  }

  Widget _entries(CvSection s, List<CvEntry> list, {required String titleLabel, required String orgLabel}) {
    final l = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, e) in list.indexed)
          Card(
            key: ObjectKey(e),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Column(
                children: [
                  Row(
                    children: [
                      Text('${i + 1}', style: Theme.of(context).textTheme.titleSmall),
                      const Spacer(),
                      IconButton(
                        tooltip: l.moveUp,
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: i == 0
                            ? null
                            : () {
                                list.insert(i - 1, list.removeAt(i));
                                _changed(rebuildForm: true);
                              },
                      ),
                      IconButton(
                        tooltip: l.moveDown,
                        icon: const Icon(Icons.arrow_downward),
                        onPressed: i == list.length - 1
                            ? null
                            : () {
                                list.insert(i + 1, list.removeAt(i));
                                _changed(rebuildForm: true);
                              },
                      ),
                      IconButton(
                        tooltip: l.actionDelete,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () {
                          list.removeAt(i);
                          _changed(rebuildForm: true);
                        },
                      ),
                    ],
                  ),
                  _field('${s.name}-$i-t', titleLabel, e.title, (v) => e.title = v),
                  _field('${s.name}-$i-o', orgLabel, e.org, (v) => e.org = v),
                  Row(
                    children: [
                      Expanded(child: _field('${s.name}-$i-d', l.cvPeriod, e.period, (v) => e.period = v)),
                      const SizedBox(width: 8),
                      Expanded(child: _field('${s.name}-$i-p', l.cvPlace, e.place, (v) => e.place = v)),
                    ],
                  ),
                  _field(
                    '${s.name}-$i-x',
                    l.cvDetails,
                    e.details,
                    (v) => e.details = v,
                    lines: 3,
                    hint: l.cvOnePerLine,
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () {
              list.add(CvEntry());
              _changed(rebuildForm: true);
            },
            icon: const Icon(Icons.add),
            label: Text(l.cvAddEntry),
          ),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------- tabs

  Widget _contentTab() {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final photo = cv.photoPath;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
      children: [
        Card(
          color: cs.secondaryContainer,
          child: ListTile(
            dense: true,
            leading: const Icon(Icons.info_outline),
            title: Text(l.cvManualNote),
            trailing: TextButton(onPressed: _clearSample, child: Text(l.cvClear)),
          ),
        ),
        Card(
          margin: const EdgeInsets.symmetric(vertical: 4),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            initiallyExpanded: true,
            leading: const Icon(Icons.person_outline),
            title: Text(l.cvPersonalInfo),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundImage: photo != null && File(photo).existsSync() ? FileImage(File(photo)) : null,
                    child: photo == null ? const Icon(Icons.add_a_photo_outlined) : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _pickPhoto,
                          icon: const Icon(Icons.photo_outlined),
                          label: Text(l.cvPhoto),
                        ),
                        if (photo != null)
                          IconButton(
                            tooltip: l.cvRemovePhoto,
                            onPressed: () {
                              cv.photoPath = null;
                              _changed();
                            },
                            icon: const Icon(Icons.hide_image_outlined),
                          ),
                        OutlinedButton.icon(
                          onPressed: _pickSignature,
                          icon: const Icon(Icons.gesture),
                          label: Text(cv.signaturePath == null ? l.cvSignature : l.cvChangeSignature),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _field('name', l.cvFullName, cv.fullName, (v) => cv.fullName = v),
              _field('job', l.cvJobTitle, cv.jobTitle, (v) => cv.jobTitle = v),
              _field(
                'email',
                l.cvEmail,
                cv.email,
                (v) => cv.email = v,
                ltr: true,
                keyboard: TextInputType.emailAddress,
              ),
              _field('phone', l.cvPhone, cv.phone, (v) => cv.phone = v, ltr: true, keyboard: TextInputType.phone),
              _field('loc', l.cvLocation, cv.location, (v) => cv.location = v),
              _field('links', l.cvLinks, cv.links, (v) => cv.links = v, lines: 2, ltr: true, hint: l.cvOnePerLine),
            ],
          ),
        ),
        _sectionTile(CvSection.objective, [
          _field('obj', l.cvSecObjective, cv.objective, (v) => cv.objective = v, lines: 3),
        ]),
        _sectionTile(CvSection.personalDetails, [
          CvFieldsEditor(
            key: ValueKey('pd-$_formRev'),
            text: cv.personalDetails,
            arabic: cv.arabic,
            onChanged: (v) {
              cv.personalDetails = v;
              _changed();
            },
          ),
        ]),
        _sectionTile(CvSection.experience, [
          _entries(CvSection.experience, cv.experience, titleLabel: l.cvRole, orgLabel: l.cvCompany),
        ]),
        _sectionTile(CvSection.education, [
          _entries(CvSection.education, cv.education, titleLabel: l.cvDegree, orgLabel: l.cvInstitution),
        ]),
        _sectionTile(CvSection.projects, [
          _entries(CvSection.projects, cv.projects, titleLabel: l.cvProjectName, orgLabel: l.cvProjectRole),
        ]),
        _sectionTile(CvSection.skills, [
          _field('skills', l.cvSecSkills, cv.skills, (v) => cv.skills = v, lines: 4, hint: l.cvSkillsHint),
        ]),
        _sectionTile(CvSection.certificates, [
          _entries(CvSection.certificates, cv.certificates, titleLabel: l.cvCertificate, orgLabel: l.cvIssuer),
        ]),
        _sectionTile(CvSection.languages, [
          _field('langs', l.cvSecLanguages, cv.languages, (v) => cv.languages = v, lines: 2, hint: l.cvLanguagesHint),
        ]),
        _sectionTile(CvSection.achievements, [
          _field(
            'ach',
            l.cvSecAchievements,
            cv.achievements,
            (v) => cv.achievements = v,
            lines: 3,
            hint: l.cvOnePerLine,
          ),
        ]),
        _sectionTile(CvSection.hobbies, [_field('hob', l.cvSecHobbies, cv.hobbies, (v) => cv.hobbies = v, lines: 2)]),
        for (final (i, c) in cv.custom.indexed) _customTile(i, c),
        const SizedBox(height: 8),
        OutlinedButton.icon(onPressed: _addSection, icon: const Icon(Icons.playlist_add), label: Text(l.cvAddSection)),
      ],
    );
  }

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    int divisions,
    String shown,
    ValueChanged<double> set,
  ) => Row(
    children: [
      SizedBox(width: 110, child: Text(label)),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: shown,
          onChanged: (v) {
            set(v);
            _changed();
          },
        ),
      ),
      SizedBox(width: 56, child: Text(shown, textAlign: TextAlign.end)),
    ],
  );

  Widget _designTab() {
    final l = AppLocalizations.of(context);
    final d = cv.design;
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
      children: [
        Text(l.cvTemplate, style: tt.titleSmall),
        TemplatePicker(
          value: cv.template,
          onChanged: (t) {
            cv.template = t;
            _changed();
          },
        ),
        const SizedBox(height: 12),
        AccentAndLanguage(
          arabic: cv.arabic,
          accent: d.accent,
          onArabic: (v) {
            cv.arabic = v;
            _changed(rebuildForm: true);
          },
          onAccent: (c) {
            d.accent = c;
            _changed();
          },
        ),
        const SizedBox(height: 16),
        FontDropdown(
          label: l.tplHeadingFont,
          value: d.headingFontId,
          onChanged: (v) {
            d.headingFontId = v;
            _changed();
          },
        ),
        const SizedBox(height: 16),
        FontDropdown(
          label: l.tplBodyFont,
          value: d.fontId,
          onChanged: (v) {
            d.fontId = v;
            _changed();
          },
        ),
        const SizedBox(height: 12),
        _slider(
          l.fontSize,
          d.fontSize,
          8,
          14,
          12,
          '\u2066${d.fontSize.toStringAsFixed(1)} pt\u2069',
          (v) => d.fontSize = v,
        ),
        _slider(
          l.cvMargins,
          d.marginMm,
          10,
          25,
          15,
          '\u2066${d.marginMm.round()} mm\u2069',
          (v) => d.marginMm = v.roundToDouble(),
        ),
        _slider(
          l.lineSpacing,
          d.lineHeight,
          1.0,
          1.8,
          16,
          '\u2066${d.lineHeight.toStringAsFixed(2)}\u2069',
          (v) => d.lineHeight = v,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.cvOnePage),
          subtitle: Text(l.cvOnePageDesc),
          value: d.onePage,
          onChanged: (v) {
            d.onePage = v;
            _changed();
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.cvShowPhoto),
          value: d.showPhoto,
          onChanged: cv.photoPath == null
              ? null
              : (v) {
                  d.showPhoto = v;
                  _changed();
                },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l.cvShowSignature),
          value: d.showSignature,
          onChanged: cv.signaturePath == null
              ? null
              : (v) {
                  d.showSignature = v;
                  _changed();
                },
        ),
        const Divider(height: 24),
        Text(l.cvSector, style: tt.titleSmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in CvSector.values)
              ChoiceChip(
                label: Text(sectorLabel(l, s)),
                selected: cv.sector == s,
                onSelected: (_) {
                  cv.sector = s;
                  _changed();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _loadSample,
          icon: const Icon(Icons.auto_stories_outlined),
          label: Text(l.cvLoadSample),
        ),
      ],
    );
  }

  Widget _letterTab() {
    final l = AppLocalizations.of(context);
    final c = cv.letter;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 40),
      children: [
        Card(
          color: Theme.of(context).colorScheme.secondaryContainer,
          child: ListTile(dense: true, leading: const Icon(Icons.palette_outlined), title: Text(l.cvLetterSameStyle)),
        ),
        _field('lt-date', l.cvLetterDate, c.date, (v) => c.date = v),
        _field('lt-to', l.cvLetterRecipient, c.recipient, (v) => c.recipient = v, lines: 3, hint: l.cvOnePerLine),
        _field('lt-subj', l.cvLetterSubject, c.subject, (v) => c.subject = v),
        _field('lt-greet', l.cvLetterGreeting, c.greeting, (v) => c.greeting = v),
        _field('lt-body', l.cvLetterBody, c.body, (v) => c.body = v, lines: 10, hint: l.cvLetterBodyHint),
        _field('lt-close', l.cvLetterClosing, c.closing, (v) => c.closing = v),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () => _export(letter: true),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text(l.cvExportLetter),
        ),
      ],
    );
  }

  Widget _previewPane() {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: SegmentedButton<bool>(
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(Icons.badge_outlined), label: Text(l.cvTabCv)),
                    ButtonSegment(value: true, icon: const Icon(Icons.mail_outline), label: Text(l.cvTabLetter)),
                  ],
                  selected: {_letter},
                  onSelectionChanged: (s) {
                    setState(() => _letter = s.first);
                    _render();
                  },
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(Icons.verified_outlined, size: 16, color: cs.primary),
              const SizedBox(width: 4),
              Expanded(child: Text(l.cvAtsNote, style: Theme.of(context).textTheme.bodySmall)),
              if (_pages > 0)
                Text(
                  l.pages(_pages),
                  style: TextStyle(
                    color: cv.design.onePage && _pages > 1 && !_letter ? cs.error : null,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
        if (_rendering) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        Expanded(
          child: _pdf == null
              ? const Center(child: CircularProgressIndicator())
              : rx.PdfViewer.data(
                  _pdf!,
                  sourceName: 'cv-${cv.id}-${_pdf.hashCode}',
                  params: const rx.PdfViewerParams(backgroundColor: Color(0xFF9E9E9E)),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _export(letter: _letter),
                icon: const Icon(Icons.ios_share),
                label: Text(l.cvExportPrint),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final tabs = [
      Tab(icon: const Icon(Icons.edit_note), text: l.cvTabContent),
      Tab(icon: const Icon(Icons.palette_outlined), text: l.cvTabDesign),
      Tab(icon: const Icon(Icons.mail_outline), text: l.cvTabLetterShort),
      if (!wide) Tab(icon: const Icon(Icons.visibility_outlined), text: l.cvTabPreview),
    ];
    final views = [_contentTab(), _designTab(), _letterTab(), if (!wide) _previewPane()];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(cv.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(tooltip: l.cvExportPrint, onPressed: _chooseExport, icon: const Icon(Icons.print_outlined)),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'clear') _clearSample();
                if (v == 'sample') _loadSample();
                if (v == 'template') _saveTemplate();
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'template', child: Text(l.cvSaveTemplate)),
                PopupMenuItem(value: 'clear', child: Text(l.cvClearContent)),
                PopupMenuItem(value: 'sample', child: Text(l.cvLoadSample)),
              ],
            ),
          ],
          bottom: TabBar(tabs: tabs, isScrollable: false),
        ),
        body: wide
            ? Row(
                children: [
                  Expanded(child: TabBarView(children: views)),
                  const VerticalDivider(width: 1),
                  SizedBox(width: MediaQuery.sizeOf(context).width * 0.45, child: _previewPane()),
                ],
              )
            : TabBarView(physics: const NeverScrollableScrollPhysics(), children: views),
      ),
    );
  }
}
