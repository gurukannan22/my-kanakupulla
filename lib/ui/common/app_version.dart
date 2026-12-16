import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

const kAppVersion = String.fromEnvironment(
  'APP_VERSION',
  defaultValue: '1.0.0',
);

class AppVersionLabel extends StatefulWidget {
  const AppVersionLabel({super.key});

  @override
  State<AppVersionLabel> createState() => _AppVersionLabelState();
}

class _AppVersionLabelState extends State<AppVersionLabel> {
  static const _channel = MethodChannel('kanakupulla/app');
  static String? _resolved;
  static Future<String?>? _pending;

  String _version = _resolved ?? kAppVersion;

  @override
  void initState() {
    super.initState();
    if (_resolved == null) {
      _load();
    }
  }

  Future<void> _load() async {
    _pending ??= () async {
      try {
        final raw = await _channel.invokeMethod<String>('version');
        final trimmed = raw?.trim();
        if (trimmed != null && trimmed.isNotEmpty) {
          _resolved = trimmed;
          return trimmed;
        }
      } catch (_) {}
      return null;
    }();
    final loaded = await _pending;
    if (loaded != null && mounted && _version != loaded) {
      setState(() => _version = loaded);
    }
  }

  @override
  Widget build(BuildContext context) => Text(
    'Version $_version',
    style: K.small.copyWith(color: K.faint),
    textAlign: TextAlign.center,
  );
}
