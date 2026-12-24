import 'package:flutter/material.dart';

import 'page_tint.dart';
import '../theme.dart';
import 'soft_button.dart';
import 'control_animation.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.spa_outlined,
    this.actionLabel,
    this.onAction,
  });
  final String title, message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: K.s5, vertical: 36),
    child: Column(
      children: [
        SpringValue(
          value: 1,
          from: .86,
          spring: releaseSpring,
          builder: (context, v, child) =>
              Transform.scale(scale: v, child: child),
          child: Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: context.tint,
              borderRadius: BorderRadius.circular(K.rXl),
            ),
            child: Icon(icon, size: 42, color: K.onTint),
          ),
        ),
        const SizedBox(height: K.s5),
        Text(title, style: K.h2, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: K.body, textAlign: TextAlign.center),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          SoftButton(onPressed: onAction, label: actionLabel!),
        ],
      ],
    ),
  );
}
