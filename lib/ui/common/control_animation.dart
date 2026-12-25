import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../theme.dart';
import 'dialog_actions.dart';
import 'keyboard_motion.dart';
import 'page_tint.dart';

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

/// Critically damped spring for tab and shell motion: quick, no overshoot.
final shellSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 2600,
);

/// Gentle underdamped spring for sheets and value meters: a hint of settle
/// without a visible bounce.
final settleSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 520,
  ratio: .86,
);

/// Release after a press: a small, quick spring back past rest.
final releaseSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 620,
  ratio: .72,
);

/// Running figures: critically damped, so an amount never passes its target.
final countSpring = SpringDescription.withDampingRatio(mass: 1, stiffness: 420);

const kFastDuration = Duration(milliseconds: 120);
const kSnapDuration = Duration(milliseconds: 160);
const kMeterDuration = Duration(milliseconds: 240);

/// Whole staggered entrance of a page, last item included.
const kRevealDuration = Duration(milliseconds: 360);
const kRouteDuration = Duration(milliseconds: 220);
const kRouteReverseDuration = Duration(milliseconds: 180);

/// [kSnapDuration], or none under Reduce Motion. For the implicit animations
/// of small controls.
Duration snapDurationOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : kSnapDuration;

/// Emphasized decelerate curve for snappy Material 3 transitions.
const Curve kSnapCurve = Cubic(0.18, 0.9, 0.22, 1.0);

/// Strong ease-out for things that enter.
const Curve kEnterCurve = Cubic(0.23, 1, 0.32, 1);

/// Ease-out for things that leave. Reverse animations play a curve from 1 to 0,
/// so it is flipped to move at once and settle at the end.
const Curve kExitCurve = FlippedCurve(kEnterCurve);

/// Physics-backed [Curve] driven by a critically-damped [SpringSimulation].
class SpringCurve extends Curve {
  SpringCurve({SpringDescription? spring, this.durationSeconds = 0.24})
    : _sim = SpringSimulation(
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

/// Sheets rise on a lightly damped spring and leave on a quick ease-out.
final Curve kSheetCurve = SpringCurve(
  spring: settleSpring,
  durationSeconds: .34,
);

final kSheetAnimationStyle = AnimationStyle(
  duration: const Duration(milliseconds: 300),
  reverseDuration: const Duration(milliseconds: 170),
  curve: kSheetCurve,
  // Runs backwards, so the flipped curve starts moving at once.
  reverseCurve: kExitCurve,
);

/// The sheet style to pass to `showModalBottomSheet`, honouring Reduce Motion.
AnimationStyle sheetStyleOf(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : kSheetAnimationStyle;

/// Animates a number toward [value] with a real spring simulation. A new
/// target mid-flight keeps the current velocity, so meters never jump.
class SpringValue extends StatefulWidget {
  const SpringValue({
    super.key,
    required this.value,
    required this.builder,
    this.from = 0,
    this.spring,
    this.child,
  });

  final double value;

  /// Starting value on first build; meters grow from empty.
  final double from;

  /// Defaults to [gentleSpring].
  final SpringDescription? spring;
  final ValueWidgetBuilder<double> builder;
  final Widget? child;

  @override
  State<SpringValue> createState() => _SpringValueState();
}

class _SpringValueState extends State<SpringValue>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: widget.from,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _run();
    }
  }

  @override
  void didUpdateWidget(SpringValue old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _run();
  }

  void _run() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = widget.value;
      return;
    }
    _c.animateWith(
      SpringSimulation(
        widget.spring ?? gentleSpring,
        _c.value,
        widget.value,
        _c.velocity,
        tolerance: controlTolerance,
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) => widget.builder(context, _c.value, child),
  );
}

/// Fast horizontal slide + early fade transition respecting Reduce Motion.
class SnappyPageTransitionsBuilder extends PageTransitionsBuilder {
  const SnappyPageTransitionsBuilder();

  static final _fadeTween = Tween<double>(
    begin: 0,
    end: 1,
  ).chain(CurveTween(curve: const Interval(0.0, 0.52, curve: Curves.easeOut)));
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
/// Every push in the app goes through this route so timing stays uniform.
class SnappyPageRoute<T> extends MaterialPageRoute<T> {
  SnappyPageRoute({
    required super.builder,
    super.settings,
    super.fullscreenDialog,
    this.reducedMotion,
    this.tint,
  });

  /// The opener's colour, kept unless the page is a [TintedPage].
  final Color? tint;

  @override
  Widget buildContent(BuildContext context) {
    final page = super.buildContent(context);
    final color = page is TintedPage
        ? (page as TintedPage).pageTint(context)
        : tint;
    return KeyboardStill(
      child: color == null ? page : PageTint.scope(color: color, child: page),
    );
  }

  /// Forces Reduce Motion; when null the navigator's setting is used.
  final bool? reducedMotion;

  bool get _reduced {
    if (reducedMotion case final value?) return value;
    final context = navigator?.context;
    return context != null &&
        (MediaQuery.maybeDisableAnimationsOf(context) ?? false);
  }

  @override
  Duration get transitionDuration => _reduced ? Duration.zero : kRouteDuration;

  @override
  Duration get reverseTransitionDuration =>
      _reduced ? Duration.zero : kRouteReverseDuration;
}

/// Drop-in [AnimatedSwitcher] tuned for instant Reduce Motion and fast swaps.
class SnappySwitcher extends StatelessWidget {
  const SnappySwitcher({
    super.key,
    required this.child,
    this.duration = kSnapDuration,
    this.slideOffset,
    this.alignment = Alignment.center,
  });

  final Widget child;
  final Duration duration;
  final Offset? slideOffset;

  /// Where the old and the new child meet when their sizes differ.
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      duration: reduced ? Duration.zero : duration,
      reverseDuration: reduced ? Duration.zero : kFastDuration,
      switchInCurve: kSpringCurve,
      switchOutCurve: kExitCurve,
      layoutBuilder: (current, previous) =>
          Stack(alignment: alignment, children: [...previous, ?current]),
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

/// Opens a dialog that grows a little from the centre as it fades in.
/// Takes the place of `showDialog` everywhere in the app.
Future<T?> showSnappyDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  return navigator.push<T>(
    _SnappyDialogRoute<T>(
      context: context,
      builder: (context) => _DialogStyle(child: Builder(builder: builder)),
      barrierDismissible: barrierDismissible,
      barrierColor: DialogTheme.of(context).barrierColor ?? Colors.black54,
      themes: InheritedTheme.capture(from: context, to: navigator.context),
      reduced: MediaQuery.disableAnimationsOf(context),
    ),
  );
}

/// Gives every dialog one width, and its quiet button a soft fill beside the
/// main one.
class _DialogStyle extends StatelessWidget {
  const _DialogStyle({required this.child});
  final Widget child;

  /// The side padding [AlertDialog] gives its title and text, which it narrows
  /// from 24 to 8 as text grows, so that the buttons keep the same edges.
  static double _side(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return 24 - 16 * (scale.clamp(1, 2) - 1);
  }

  @override
  Widget build(BuildContext context) => DialogTheme(
    data: DialogTheme.of(context).copyWith(
      constraints: const BoxConstraints.tightFor(width: kDialogWidth),
      actionsPadding: EdgeInsets.fromLTRB(
        _side(context),
        0,
        _side(context),
        24,
      ),
    ),
    child: TextButtonTheme(
      data: TextButtonThemeData(
        style: TextButton.styleFrom(
          backgroundColor: K.soft,
          foregroundColor: K.text,
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: K.s5),
        ).merge(TextButtonTheme.of(context).style),
      ),
      child: child,
    ),
  );
}

class _SnappyDialogRoute<T> extends DialogRoute<T> {
  _SnappyDialogRoute({
    required super.context,
    required super.builder,
    super.barrierDismissible,
    super.barrierColor,
    super.themes,
    required this.reduced,
  });
  final bool reduced;

  static final _scale = Tween<double>(begin: .94, end: 1);

  @override
  Duration get transitionDuration => reduced ? kFastDuration : kRouteDuration;

  @override
  Duration get reverseTransitionDuration => kFastDuration;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final fade = FadeTransition(
      opacity: animation.drive(
        CurveTween(curve: const Interval(0, .6, curve: Curves.easeOut)),
      ),
      child: child,
    );
    if (reduced) return fade;
    return ScaleTransition(
      scale: animation.drive(_scale.chain(CurveTween(curve: kSpringCurve))),
      child: fade,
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
      curve: kSpringCurve,
      alignment: alignment,
      clipBehavior: Clip.hardEdge,
      child: child,
    );
  }
}
