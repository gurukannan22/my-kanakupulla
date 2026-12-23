import 'package:flutter/material.dart';

import 'control_animation.dart';

Future<bool> confirmRemoval(
  BuildContext context, {
  String title = 'Delete this entry?',
  String? message,
  String action = 'Delete',
}) async =>
    await showSnappyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
