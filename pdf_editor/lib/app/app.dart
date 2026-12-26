import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../core/platform/incoming_files.dart';
import '../core/storage/library_repository.dart';
import '../features/fonts/fonts_screen.dart';
import '../features/legal/consent_screen.dart';
import '../features/legal/legal_texts.dart';
import '../features/library/library_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/signatures/signatures_screen.dart';
import '../features/tools/tools_screen.dart';
import '../l10n/gen/app_localizations.dart';
import '../shared/dialogs.dart';
import '../shared/error_text.dart';
import 'settings_controller.dart';
import 'theme.dart';

final navigatorKey = GlobalKey<NavigatorState>();

class ArabicPdfApp extends StatelessWidget {
  const ArabicPdfApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return MaterialApp(
      navigatorKey: navigatorKey,
      onGenerateTitle: (c) => AppLocalizations.of(c).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      localeResolutionCallback: (device, supported) {
        if (device != null && supported.any((l) => l.languageCode == device.languageCode)) {
          return Locale(device.languageCode);
        }
        // Arabic-first product: unknown system languages get English.
        return const Locale('en');
      },
      // One-time agreement before first use; stored locally.
      home: settings.consentVersion >= kConsentVersion ? const HomeShell() : const ConsentScreen(),
    );
  }
}

/// Adaptive navigation: bottom bar on phones, rail on tablets/foldables,
/// extended rail on large screens.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  StreamSubscription<IncomingEvent>? _sub;

  @override
  void initState() {
    super.initState();
    IncomingFiles.listen();
    _sub = IncomingFiles.stream.listen(_openIncoming);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final event = await IncomingFiles.initialFile();
      if (event != null) _openIncoming(event);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _openIncoming(IncomingEvent event) async {
    final String path;
    switch (event) {
      case IncomingRejected(:final reason):
        final ctx = navigatorKey.currentContext;
        if (ctx != null && ctx.mounted) {
          final l = AppLocalizations.of(ctx);
          showSnack(ctx, reason == IncomingRejection.tooLarge ? l.incomingTooLarge : l.incomingBlocked);
        }
        return;
      case IncomingFile(path: final p):
        path = p;
    }
    final repo = context.read<LibraryRepository>();
    final LibraryItem item;
    try {
      item = await repo.add(path);
    } catch (e) {
      // e.g. storage full or the sending app revoked access to the file.
      final ctx = navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) showSnack(ctx, friendlyErrorMessage(AppLocalizations.of(ctx), e));
      return;
    }
    // PDFs open in the reader; docx/xlsx/pptx in the Office screen.
    final nav = navigatorKey.currentContext;
    if (nav != null && nav.mounted) await openLibraryItem(nav, item);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final destinations = [
      (Icons.library_books_outlined, Icons.library_books, l.navLibrary),
      (Icons.handyman_outlined, Icons.handyman, l.navTools),
      (Icons.draw_outlined, Icons.draw, l.navSignatures),
      (Icons.font_download_outlined, Icons.font_download, l.navFonts),
      (Icons.settings_outlined, Icons.settings, l.navSettings),
    ];
    const pages = [LibraryScreen(), ToolsScreen(), SignaturesScreen(), FontsScreen(), SettingsScreen()];
    final body = IndexedStack(index: _index, children: pages);

    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 600) {
          return Scaffold(
            body: body,
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: [
                for (final d in destinations)
                  NavigationDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: d.$3),
              ],
            ),
          );
        }
        final extended = c.maxWidth >= 1000;
        return Scaffold(
          body: Row(
            children: [
              NavigationRail(
                extended: extended,
                // Phones in landscape are short: let the destinations scroll.
                scrollable: true,
                selectedIndex: _index,
                labelType: extended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                onDestinationSelected: (i) => setState(() => _index = i),
                leading: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Icon(Icons.picture_as_pdf, size: 36, color: Theme.of(context).colorScheme.primary),
                ),
                destinations: [
                  for (final d in destinations)
                    NavigationRailDestination(icon: Icon(d.$1), selectedIcon: Icon(d.$2), label: Text(d.$3)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: body),
            ],
          ),
        );
      },
    );
  }
}
