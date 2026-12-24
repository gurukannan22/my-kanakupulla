import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import 'control_animation.dart';

/// How far a control sinks when pressed. The travel is about the same number
/// of pixels for a chip and for a full-width card, so both feel alike.
double pressDepthFor(Size? size) {
  final width = size?.width ?? 0;
  return width <= 0 ? .97 : (1 - 7 / width).clamp(.93, .982);
}

/// Scales [child] down on a spring while [pressed]. Keeps its velocity when
/// the finger lifts early, and stays still under Reduce Motion.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.pressed,
    required this.child,
    this.depth,
  });
  final bool pressed;
  final Widget child;

  /// Scale while pressed; worked out from the width when null.
  final double? depth;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);

  /// Measured on touch, because a size cannot be read during a build.
  Size? _size;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _scale.value = 1;
  }

  @override
  void didUpdateWidget(PressScale old) {
    super.didUpdateWidget(old);
    if (old.pressed == widget.pressed) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scale.value = 1;
      return;
    }
    _scale.animateWith(
      SpringSimulation(
        widget.pressed ? gentleSpring : releaseSpring,
        _scale.value,
        widget.pressed ? widget.depth ?? pressDepthFor(_size) : 1,
        _scale.velocity,
        tolerance: controlTolerance,
      ),
    );
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: widget.depth == null ? (_) => _size = context.size : null,
    child: ScaleTransition(scale: _scale, child: widget.child),
  );
}

/// Button labels sink with the press. Set once in the theme for every button.
Widget pressLabelBuilder(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => PressScale(
  pressed: states.contains(WidgetState.pressed),
  depth: .94,
  child: child ?? const SizedBox.shrink(),
);

/// Icon buttons are small, so the glyph moves a little further.
Widget pressIconBuilder(
  BuildContext context,
  Set<WidgetState> states,
  Widget? child,
) => PressScale(
  pressed: states.contains(WidgetState.pressed),
  depth: .84,
  child: child ?? const SizedBox.shrink(),
);

/// [InkWell] that also sinks under the finger. Use it for rows, tiles and
/// chips; cards use `KCard.onTap`.
class PressInk extends StatefulWidget {
  const PressInk({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.onFocusChange,
    this.borderRadius,
    this.customBorder,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<bool>? onFocusChange;
  final BorderRadius? borderRadius;
  final ShapeBorder? customBorder;

  @override
  State<PressInk> createState() => _PressInkState();
}

class _PressInkState extends State<PressInk> {
  bool _pressed = false;

  void _press(bool value) {
    if (mounted && value != _pressed) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) => PressScale(
    pressed: _pressed,
    child: InkWell(
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      onFocusChange: widget.onFocusChange,
      onHighlightChanged: _press,
      borderRadius: widget.borderRadius,
      customBorder: widget.customBorder,
      child: widget.child,
    ),
  );
}
