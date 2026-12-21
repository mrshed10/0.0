import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/arabic/bidi.dart';
import '../../core/arabic/text_spec.dart';
import '../../core/fonts/font_manager.dart';
import '../../core/storage/app_paths.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/color_palette.dart';

/// A stamp chosen in [showStampSheet].
class StampChoice {
  const StampChoice(this.text, this.color, {this.date});
  final String text;
  final Color color;

  /// Date line under the text, if any.
  final String? date;
}

/// Ready-made stamps (text, color). Arabic and English variants.
const kStampPresets = <(String, Color)>[
  ('معتمد', Color(0xFF2E7D32)),
  ('APPROVED', Color(0xFF2E7D32)),
  ('مدفوع', Color(0xFF1565C0)),
  ('PAID', Color(0xFF1565C0)),
  ('سري', Color(0xFFC62828)),
  ('CONFIDENTIAL', Color(0xFFC62828)),
  ('عاجل', Color(0xFFEF6C00)),
  ('URGENT', Color(0xFFEF6C00)),
  ('مرفوض', Color(0xFFB71C1C)),
  ('REJECTED', Color(0xFFB71C1C)),
  ('مسودة', Color(0xFF616161)),
  ('DRAFT', Color(0xFF616161)),
  ('نسخة طبق الأصل', Color(0xFF4527A0)),
  ('COPY', Color(0xFF4527A0)),
];

/// Bold family used for stamps (Cairo when bundled).
String stampFamily() => FontManager.instance.byId('cairo').family;

/// Lets the user pick a preset or type a custom stamp, choose its color
/// (unified color editor) and add today's date.
Future<StampChoice?> showStampSheet(BuildContext context, {EyedropperSource? eyedropper}) {
  return showModalBottomSheet<StampChoice>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _StampSheet(eyedropper: eyedropper),
  );
}

class _StampSheet extends StatefulWidget {
  const _StampSheet({this.eyedropper});
  final EyedropperSource? eyedropper;

  @override
  State<_StampSheet> createState() => _StampSheetState();
}

class _StampSheetState extends State<_StampSheet> {
  final _text = TextEditingController(text: kStampPresets.first.$1);
  Color _color = kStampPresets.first.$2;
  bool _withDate = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _date => intl.DateFormat('yyyy/MM/dd').format(DateTime.now());

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final family = stampFamily();
    final text = _text.text.trim();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l.addStamp, style: t.textTheme.titleLarge),
              const SizedBox(height: 12),
              // Live preview.
              Center(
                child: Transform.rotate(
                  angle: -8 * math.pi / 180,
                  child: _StampPreview(
                    text: text.isEmpty ? '…' : text,
                    color: _color,
                    family: family,
                    date: _withDate ? _date : null,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(l.stampPresets, style: t.textTheme.labelLarge),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final (label, color) in kStampPresets)
                    ChoiceChip(
                      label: Text(
                        label,
                        style: TextStyle(color: color, fontWeight: FontWeight.w700, fontFamily: family),
                      ),
                      selected: text == label && _color == color,
                      onSelected: (_) => setState(() {
                        _text.text = label;
                        _color = color;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      textDirection: Bidi.toFlutter(TextDir.auto, _text.text),
                      decoration: InputDecoration(labelText: l.stampCustom, border: const OutlineInputBorder()),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: l.color,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () async {
                        final c = await showColorPicker(context, _color, eyedropper: widget.eyedropper);
                        if (c != null) setState(() => _color = c);
                      },
                      child: SwatchDot(color: _color, size: 40),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l.stampDate),
                subtitle: Text('\u2066$_date\u2069'),
                value: _withDate,
                onChanged: (v) => setState(() => _withDate = v),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: text.isEmpty
                    ? null
                    : () => Navigator.pop(context, StampChoice(text, _color, date: _withDate ? _date : null)),
                icon: const Icon(Icons.approval_outlined),
                label: Text(l.addStamp),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StampPreview extends StatelessWidget {
  const _StampPreview({required this.text, required this.color, required this.family, this.date});
  final String text;
  final Color color;
  final String family;
  final String? date;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _StampPainter(text: text, color: color, family: family, date: date, scale: 1),
    size: _StampPainter(text: text, color: color, family: family, date: date, scale: 1).measure(),
  );
}

/// Draws a rubber-stamp: double rounded border, bold text, optional date.
class _StampPainter extends CustomPainter {
  _StampPainter({required this.text, required this.color, required this.family, this.date, required this.scale});
  final String text;
  final Color color;
  final String family;
  final String? date;
  final double scale;

  TextPainter _main() => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(fontFamily: family, fontSize: 28 * scale, fontWeight: FontWeight.w700, color: color),
    ),
    textDirection: Bidi.toFlutter(TextDir.auto, text),
    textAlign: TextAlign.center,
  )..layout();

  TextPainter? _sub() => date == null
      ? null
      : (TextPainter(
          text: TextSpan(
            text: date,
            style: TextStyle(fontFamily: family, fontSize: 13 * scale, fontWeight: FontWeight.w700, color: color),
          ),
          textDirection: TextDirection.ltr,
        )..layout());

  double get _padX => 20 * scale;
  double get _padY => 10 * scale;

  Size measure() {
    final m = _main(), s = _sub();
    final size = Size(math.max(m.width, s?.width ?? 0) + 2 * _padX, m.height + (s == null ? 0 : s.height) + 2 * _padY);
    m.dispose();
    s?.dispose();
    return size;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outer = 3.5 * scale, inner = 1.2 * scale;
    final r = Radius.circular(10 * scale);
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).deflate(outer / 2 + scale), r),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = outer,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius((Offset.zero & size).deflate(outer + 4 * scale), r * 0.7),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = inner,
    );
    final m = _main(), s = _sub();
    m.paint(canvas, Offset((size.width - m.width) / 2, _padY));
    s?.paint(canvas, Offset((size.width - s.width) / 2, _padY + m.height));
    m.dispose();
    s?.dispose();
  }

  @override
  bool shouldRepaint(covariant _StampPainter old) =>
      old.text != text || old.color != color || old.date != date || old.family != family;
}

/// Renders [choice] to a transparent PNG in the app's assets and returns its
/// path and size in logical units (points at 100%).
Future<(String, Size)> renderStampImage(StampChoice choice) async {
  const scale = 4.0;
  final painter = _StampPainter(
    text: choice.text,
    color: choice.color,
    family: stampFamily(),
    date: choice.date,
    scale: scale,
  );
  final size = painter.measure();
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(size.width.ceil(), size.height.ceil());
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  final path = p.join(AppPaths.instance.assets.path, 'stamp-${const Uuid().v4()}.png');
  await File(path).writeAsBytes(data!.buffer.asUint8List(), flush: true);
  return (path, size / scale);
}
