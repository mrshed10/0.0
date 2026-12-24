import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/slides/slide_model.dart';
import '../../l10n/gen/app_localizations.dart';
import 'slide_view.dart';

/// Full-screen slide show. Tap or swipe to go forward; a tap near the
/// reading-start edge goes back.
class PresentScreen extends StatefulWidget {
  const PresentScreen({super.key, required this.deck, this.start = 0});
  final Deck deck;
  final int start;

  @override
  State<PresentScreen> createState() => _PresentScreenState();
}

class _PresentScreenState extends State<PresentScreen> {
  late final PageController _pages = PageController(initialPage: widget.start);
  late int _i = widget.start;
  bool _chrome = true;
  Timer? _hide;

  int get _count => widget.deck.slides.length;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.deck.width > widget.deck.height) {
      SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _pages.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([]);
    super.dispose();
  }

  void _scheduleHide() {
    _hide?.cancel();
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _chrome = false);
    });
  }

  void _go(int i) {
    if (i < 0) return;
    if (i > _count) {
      Navigator.pop(context);
      return;
    }
    _pages.animateToPage(i, duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
  }

  void _tap(TapUpDetails d, BoxConstraints box) {
    final x = d.localPosition.dx;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final atStart = rtl ? x > box.maxWidth * 0.75 : x < box.maxWidth * 0.25;
    setState(() => _chrome = true);
    _scheduleHide();
    _go(atStart ? _i - 1 : _i + 1);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: Colors.black,
      body: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          key: const ValueKey('present-area'),
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _tap(d, box),
          child: Stack(
            children: [
              PageView.builder(
                controller: _pages,
                itemCount: _count + 1,
                onPageChanged: (i) => setState(() => _i = i),
                itemBuilder: (context, i) {
                  if (i == _count) {
                    return Center(
                      child: Text(l.deckPresentEnd, style: const TextStyle(color: Colors.white70, fontSize: 18)),
                    );
                  }
                  return Center(
                    child: SlideThumb(deck: widget.deck, slide: widget.deck.slides[i]),
                  );
                },
              ),
              AnimatedOpacity(
                opacity: _chrome ? 1 : 0,
                duration: const Duration(milliseconds: 250),
                child: SafeArea(
                  child: Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_i < _count)
                            Text(l.deckSlideOf(_i + 1, _count), style: const TextStyle(color: Colors.white70)),
                          IconButton(
                            key: const ValueKey('present-close'),
                            color: Colors.white,
                            tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                            onPressed: () => Navigator.pop(context),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
