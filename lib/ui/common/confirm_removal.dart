import 'package:flutter/material.dart';

import 'control_animation.dart';
import 'dialog_actions.dart';
import '../theme.dart';

Future<bool> confirmRemoval(
  BuildContext context, {
  String title = 'Delete this entry?',
  String? message,
  String action = 'Delete',
  bool destructive = true,
}) async =>
    await showSnappyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: message == null ? null : Text(message),
        actions: [
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: destructive
                    ? FilledButton.styleFrom(backgroundColor: K.destructiveFill)
                    : null,
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(action),
              ),
            ],
          ),
        ],
      ),
    ) ??
    false;
