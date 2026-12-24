import 'package:flutter/material.dart';

import '../theme.dart';

/// A quiet button beside the main one, on a soft fill.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style = FilledButton.styleFrom(
      backgroundColor: K.soft,
      foregroundColor: K.text,
      padding: const EdgeInsets.symmetric(horizontal: K.s3),
      textStyle: K.title,
    );
    final text = FittedBox(fit: BoxFit.scaleDown, child: Text(label));
    return icon == null
        ? FilledButton(onPressed: onPressed, style: style, child: text)
        : FilledButton.icon(
            onPressed: onPressed,
            style: style,
            icon: Icon(icon, size: 20),
            label: text,
          );
  }
}
