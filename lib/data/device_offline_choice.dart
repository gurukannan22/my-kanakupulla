import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../application/offline_choice.dart';

class DeviceOfflineChoice implements OfflineChoice {
  DeviceOfflineChoice._(this._storage, this._chosen);

  static const _key = 'kanakupulla.use_without_account';

  final FlutterSecureStorage _storage;
  bool _chosen;

  /// Reads the saved choice. An unreadable one counts as not chosen, which
  /// only means the sign-in screen is shown.
  static Future<DeviceOfflineChoice> load([
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  ]) async {
    var chosen = false;
    try {
      chosen = await storage.read(key: _key) == 'yes';
    } catch (_) {}
    return DeviceOfflineChoice._(storage, chosen);
  }

  @override
  bool get chosen => _chosen;

  @override
  Future<void> remember() async {
    _chosen = true;
    try {
      await _storage.write(key: _key, value: 'yes');
    } catch (_) {
      // Asked again on the next launch.
    }
  }

  @override
  Future<void> forget() async {
    if (!_chosen) return;
    _chosen = false;
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      // Tried again the next time a signed-in session opens.
    }
  }
}
