import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptive_pair.dart';

/// Section title with an optional subtitle and trailing text action.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onAction,
  });
  final String title;
  final String? subtitle, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: K.h2)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: K.small.copyWith(fontSize: 12.5)),
        ],
      ],
    );
    if (action == null) return heading;
    return AdaptivePair(
      primary: heading,
      secondary: TextButton(onPressed: onAction, child: Text(action!)),
    );
  }
}
