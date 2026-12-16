import 'package:flutter/material.dart';

import '../theme.dart';

/// Tinted informational panel.
class Notice extends StatelessWidget {
  const Notice(
    this.text, {
    super.key,
    this.tone,
    this.leading,
    this.icon = Icons.info_outline_rounded,
  });
  final String text;
  final Tone? tone;
  Tone get _tone => tone ?? K.notice;
  final IconData icon;
  final Widget? leading;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: _tone.bg,
      borderRadius: BorderRadius.circular(K.rSm),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        leading ?? Icon(icon, size: 17, color: _tone.fg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: _tone.fg),
          ),
        ),
      ],
    ),
  );
}
