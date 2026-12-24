import 'package:flutter/material.dart';

import '../theme.dart';
import 'press_scale.dart';
import 'row_inset.dart';

/// One label and value of a saved record. A tap changes the value.
class EditRow extends StatelessWidget {
  const EditRow(
    this.label,
    this.value, {
    super.key,
    this.onTap,
    this.leading,
    this.note,
  });
  final String label, value;

  /// Null when the value is fixed.
  final VoidCallback? onTap;
  final Widget? leading;

  /// Quiet text under the value, such as the account's balance.
  final String? note;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final title = Text(label, style: K.body);
    final shown = Column(
      crossAxisAlignment: large
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          value,
          textAlign: large ? TextAlign.start : TextAlign.end,
          style: K.title,
        ),
        if (note != null) Text(note!, style: K.small),
      ],
    );
    return Semantics(
      button: onTap != null,
      child: PressInk(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 50),
          child: Padding(
            padding: EdgeInsets.symmetric(
              vertical: K.s2,
              horizontal: RowInset.of(context),
            ),
            child: Row(
              children: [
                if (large)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, shown],
                    ),
                  )
                else ...[
                  title,
                  const SizedBox(width: K.s4),
                  Expanded(child: shown),
                ],
                if (leading != null) ...[const SizedBox(width: K.s2), leading!],
                const SizedBox(width: K.s1),
                // Out by the icon's own margin, so the arrow ends on the edge.
                Transform.translate(
                  offset: const Offset(5, 0),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: onTap == null ? Colors.transparent : K.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
