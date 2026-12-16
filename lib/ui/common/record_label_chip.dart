import 'package:flutter/material.dart';

import '../theme.dart';

/// Bright, readable label chip colours, picked by the label's text.
const recordLabelColors = [
  Color(0xffe88fae),
  Color(0xfff2c16b),
  Color(0xff9db8ee),
  Color(0xff8fd1a8),
  Color(0xffc39be6),
  Color(0xfff0a07a),
];

Color recordLabelColor(String label) {
  var hash = 0;
  for (final unit in label.toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return recordLabelColors[hash % recordLabelColors.length];
}

/// A filled, rounded label chip; [onDeleted] adds a remove button.
class RecordLabelChip extends StatelessWidget {
  const RecordLabelChip(this.label, {super.key, this.onDeleted});
  final String label;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final color = recordLabelColor(label);
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: EdgeInsets.fromLTRB(10, 3, onDeleted == null ? 10 : 4, 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(K.rSm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: K.small.copyWith(
                color: const Color(0xff2b2b2b),
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
          if (onDeleted != null)
            IconButton(
              tooltip: 'Remove label $label',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: onDeleted,
              icon: const Icon(Icons.cancel, color: Colors.white),
            ),
        ],
      ),
    );
  }
}
