/// Remembers that the owner chose to use the app without an account, so the
/// sign-in screen is not shown again on every launch.
///
/// Signing in forgets the choice. A later sign-out or an ended session then
/// returns to the sign-in screen instead of the separate offline book.
abstract interface class OfflineChoice {
  bool get chosen;
  Future<void> remember();
  Future<void> forget();
}
