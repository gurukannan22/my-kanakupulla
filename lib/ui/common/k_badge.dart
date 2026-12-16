import 'package:flutter/material.dart';

import '../theme.dart';

/// Small pill-shaped Liquid Glass status badge.
class KBadge extends StatelessWidget {
  const KBadge(this.text, {super.key, this.tone, this.icon});
  final String text;
  final Tone? tone;
  Tone get _tone => tone ?? K.badgeGreen;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: _tone.bg.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(K.rPill),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.75),
        width: 0.8,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: _tone.fg),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _tone.fg,
            ),
          ),
        ),
      ],
    ),
  );
}
