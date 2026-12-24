import '../domain/app_update.dart';

/// Finds newer releases of the app and opens their download page.
abstract interface class AppUpdates {
  /// The version number of the installed build.
  Future<int> installedCode();

  /// The newest release, or null when none is published. Throws when it cannot
  /// be read, for example with no internet.
  Future<AppRelease?> latest();

  /// Whether the owner was already asked about the release [code].
  Future<bool> asked(int code);
  Future<void> rememberAsked(int code);

  /// Opens [url] in the browser. Returns whether it opened.
  Future<bool> open(Uri url);
}
