/// The release workflow numbers its builds from here (`.github/workflows/
/// release.yml`). A build made on a computer has a lower number, and a release
/// would install beside it instead of updating it, so it is never asked to.
const firstReleaseCode = 100;

enum UpdateNeed { none, available, required }

/// The newest release and the oldest version that may still be used.
class AppRelease {
  const AppRelease({
    required this.code,
    required this.name,
    required this.oldestAllowedCode,
    required this.url,
    this.notes = '',
  });

  final int code, oldestAllowedCode;
  final String name, notes;

  /// The page with the download.
  final Uri url;

  UpdateNeed needFor(int installedCode) {
    if (installedCode < firstReleaseCode || installedCode >= code) {
      return UpdateNeed.none;
    }
    return installedCode < oldestAllowedCode
        ? UpdateNeed.required
        : UpdateNeed.available;
  }
}
