import 'package:flutter/widgets.dart';

import '../../application/app_controller.dart';

class AppScope extends InheritedNotifier<Listenable> {
  AppScope({super.key, required this.controller, required super.child})
    : super(notifier: _BookListenable(controller));

  final AppController controller;

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.controller;
}

class _BookListenable implements Listenable {
  const _BookListenable(this.controller);

  final AppController controller;

  @override
  void addListener(VoidCallback listener) => controller.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      controller.removeListener(listener);

  @override
  bool operator ==(Object other) =>
      other is _BookListenable && identical(controller, other.controller);

  @override
  int get hashCode => identityHashCode(controller);
}
