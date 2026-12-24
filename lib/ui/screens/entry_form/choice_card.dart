import 'package:flutter/material.dart';

import '../../common/page_tint.dart';
import '../../common/press_scale.dart';
import '../../theme.dart';

/// White card on the page colour. With two rows an arrow joins them.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard(this.rows, {super.key});
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(K.rMd),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0)
            SizedBox(
              height: 1,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    left: 66,
                    child: ColoredBox(color: K.divider),
                  ),
                  if (rows.length == 2)
                    Positioned(
                      top: -15,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: context.tint,
                        child: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                          color: K.onTint,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          row,
        ],
      ],
    ),
  );
}

class ChoiceIcon extends StatelessWidget {
  const ChoiceIcon(this.icon, {super.key});
  final IconData icon;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 20,
    backgroundColor: context.tint,
    child: Icon(icon, color: K.onTint, size: 21),
  );
}

class ChoiceRow extends StatelessWidget {
  const ChoiceRow({
    super.key,
    required this.leading,
    required this.label,
    required this.value,
    required this.onTap,
    this.trailing,
  });
  final Widget leading;
  final String label, value;
  final String? trailing;

  /// Null when the value is fixed.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final note = trailing == null
        ? null
        : Text(
            trailing!,
            style: K.small.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
    return Semantics(
      button: onTap != null,
      child: PressInk(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, K.s3, 11),
          child: Row(
            children: [
              leading,
              const SizedBox(width: K.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: K.label),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.title,
                    ),
                    if (large) ?note,
                  ],
                ),
              ),
              if (!large && note != null) ...[
                const SizedBox(width: K.s2),
                note,
              ],
              const SizedBox(width: K.s1),
              Icon(
                Icons.expand_more_rounded,
                color: onTap == null ? Colors.transparent : K.text,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small choice on the page colour, above the keypad.
class QuickChip extends StatelessWidget {
  const QuickChip({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String label, tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      child: Material(
        color: K.onTintTrack,
        borderRadius: BorderRadius.circular(K.s3),
        clipBehavior: Clip.antiAlias,
        child: PressInk(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: K.onTint),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 74),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.label.copyWith(
                        color: K.onTint,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
