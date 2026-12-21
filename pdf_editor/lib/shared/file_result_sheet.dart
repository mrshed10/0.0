import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../core/storage/library_repository.dart';
import '../core/utils/format.dart';
import '../l10n/gen/app_localizations.dart';
import 'dialogs.dart';
import 'file_actions.dart';

/// "File ready" sheet: save to the device / cloud, share, and optionally
/// keep a copy in the library (PDF and Office files).
Future<void> showFileResultSheet(BuildContext context, File file, {bool onSaveToLibrary = false}) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.task_alt),
            title: Text(p.basename(file.path)),
            subtitle: Text(formatBytes(file.lengthSync())),
          ),
          const Divider(),
          if (onSaveToLibrary)
            ListTile(
              leading: const Icon(Icons.library_add_outlined),
              title: Text(l.saveToLibrary),
              onTap: () async {
                Navigator.pop(c);
                final item = await context.read<LibraryRepository>().add(file.path);
                if (context.mounted) showSnack(context, l.savedTo(item.name));
              },
            ),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: Text(l.actionSaveToDevice),
            onTap: () async {
              Navigator.pop(c);
              await FileActions.saveToDevice(context, file.path);
            },
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined),
            title: Text(l.actionShare),
            onTap: () async {
              Navigator.pop(c);
              await FileActions.share([file.path]);
            },
          ),
        ],
      ),
    ),
  );
}
