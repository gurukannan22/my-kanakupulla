import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'control_animation.dart';

/// Press feedback uses a damped spring and never runs under Reduce Motion.
class GlassPress extends StatefulWidget {
  const GlassPress({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.haptic = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool haptic;

  @override
  State<GlassPress> createState() => _GlassPressState();
}

class _GlassPressState extends State<GlassPress>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  bool _pressed = false;

  void _setPressed(bool value) {
    if ((widget.onTap == null && widget.onLongPress == null) ||
        value == _pressed) {
      return;
    }
    _pressed = value;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scale.value = 1;
      return;
    }
    _scale.animateWith(
      SpringSimulation(
        controlSpring,
        _scale.value,
        value ? .975 : 1,
        _scale.velocity,
        tolerance: controlTolerance,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _scale.value = 1;
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.onTap;
    final longAction = widget.onLongPress;
    if (action == null && longAction == null) return widget.child;
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: Semantics(
        button: true,
        child: FocusableActionDetector(
          actions: action == null
              ? const {}
              : {
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      if (widget.haptic) HapticFeedback.selectionClick();
                      action();
                      return null;
                    },
                  ),
                },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapCancel: () => _setPressed(false),
            onTap: action == null
                ? null
                : () {
                    if (widget.haptic) HapticFeedback.selectionClick();
                    action();
                  },
            onLongPress: longAction == null
                ? null
                : () {
                    _setPressed(false);
                    longAction();
                  },
            child: ScaleTransition(
              scale: _scale,
              filterQuality: null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
