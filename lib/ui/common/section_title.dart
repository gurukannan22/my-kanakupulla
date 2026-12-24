import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptive_pair.dart';
import 'row_inset.dart';

/// A section's name in line with the rows below it, with a count or a text
/// button on the right.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.note,
    this.action,
    this.onAction,
  });
  final String title;

  /// Quiet text on the right, such as "4 active".
  final String? note;
  final String? subtitle, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: K.h3)),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(subtitle!, style: K.small),
        ],
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
        child: action != null
            ? AdaptivePair(
                primary: heading,
                secondary: TextButton(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: onAction,
                  child: Text(action!),
                ),
              )
            : note != null
            ? AdaptivePair(
                primary: heading,
                secondary: Text(note!, style: K.small.copyWith(fontSize: 15)),
              )
            : Align(
                alignment: AlignmentDirectional.centerStart,
                heightFactor: 1,
                child: heading,
              ),
      ),
    );
  }
}
