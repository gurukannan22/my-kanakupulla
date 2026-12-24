import 'package:flutter/material.dart';

/// Keep the label and the value readable rather than crowding one off-screen.
/// At standard width the two areas align side by side; on compact or
/// enlarged layouts the value follows the label in reading order.
class AdaptivePair extends StatelessWidget {
  const AdaptivePair({
    super.key,
    required this.primary,
    required this.secondary,
    this.even = false,
    this.top = false,
  });
  final Widget primary, secondary;

  /// Two halves of one height, such as tiles, stretched when stacked.
  final bool even;

  /// Two halves aligned at the top, such as form fields.
  final bool top;

  /// Whether text is large enough that pairs stack.
  static bool isLarge(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) > 19;

  /// For a text button as [secondary]: its label ends where amounts end, or
  /// starts where they start once stacked.
  static ButtonStyle buttonStyle(BuildContext context) => TextButton.styleFrom(
    padding: EdgeInsets.zero,
    minimumSize: const Size(48, 48),
    alignment: isLarge(context)
        ? AlignmentDirectional.centerStart
        : AlignmentDirectional.centerEnd,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stack = constraints.maxWidth < 210 || isLarge(context);
      if (stack) {
        return Column(
          crossAxisAlignment: even || top
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [
            primary,
            SizedBox(
              height: top
                  ? 12
                  : even
                  ? 8
                  : 5,
            ),
            secondary,
          ],
        );
      }
      if (even) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: primary),
              const SizedBox(width: 8),
              Expanded(child: secondary),
            ],
          ),
        );
      }
      if (top) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: primary),
            const SizedBox(width: 12),
            Expanded(child: secondary),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: primary),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .46),
            child: secondary,
          ),
        ],
      );
    },
  );
}
