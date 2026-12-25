import 'package:flutter/widgets.dart';

/// Tells the coordinator when the book is unlocked and the first Android
/// launch checks have started.
class LaunchAccess extends InheritedWidget {
  const LaunchAccess({
    super.key,
    required this.unlocked,
    required this.firstChecks,
    required super.child,
  });

  final bool unlocked;
  final Future<void>? firstChecks;

  static LaunchAccess? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LaunchAccess>();

  @override
  bool updateShouldNotify(LaunchAccess oldWidget) =>
      unlocked != oldWidget.unlocked || firstChecks != oldWidget.firstChecks;
}
