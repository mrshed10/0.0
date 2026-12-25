import 'package:material_ui/material_ui.dart';

/// Scrolls its nearest scrollable so that [child] is fully in view whenever
/// [selected] turns true, e.g. a ribbon tab chosen at the edge of the strip.
class RevealWhenSelected extends StatefulWidget {
  const RevealWhenSelected({super.key, required this.selected, required this.child});
  final bool selected;
  final Widget child;

  @override
  State<RevealWhenSelected> createState() => _RevealWhenSelectedState();
}

class _RevealWhenSelectedState extends State<RevealWhenSelected> {
  @override
  void initState() {
    super.initState();
    if (widget.selected) _reveal(animate: false);
  }

  @override
  void didUpdateWidget(RevealWhenSelected old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _reveal(animate: true);
  }

  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || Scrollable.maybeOf(context) == null) return;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: animate ? const Duration(milliseconds: 220) : Duration.zero,
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
