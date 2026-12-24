import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';
import 'press_scale.dart';
import 'segment_gap.dart';

/// Asks to pick one of [choices], each on its own row. Null when cancelled.
Future<T?> showChoiceDialog<T extends Object>(
  BuildContext context, {
  required String title,
  String? message,
  required Iterable<T> choices,
  required String Function(T) label,
  String? Function(T)? detail,
  Widget Function(T)? leading,
}) => showSnappyDialog<T>(
  context: context,
  builder: (dialog) => AlertDialog(
    scrollable: true,
    title: Text(title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (message != null) ...[Text(message), const SizedBox(height: K.s2)],
        ...divided([
          for (final choice in choices)
            ChoiceDialogRow(
              label: label(choice),
              detail: detail?.call(choice),
              leading: leading?.call(choice),
              onTap: () => Navigator.pop(dialog, choice),
            ),
        ]),
      ],
    ),
    actions: [
      DialogActions(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
        ],
      ),
    ],
  ),
);

/// A row to pick in a dialog. Its text lines up with the dialog's title.
class ChoiceDialogRow extends StatelessWidget {
  const ChoiceDialogRow({
    super.key,
    required this.label,
    required this.onTap,
    this.detail,
    this.leading,
  });
  final String label;
  final String? detail;
  final Widget? leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rXs),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(vertical: K.s2),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              leading,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: K.title),
                  if (detail case final detail? when detail.isNotEmpty)
                    Text(detail, style: K.small),
                ],
              ),
            ),
            const SizedBox(width: K.s2),
            Icon(Icons.chevron_right_rounded, color: K.muted),
          ],
        ),
      ),
    ),
  );
}
