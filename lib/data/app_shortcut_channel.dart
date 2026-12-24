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

/// The statement another app shared, once.
Future<SharedFile?> takeSharedFile() async {
  try {
    final file = await _channel.invokeMapMethod<String, Object?>(
      'takeSharedStatement',
    );
    return switch (file) {
      {'name': final String name, 'bytes': final Uint8List bytes} => (
        name: name,
        bytes: bytes,
      ),
      _ => null,
    };
  } on MissingPluginException {
    return null;
  } on PlatformException {
    throw const ImportUnavailable();
  }
}
