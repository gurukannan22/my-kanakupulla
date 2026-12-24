import 'package:flutter/material.dart';

import 'control_animation.dart';

/// Plays one short staggered entrance for the [Reveal]s below it. A single
/// controller drives them all, and anything built after it ends (rows that
/// scroll in later, for example) is simply there.
class RevealGroup extends StatefulWidget {
  const RevealGroup({super.key, required this.child});
  final Widget child;

  @override
  State<RevealGroup> createState() => _RevealGroupState();
}

class _RevealGroupState extends State<RevealGroup>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: kRevealDuration,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_motion.isCompleted || _motion.isAnimating) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else {
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _RevealScope(motion: _motion, child: widget.child);
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.motion, required super.child});
  final Animation<double> motion;

  @override
  bool updateShouldNotify(_RevealScope old) => old.motion != motion;
}

/// Rises a few pixels and fades in, [index] steps after the first item.
/// Without a [RevealGroup] above, it shows its child as it is.
class Reveal extends StatefulWidget {
  const Reveal({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  State<Reveal> createState() => _RevealState();
}

class _RevealState extends State<Reveal> {
  static const _travel = 14.0;
  static const _step = 32, _each = 200, _lastStep = 5;

  CurvedAnimation? _curve;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _curve?.dispose();
    final motion = context
        .dependOnInheritedWidgetOfExactType<_RevealScope>()
        ?.motion;
    if (motion == null) {
      _curve = null;
      return;
    }
    final total = kRevealDuration.inMilliseconds;
    final start = widget.index.clamp(0, _lastStep) * _step;
    _curve = CurvedAnimation(
      parent: motion,
      curve: Interval(
        start / total,
        (start + _each) / total,
        curve: kEnterCurve,
      ),
    );
  }

  @override
  void dispose() {
    _curve?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = _curve;
    if (curve == null) return widget.child;
    return FadeTransition(
      opacity: curve,
      child: AnimatedBuilder(
        animation: curve,
        child: widget.child,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, _travel * (1 - curve.value)),
          child: child,
        ),
      ),
    );
  }
}

/// Wraps each of [children] in a [Reveal]. Gaps do not use up a step.
List<Widget> revealAll(List<Widget> children, {int from = 0}) {
  var index = from;
  return [
    for (final child in children)
      if (child is SizedBox && child.child == null)
        child
      else
        Reveal(key: child.key, index: index++, child: child),
  ];
}
