import 'package:flutter/services.dart';

import '../application/device_services.dart';
import '../domain/money_message.dart';
import '../domain/payment_capture_rules.dart';

const _channel = MethodChannel('kanakupulla/capture');

/// Reads the rows `PendingCaptureStore.kt` kept. Rows from senders that are
/// not allow-listed here are dropped too, so the Dart list stays the rule.
List<CapturedMessage> decodeCapturedMessages(Iterable<Object?> rows) => [
  for (final row in rows)
    if (row is Map) ?_decode(row),
];

CapturedMessage? _decode(Map<Object?, Object?> row) {
  final source = switch (row['source']) {
    'sms' => CaptureSource.sms,
    'notification' => CaptureSource.notification,
    'mail' => CaptureSource.mail,
    _ => null,
  };
  final sender = row['sender'], text = row['text'], millis = row['receivedAt'];
  if (source == null ||
      sender is! String ||
      text is! String ||
      text.trim().isEmpty ||
      millis is! int ||
      millis <= 0 ||
      allowedSender(source, sender) == null) {
    return null;
  }
  final key = row['key'];
  return (
    key: key is String ? key : '',
    source: source,
    sender: sender,
    text: text,
    receivedAt: DateTime.fromMillisecondsSinceEpoch(millis),
    possibleDuplicate: row['possibleDuplicate'] == true,
  );
}

Future<List<CapturedMessage>> drainCapturedMessages() async {
  try {
    final rows = await _channel.invokeListMethod<Object?>('drain');
    return decodeCapturedMessages(rows ?? const []);
  } on MissingPluginException {
    return const [];
  } on PlatformException {
    return const [];
  }
}

Future<String?> takeOpenedCapture() async {
  try {
    return await _channel.invokeMethod<String>('takeOpened');
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<Map<String, String>> takeCaptureChoices() async {
  try {
    return await _channel.invokeMapMethod<String, String>('takeChoices') ??
        const {};
  } on MissingPluginException {
    return const {};
  } on PlatformException {
    return const {};
  }
}

Future<void> setCaptureHints(CaptureHints hints) async {
  try {
    await _channel.invokeMethod<void>('setHints', {
      'payees': [
        for (final h in hints.payees) [h.payee, h.category],
      ],
      'words': [
        for (final e in hints.words.entries) [e.key, e.value],
      ],
      'top': hints.top,
    });
  } on MissingPluginException {
    // Capture needs Android.
  } on PlatformException {
    // The prompt still works without a suggested category.
  }
}

Future<void> setCaptureOverApps(bool enabled) async {
  try {
    await _channel.invokeMethod<void>('setOverApps', enabled);
  } on MissingPluginException {
    // Capture needs Android.
  }
}

Future<bool> openOverlayAccess() => _ask('openOverlayAccess');

Future<bool> sendTestPrompt() => _ask('sendTest');

Future<CaptureAccess> captureAccess() async {
  try {
    final map = await _channel.invokeMapMethod<String, Object?>('status');
    return (
      enabled: map?['enabled'] == true,
      mail: map?['mail'] == true,
      sms: map?['sms'] == true,
      notifications: map?['notifications'] == true,
      prompts: map?['prompts'] == true,
      battery: map?['battery'] == true,
      autostart: switch (map?['autostart']) {
        'on' => AutostartState.on,
        'off' => AutostartState.off,
        'unknown' => AutostartState.unknown,
        _ => AutostartState.none,
      },
      overApps: map?['overApps'] == true,
      overAppsAllowed: map?['overAppsAllowed'] == true,
    );
  } on MissingPluginException {
    return noCaptureAccess;
  } on PlatformException {
    return noCaptureAccess;
  }
}

Future<void> setMailCaptureEnabled(bool enabled) async {
  try {
    await _channel.invokeMethod<void>('setMailEnabled', enabled);
  } on MissingPluginException {
    // Capture needs Android.
  }
}

Future<void> setCaptureEnabled(bool enabled) async {
  try {
    await _channel.invokeMethod<void>('setEnabled', enabled);
  } on MissingPluginException {
    // Capture needs Android.
  }
}

Future<bool> openNotificationAccess() => _ask('openNotificationAccess');

Future<bool> requestCaptureSms() => _ask('requestSms');

Future<bool> requestPromptPermission() => _ask('requestPrompts');

Future<bool> openBatterySettings() => _ask('openBatterySettings');

Future<bool> openAppSettings() => _ask('openAppSettings');

Future<bool> openAutostartSettings() => _ask('openAutostartSettings');

Future<bool> _ask(String method) async {
  try {
    return await _channel.invokeMethod<bool>(method) ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}
