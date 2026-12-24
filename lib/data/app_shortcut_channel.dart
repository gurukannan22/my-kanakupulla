import 'package:flutter/services.dart';

import '../application/device_services.dart';

const _channel = MethodChannel('kanakupulla/app');

Future<AppShortcut?> takeOpenedShortcut() async {
  try {
    final name = await _channel.invokeMethod<String>('takeShortcut');
    return AppShortcut.values.where((s) => s.name == name).firstOrNull;
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}
