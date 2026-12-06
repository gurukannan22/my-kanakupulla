import 'package:flutter/material.dart';

import '../theme.dart';
import 'icon_square.dart';
import 'k_card.dart';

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
  Widget build(BuildContext context) => KCard(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
    child: Column(
      children: [
        IconSquare(icon, size: 44, radius: 12),
        const SizedBox(height: 14),
        Text(title, style: K.h3, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: K.body, textAlign: TextAlign.center),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ],
    ),
  );
}
