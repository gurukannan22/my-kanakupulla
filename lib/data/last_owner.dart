import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Remembers whose book was open, so it still opens when sign-in cannot start.
class LastOwner {
  const LastOwner([this._storage = const FlutterSecureStorage()]);

  static const _key = 'kanakupulla.last_owner';
  final FlutterSecureStorage _storage;

  Future<({String id, String name})?> read() async {
    try {
      final json = jsonDecode(await _storage.read(key: _key) ?? '');
      return (id: json['id'] as String, name: json['name'] as String);
    } catch (_) {
      return null;
    }
  }

  Future<void> remember(String id, String name) async {
    try {
      await _storage.write(
        key: _key,
        value: jsonEncode({'id': id, 'name': name}),
      );
    } catch (_) {
      // Only matters if sign-in cannot start next time.
    }
  }

  Future<void> forget() async {
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Tried again at the next sign-out.
    }
  }
}
