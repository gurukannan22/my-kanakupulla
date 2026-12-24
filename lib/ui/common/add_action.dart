import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// The one place to add something: "+ Add" in the page's colour, in thumb
/// reach. It sits in a `ThumbBar` or the shell's bottom bar, so scrolling never hides it.
class AddAction extends StatelessWidget {
  const AddAction({
    super.key,
    required this.label,
    required this.onPressed,
    this.tooltip,
    this.iconOnly = false,
  });

  /// What gets added, such as "Budget". Kept short to fit beside other tools.
  final String label;

  /// Read out by screen readers; "Add budget" when null.
  final String? tooltip;
  final VoidCallback? onPressed;

  /// Shows the "+" alone, where the dock leaves no room for a word.
  final bool iconOnly;

  static const size = 52.0;

  @override
  Widget build(BuildContext context) {
    final compact = iconOnly || MediaQuery.textScalerOf(context).scale(1) > 1.6;
    final name = tooltip ?? 'Add ${label.toLowerCase()}';
    void add() {
      HapticFeedback.lightImpact();
      onPressed!();
    }

    const icon = Icon(Icons.add_rounded, size: 24);
    return Semantics(
      label: name,
      button: true,
      excludeSemantics: true,
      onTap: add,
      child: Tooltip(
        message: name,
        excludeFromSemantics: true,
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.square(size),
            padding: compact
                ? EdgeInsets.zero
                : const EdgeInsets.only(left: 16, right: 20),
          ),
          onPressed: onPressed == null ? null : add,
          child: compact
              ? icon
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    icon,
                    const SizedBox(width: K.s2),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
