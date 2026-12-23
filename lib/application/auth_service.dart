/// Who is signed in, if anyone. Kept abstract so tests run without Supabase.
abstract interface class AuthService {
  Stream<void> get changes;
  String? get email;
  String? get displayName;
  bool get signedIn;

  /// Returns false when the person closed the Google picker.
  Future<bool> signInWithGoogle();
  Future<void> signOut();

  /// Ends every other sign-in to this account.
  Future<void> signOutOthers();
}

class GoogleNotConfigured implements Exception {
  @override
  String toString() =>
      'Google sign-in is not set up yet. Build with '
      '--dart-define=GOOGLE_WEB_CLIENT_ID=<your web client id>.';
}
