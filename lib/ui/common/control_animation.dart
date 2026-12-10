import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Shared spring for interactive press & slider physics.
const controlSpring = SpringDescription(mass: 1, stiffness: 500, damping: 39);

/// Snappy critically-damped spring for route transitions, tabs, and sheets.
final snappySpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 1800,
);

/// Slightly softer damped spring for meters, cards, and expandable surfaces.
final gentleSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 850,
);

const controlTolerance = Tolerance(distance: .0005, velocity: .008);

const kSnapDuration = Duration(milliseconds: 160);
const kMeterDuration = Duration(milliseconds: 240);
const kRouteDuration = Duration(milliseconds: 220);
const kRouteReverseDuration = Duration(milliseconds: 180);

/// Emphasized decelerate curve for snappy Material 3 transitions.
const Curve kSnapCurve = Cubic(0.18, 0.9, 0.22, 1.0);

/// Physics-backed [Curve] driven by a critically-damped [SpringSimulation].
class SpringCurve extends Curve {
  SpringCurve({
    SpringDescription? spring,
    this.durationSeconds = 0.24,
  }) : _sim = SpringSimulation(
         spring ?? snappySpring,
         0,
         1,
         0,
         tolerance: const Tolerance(distance: .0005, velocity: .01),
       );

  final SpringSimulation _sim;
  final double durationSeconds;

  @override
  double transformInternal(double t) {
    if (t <= 0) return 0;
    if (t >= 1) return 1;
    final end = _sim.x(durationSeconds);
    final raw = _sim.x(t * durationSeconds);
    return end == 0 ? t : (raw / end).clamp(0.0, 1.0);
  }
}

final Curve kSpringCurve = SpringCurve();

const kSheetAnimationStyle = AnimationStyle(
  duration: Duration(milliseconds: 230),
  reverseDuration: Duration(milliseconds: 180),
  curve: kSnapCurve,
  reverseCurve: Curves.easeInCubic,
);

/// Fast horizontal slide + early fade transition respecting Reduce Motion.
class SnappyPageTransitionsBuilder extends PageTransitionsBuilder {
  const SnappyPageTransitionsBuilder();

  static final _fadeTween = Tween<double>(begin: 0, end: 1).chain(
    CurveTween(curve: const Interval(0.0, 0.52, curve: Curves.easeOut)),
  );
  static final _outSlide = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(-0.03, 0),
  ).chain(CurveTween(curve: kSnapCurve));

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final inSlide = Tween<Offset>(
      begin: Offset(rtl ? -0.07 : 0.07, 0),
      end: Offset.zero,
    ).chain(CurveTween(curve: kSpringCurve));
    return SlideTransition(
      position: secondaryAnimation.drive(_outSlide),
      child: SlideTransition(
        position: animation.drive(inSlide),
        child: FadeTransition(
          opacity: animation.drive(_fadeTween),
          child: child,
        ),
      ),
    );
  }
}

/// Custom route with tighter push/pop timing than stock [MaterialPageRoute].
class SnappyPageRoute<T> extends MaterialPageRoute<T> {
  SnappyPageRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
    this.reducedMotion = false,
  });

  final bool reducedMotion;

  @override
  Duration get transitionDuration =>
      reducedMotion ? Duration.zero : kRouteDuration;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : kRouteReverseDuration;
}

/// Drop-in [AnimatedSwitcher] tuned for instant Reduce Motion and fast swaps.
class SnappySwitcher extends StatelessWidget {
  const SnappySwitcher({
    super.key,
    required this.child,
    this.duration = kSnapDuration,
    this.slideOffset,
  });

  final Widget child;
  final Duration duration;
  final Offset? slideOffset;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : duration,
      reverseDuration: reduced ? Duration.zero : const Duration(milliseconds: 120),
      switchInCurve: kSnapCurve,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, animation) {
        if (reduced) return child;
        final faded = FadeTransition(opacity: animation, child: child);
        final offset = slideOffset;
        if (offset == null) return faded;
        return SlideTransition(
          position: animation.drive(
            Tween<Offset>(begin: offset, end: Offset.zero),
          ),
          child: faded,
        );
      },
      child: child,
    );
  }
}

/// Collapsible/expandable container using snappy curves and Reduce Motion.
class SnappySize extends StatelessWidget {
  const SnappySize({
    super.key,
    required this.child,
    this.alignment = Alignment.topCenter,
    this.duration = kSnapDuration,
  });

  final Widget child;
  final AlignmentGeometry alignment;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSize(
      duration: reduced ? Duration.zero : duration,
      curve: kSnapCurve,
      alignment: alignment,
      clipBehavior: Clip.hardEdge,
      child: child,
    );
  }
}
