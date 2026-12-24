import 'package:flutter/material.dart';

Future<bool> showAppConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String cancelLabel = '取消',
  String confirmLabel = '确认',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsAlignment: MainAxisAlignment.center,
      actions: <Widget>[
        SizedBox(
          width: 112,
          height: 44,
          child: OutlinedButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(cancelLabel),
          ),
        ),
        SizedBox(
          width: 112,
          height: 44,
          child: FilledButton(
            style: FilledButton.styleFrom(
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
            child: Text(confirmLabel),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}
