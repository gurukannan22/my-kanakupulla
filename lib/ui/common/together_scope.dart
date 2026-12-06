import 'package:flutter/widgets.dart';

import '../../application/together_repository.dart';

class TogetherScope extends InheritedWidget {
  const TogetherScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final TogetherRepository repository;

  static TogetherRepository? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TogetherScope>()?.repository;

  @override
  bool updateShouldNotify(TogetherScope oldWidget) =>
      oldWidget.repository != repository;
}
