import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Tracks the touches without consuming the Android screenshot gesture.
class ScreenshotGestureGuard extends StatefulWidget {
  const ScreenshotGestureGuard({super.key, required this.child});

  final Widget child;

  @override
  State<ScreenshotGestureGuard> createState() => _ScreenshotGestureGuardState();
}

class _ScreenshotGestureGuardState extends State<ScreenshotGestureGuard> {
  final _touches = <int>{};
  bool _blocked = false;

  void _down(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    _touches.add(event.pointer);
    if (_touches.length >= 3) _blocked = true;
  }

  void _release(PointerEvent event) {
    _touches.remove(event.pointer);
    if (_touches.isEmpty) {
      // Keep the guard active until scrollables process the last pointer-up
      // event, so the screenshot gesture cannot start a fling.
      scheduleMicrotask(() {
        if (_touches.isEmpty) _blocked = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => _ScreenshotGestureScope(
    blocked: () => _blocked,
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerUp: _release,
      onPointerCancel: _release,
      child: widget.child,
    ),
  );
}

class _ScreenshotGestureScope extends InheritedWidget {
  const _ScreenshotGestureScope({required this.blocked, required super.child});

  final bool Function() blocked;

  @override
  bool updateShouldNotify(_ScreenshotGestureScope oldWidget) => false;
}

ScrollPhysics screenshotScrollPhysics(
  BuildContext context,
  ScrollPhysics parent,
) {
  final scope = context
      .getInheritedWidgetOfExactType<_ScreenshotGestureScope>();
  if (scope == null) return parent;
  return _ScreenshotScrollPhysics(blocked: scope.blocked, parent: parent);
}

class _ScreenshotScrollPhysics extends ScrollPhysics {
  const _ScreenshotScrollPhysics({required this.blocked, super.parent});

  final bool Function() blocked;

  @override
  _ScreenshotScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _ScreenshotScrollPhysics(blocked: blocked, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) =>
      blocked() ? 0 : super.applyPhysicsToUserOffset(position, offset);

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) => blocked() ? null : super.createBallisticSimulation(position, velocity);
}
