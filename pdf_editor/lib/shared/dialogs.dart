import 'package:material_ui/material_ui.dart';

import '../l10n/gen/app_localizations.dart';
import 'error_text.dart';

Future<String?> showPasswordDialog(BuildContext context, {bool wrong = false}) {
  final l = AppLocalizations.of(context);
  final controller = TextEditingController();
  var obscure = true;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog(
        icon: const Icon(Icons.lock_outline),
        title: Text(l.passwordRequired),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.passwordPrompt),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              obscureText: obscure,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: l.password,
                errorText: wrong ? l.wrongPassword : null,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => obscure = !obscure),
                ),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
          FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text(l.actionOk)),
        ],
      ),
    ),
  );
}

Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
  int maxLines = 1,
  TextDirection? textDirection,
}) {
  final l = AppLocalizations.of(context);
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLines: maxLines,
        minLines: 1,
        textDirection: textDirection,
        decoration: InputDecoration(hintText: hint, border: const OutlineInputBorder()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.actionCancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: Text(l.actionOk)),
      ],
    ),
  );
}

Future<bool> confirmDialog(BuildContext context, {required String title, String? body, String? confirmLabel}) async {
  final l = AppLocalizations.of(context);
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.actionCancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(confirmLabel ?? l.actionOk)),
      ],
    ),
  );
  return r ?? false;
}

void showSnack(BuildContext context, String message, {SnackBarAction? action}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), action: action, behavior: SnackBarBehavior.floating));
}

/// Runs [task] behind a modal progress dialog and returns its result.
Future<T?> runWithProgress<T>(BuildContext context, Future<T> Function() task, {String? message}) async {
  final l = AppLocalizations.of(context);
  final nav = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    useRootNavigator: true,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            const SizedBox(width: 20),
            Expanded(child: Text(message ?? l.processing)),
          ],
        ),
      ),
    ),
  );
  var closed = false;
  void close() {
    if (!closed) {
      closed = true;
      nav.pop();
    }
  }

  try {
    final r = await task();
    close();
    return r;
  } catch (e) {
    close();
    if (context.mounted) showSnack(context, friendlyErrorMessage(l, e));
    return null;
  }
}
