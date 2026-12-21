import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import '../../core/backup/backup_service.dart';
import '../../core/storage/app_paths.dart';
import '../../core/storage/hive_store.dart';
import '../../core/storage/library_repository.dart';
import '../../core/utils/format.dart';
import '../../l10n/gen/app_localizations.dart';
import '../../shared/dialogs.dart';
import '../../shared/file_actions.dart';
import '../editor/studio_project.dart';
import '../settings/about_screen.dart';

/// Optional cloud features. The app has no account and no cloud SDK: it uses
/// Android's own file picker, where Google Drive, Dropbox, OneDrive… appear
/// when their apps are installed. Nothing is sent anywhere unless the user
/// picks a destination.
class CloudBackupScreen extends StatefulWidget {
  const CloudBackupScreen({super.key});

  @override
  State<CloudBackupScreen> createState() => _CloudBackupScreenState();
}

class _CloudBackupScreenState extends State<CloudBackupScreen> {
  Future<void> _importPdfs() async {
    final l = AppLocalizations.of(context);
    final repo = context.read<LibraryRepository>();
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    final paths = [
      for (final f in files)
        if (f.path != null) (f.path!, f.name),
    ];
    if (paths.isEmpty || !mounted) return;
    await runWithProgress(context, () async {
      for (final (path, name) in paths) {
        await repo.add(path, displayName: name);
      }
    });
    if (mounted) showSnack(context, l.cloudImported(paths.length));
  }

  Future<void> _savePdf() async {
    final l = AppLocalizations.of(context);
    final repo = context.read<LibraryRepository>();
    if (repo.items.isEmpty) {
      showSnack(context, l.cloudLibraryEmpty);
      return;
    }
    final item = await showModalBottomSheet<LibraryItem>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.75),
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final i in repo.items)
                ListTile(
                  leading: const Icon(Icons.picture_as_pdf_outlined),
                  title: Text(i.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(formatBytes(i.sizeBytes)),
                  onTap: () => Navigator.pop(c, i),
                ),
            ],
          ),
        ),
      ),
    );
    if (item != null && mounted) await FileActions.saveToDevice(context, item.path);
  }

  Future<void> _backup() async {
    final l = AppLocalizations.of(context);
    final out = File(p.join(AppPaths.instance.work.path, 'arabic-pdf-backup ${fileStamp()}.zip'));
    final info = await runWithProgress<BackupInfo>(context, () async {
      await HiveStore.flushAll();
      return BackupService.instance.create(out, appVersion: AboutScreen.version);
    }, message: l.cloudBackupWorking);
    if (info == null || !mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.task_alt),
              title: Text(p.basename(out.path)),
              subtitle: Text(l.cloudBackupSummary(info.files, formatBytes(out.lengthSync()))),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.cloud_upload_outlined),
              title: Text(l.cloudSaveBackup),
              subtitle: Text(l.cloudSaveBackupDesc),
              onTap: () async {
                Navigator.pop(c);
                await FileActions.saveToDevice(context, out.path);
              },
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(l.actionShare),
              onTap: () async {
                Navigator.pop(c);
                await FileActions.share([out.path]);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _restore() async {
    final l = AppLocalizations.of(context);
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    if (files.isEmpty || files.first.path == null || !mounted) return;
    final file = File(files.first.path!);
    Object? error;
    final info = await runWithProgress<BackupInfo?>(context, () async {
      try {
        return await BackupService.instance.inspect(file);
      } catch (e) {
        error = e;
        return null;
      }
    });
    if (!mounted) return;
    if (info == null) {
      showSnack(context, l.cloudRestoreInvalid('$error'));
      return;
    }
    final date = MaterialLocalizations.of(context).formatMediumDate(info.created);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.restore),
        title: Text(l.cloudRestoreConfirmTitle),
        content: Text(l.cloudRestoreConfirm(date, info.files, formatBytes(info.bytes))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.cloudRestore)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await runWithProgress(context, () => BackupService.instance.stageRestore(file));
    if (!mounted) return;
    setState(() {});
    await _askRestart();
  }

  Future<void> _askRestart() async {
    final l = AppLocalizations.of(context);
    final close = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.restart_alt),
        title: Text(l.cloudRestoreReady),
        content: Text(l.cloudRestoreReadyDesc),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l.cloudLater)),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l.cloudCloseApp)),
        ],
      ),
    );
    if (close == true) await SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final pending = BackupService.instance.hasPendingRestore;
    return Scaffold(
      appBar: AppBar(title: Text(l.cloudTitle)),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.symmetric(vertical: 8),
            children: [
              Card(
                margin: const EdgeInsets.all(16),
                color: theme.colorScheme.secondaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.cloud_off_outlined, color: theme.colorScheme.onSecondaryContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(l.cloudIntro, style: TextStyle(color: theme.colorScheme.onSecondaryContainer)),
                      ),
                    ],
                  ),
                ),
              ),
              if (pending)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  color: theme.colorScheme.tertiaryContainer,
                  child: ListTile(
                    leading: const Icon(Icons.restart_alt),
                    title: Text(l.cloudRestoreReady),
                    subtitle: Text(l.cloudRestoreReadyDesc),
                    trailing: TextButton(
                      onPressed: () async {
                        await BackupService.instance.cancelPending();
                        setState(() {});
                      },
                      child: Text(l.actionCancel),
                    ),
                  ),
                ),
              _Section(l.cloudFiles),
              ListTile(
                leading: const Icon(Icons.cloud_download_outlined),
                title: Text(l.cloudImport),
                subtitle: Text(l.cloudImportDesc),
                onTap: _importPdfs,
              ),
              ListTile(
                leading: const Icon(Icons.cloud_upload_outlined),
                title: Text(l.cloudSave),
                subtitle: Text(l.cloudSaveDesc),
                onTap: _savePdf,
              ),
              const Divider(height: 32),
              _Section(l.cloudBackupSection),
              ListTile(
                leading: const Icon(Icons.backup_outlined),
                title: Text(l.cloudBackup),
                subtitle: Text(l.cloudBackupDesc),
                onTap: _backup,
              ),
              ListTile(
                leading: const Icon(Icons.settings_backup_restore),
                title: Text(l.cloudRestore),
                subtitle: Text(l.cloudRestoreDesc),
                onTap: _restore,
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(l.cloudSyncTip, style: theme.textTheme.bodySmall),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      title,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
