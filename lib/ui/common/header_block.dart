import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'page_tint.dart';
import 'press_scale.dart';

/// The coloured top of a page, right under its app bar. It is the first item
/// of the scrolling list, and its colour continues above it while the list
/// springs back.
class HeaderBlock extends StatelessWidget {
  const HeaderBlock({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
    this.first = true,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Off for a block under another one, which its colour would cover.
  final bool first;

  static const _above = 700.0;

  @override
  Widget build(BuildContext context) {
    final tint = context.tint;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : kSnapDuration;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (first)
          Positioned(
            top: -_above,
            left: 0,
            right: 0,
            height: _above + 1,
            child: AnimatedContainer(duration: duration, color: tint),
          ),
        AnimatedContainer(
          duration: duration,
          width: double.infinity,
          color: tint,
          padding: padding,
          child: OnHeader(child: child),
        ),
      ],
    );
  }
}

/// White text and icons for anything sitting on the coloured header.
class OnHeader extends StatelessWidget {
  const OnHeader({super.key, required this.child});
  final Widget child;

  /// Whether [context] sits on the header, for controls that change colour.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HeaderScope>() != null;

  @override
  Widget build(BuildContext context) => IconTheme.merge(
    data: const IconThemeData(color: K.onTint),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: K.onTint),
      child: _HeaderScope(child: child),
    ),
  );
}

class _HeaderScope extends InheritedWidget {
  const _HeaderScope({required super.child});

  @override
  bool updateShouldNotify(_HeaderScope old) => false;
}

/// A caption, one large figure and an optional line under it.
class HeaderFigure extends StatelessWidget {
  const HeaderFigure({
    super.key,
    required this.label,
    required this.figure,
    this.note,
    this.trailing,
  });
  final String label;

  /// Usually an [AnimatedMoney] or text in [K.heroAmount].
  final Widget figure;
  final String? note;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: K.headerNote),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: figure,
            ),
            if (note?.isNotEmpty ?? false) ...[
              const SizedBox(height: K.s1),
              Text(note!, style: K.headerNote),
            ],
          ],
        ),
      ),
      if (trailing != null) ...[const SizedBox(width: K.s3), trailing!],
    ],
  );
}

/// Smaller figures side by side, such as income and spending.
class HeaderPair extends StatelessWidget {
  const HeaderPair(this.items, {super.key});
  final List<(String, String)> items;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: K.s5,
    runSpacing: K.s2,
    children: [
      for (final (label, value) in items)
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: K.headerNote),
            Text(value, style: K.h2.copyWith(color: K.onTint)),
          ],
        ),
    ],
  );
}

/// Progress on the coloured header. It springs to its value like [KProgress].
class HeaderBar extends StatelessWidget {
  const HeaderBar(this.value, {super.key});
  final double value;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(K.rPill),
    child: SpringValue(
      value: value.clamp(0.0, 1.0),
      builder: (context, v, _) => LinearProgressIndicator(
        value: v.clamp(0.0, 1.0),
        minHeight: 8,
        color: K.onTint,
        backgroundColor: K.onTintFill,
        semanticsValue: '${(value.clamp(0.0, 1.0) * 100).round()}%',
      ),
    ),
  );
}

/// A white round button with its name below, for what people do most here.
class HeaderAction extends StatelessWidget {
  const HeaderAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.tooltip,
  });
  final IconData icon;
  final String label;

  /// Says more than [label] when that is short.
  final String? tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Tooltip(
      message: tooltip ?? label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: tooltip ?? label,
        excludeSemantics: true,
        onTap: onTap,
        child: PressInk(
          borderRadius: BorderRadius.circular(K.rSm),
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: K.s1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 27,
                  backgroundColor: K.onTint,
                  child: Icon(icon, color: context.tint, size: 25),
                ),
                const SizedBox(height: 7),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: K.label.copyWith(
                      color: K.onTint,
                      fontSize: 13,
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
  );
}
