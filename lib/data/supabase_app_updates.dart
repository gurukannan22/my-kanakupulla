import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_updates.dart';
import '../domain/app_update.dart';

/// Reads the single `app_release` row, which needs no sign-in.
class SupabaseAppUpdates implements AppUpdates {
  const SupabaseAppUpdates(
    this._client, [
    this._storage = const FlutterSecureStorage(),
  ]);

  final SupabaseClient _client;
  final FlutterSecureStorage _storage;

  static const _channel = MethodChannel('kanakupulla/app');
  static const _askedKey = 'kanakupulla.update_asked';

  @override
  Future<int> installedCode() async =>
      await _channel.invokeMethod<int>('versionCode') ?? 0;

  @override
  Future<AppRelease?> latest() async {
    final row = await _client
        .from('app_release')
        .select(
          'latest_code, latest_name, oldest_allowed_code, notes, download_url',
        )
        .maybeSingle()
        .timeout(const Duration(seconds: 10));
    return row == null ? null : releaseFromRow(row);
  }

  @override
  Future<bool> asked(int code) async {
    try {
      return await _storage.read(key: _askedKey) == '$code';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> rememberAsked(int code) async {
    try {
      await _storage.write(key: _askedKey, value: '$code');
    } catch (_) {
      // Asked again on the next launch.
    }
  }

  @override
  Future<bool> open(Uri url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', '$url') ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Null when the row is not one this app can act on.
AppRelease? releaseFromRow(Map<String, dynamic> row) {
  final code = row['latest_code'], name = row['latest_name'];
  final oldest = row['oldest_allowed_code'];
  final url = Uri.tryParse(row['download_url'] as String? ?? '');
  if (code is! int ||
      name is! String ||
      url == null ||
      !url.isScheme('https') ||
      url.host.isEmpty) {
    return null;
  }
  return AppRelease(
    code: code,
    name: name,
    oldestAllowedCode: oldest is int ? oldest : 1,
    notes: (row['notes'] as String? ?? '').trim(),
    url: url,
  );
}
