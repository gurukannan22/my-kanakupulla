import 'package:flutter/material.dart';

import 'control_animation.dart';

/// Pops a small mark in when [shown] turns true, such as the tick on a chosen
/// colour, and shrinks it away after. It keeps its space, a mark already there
/// when the page opens stays still, and nothing moves under Reduce Motion.
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.shown, required this.child});
  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final value = shown ? 1.0 : 0.0;
    return ExcludeSemantics(
      excluding: !shown,
      child: SpringValue(
        value: value,
        from: value,
        spring: releaseSpring,
        builder: (context, t, child) => Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.scale(scale: .5 + .5 * t, child: child),
        ),
        child: child,
      ),
    );
  }
}

/// A dot on [child] that grows in when something needs the owner.
class AlertDot extends StatelessWidget {
  const AlertDot({
    super.key,
    required this.shown,
    required this.color,
    required this.child,
  });
  final bool shown;
  final Color color;
  final Widget child;

  static const _size = 9.0;

  @override
  Widget build(BuildContext context) => SpringValue(
    value: shown ? _size : 0,
    from: shown ? _size : 0,
    spring: releaseSpring,
    builder: (context, size, child) => Badge(
      isLabelVisible: size > .5,
      smallSize: size.clamp(0, _size * 1.3),
      backgroundColor: color,
      child: child,
    ),
    child: child,
  );
}

/// Lifts [child] into place once when it first appears, such as the message
/// that says what stopped a save.
class LiftIn extends StatelessWidget {
  const LiftIn({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SpringValue(
    value: 1,
    spring: settleSpring,
    builder: (context, t, child) => Opacity(
      opacity: t.clamp(0.0, 1.0),
      child: Transform.translate(offset: Offset(0, 8 * (1 - t)), child: child),
    ),
    child: child,
  );
}
