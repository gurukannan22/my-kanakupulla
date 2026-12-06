import 'package:flutter/widgets.dart';

import '../../application/device_services.dart';

class DeviceScope extends InheritedWidget {
  const DeviceScope({
    super.key,
    this.services,
    this.bankLogos,
    required super.child,
  });

  final DeviceServices? services;
  final BankLogoSource? bankLogos;

  static DeviceScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DeviceScope>();

  @override
  bool updateShouldNotify(DeviceScope oldWidget) =>
      oldWidget.services != services || oldWidget.bankLogos != bankLogos;
}
