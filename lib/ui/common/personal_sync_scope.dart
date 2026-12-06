import 'package:flutter/widgets.dart';

import '../../application/personal_sync_policy.dart';

class SyncScope extends InheritedWidget {
  const SyncScope({super.key, required this.service, required super.child});

  final PersonalSyncControl service;

  static PersonalSyncControl? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SyncScope>()?.service;

  @override
  bool updateShouldNotify(SyncScope oldWidget) => oldWidget.service != service;
}
