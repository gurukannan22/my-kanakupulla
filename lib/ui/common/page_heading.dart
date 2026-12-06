import 'package:flutter/material.dart';

import '../theme.dart';
import 'eyebrow.dart';

/// Eyebrow + large heading (ending in an accent dot) + supporting line.
class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
  });
  final String? eyebrow;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final dot = title.endsWith('.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[Eyebrow(eyebrow!), const SizedBox(height: 10)],
        Semantics(
          header: true,
          child: Text.rich(
            TextSpan(
              text: dot ? title.substring(0, title.length - 1) : title,
              children: [
                if (dot)
                  TextSpan(
                    text: '.',
                    style: TextStyle(color: K.accentDot),
                  ),
              ],
            ),
            style: K.h1,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, style: K.body),
        ],
      ],
    );
  }
}
