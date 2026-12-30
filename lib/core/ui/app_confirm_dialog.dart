import 'package:flutter/material.dart';

Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String cancelLabel = '取消',
  String confirmLabel = '确认',
  bool destructive = false,
}) async {
  const actionPadding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Focus(
        autofocus: true,
        child: Text(title, textAlign: TextAlign.center),
      ),
      content: Text(message),
      actionsAlignment: MainAxisAlignment.center,
      actions: <Widget>[
        Row(
          children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(padding: actionPadding),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(cancelLabel, textAlign: TextAlign.center),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    padding: actionPadding,
                    backgroundColor: destructive ? Colors.white : null,
                    foregroundColor: destructive
                        ? Theme.of(context).colorScheme.error
                        : null,
                    side: destructive
                        ? BorderSide(
                            color: Theme.of(context).colorScheme.error,
                            strokeAlign: BorderSide.strokeAlignInside,
                          )
                        : null,
                  ),
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(confirmLabel, textAlign: TextAlign.center),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
  return result ?? false;
}
