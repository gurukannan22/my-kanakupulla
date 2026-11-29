import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../supabase_config.dart';

/// Who is signed in, if anyone. Kept abstract so tests run without Supabase.
abstract interface class AuthService {
  Stream<void> get changes;
  String? get email;
  String? get displayName;
  bool get signedIn;

  /// Returns false when the person closed the Google picker.
  Future<bool> signInWithGoogle();
  Future<void> signOut();
}

class GoogleNotConfigured implements Exception {
  @override
  String toString() =>
      'Google sign-in is not set up yet. Build with '
      '--dart-define=GOOGLE_WEB_CLIENT_ID=<your web client id>.';
}

/// Native Google sign-in on Android/iOS, exchanged for a Supabase session.
class SupabaseAuthService implements AuthService {
  SupabaseAuthService({this.webClientId = googleWebClientId});
  final String webClientId;

  GoTrueClient get _auth => Supabase.instance.client.auth;
  User? get _user => _auth.currentUser;
  static bool _initialized = false;

  Future<void> _ensureGoogleInit() async {
    if (!_initialized && webClientId.isNotEmpty) {
      await GoogleSignIn.instance.initialize(serverClientId: webClientId);
      _initialized = true;
    }
  }

  @override
  Stream<void> get changes => _auth.onAuthStateChange;
  @override
  bool get signedIn => _auth.currentSession != null;
  @override
  String? get email => _user?.email;
  @override
  String? get displayName {
    final meta = _user?.userMetadata;
    return (meta?['full_name'] ?? meta?['name']) as String?;
  }

  @override
  Future<bool> signInWithGoogle() async {
    if (webClientId.isEmpty) throw GoogleNotConfigured();
    final google = GoogleSignIn.instance;
    await _ensureGoogleInit();
    final GoogleSignInAccount account;
    try {
      account = await google.authenticate(scopeHint: const ['email']);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return false;
      rethrow;
    }
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException('Google did not return an ID token.');
    }
    await _auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
    return true;
  }

  @override
  Future<void> signOut() async {
    await _auth.signOut();
    await _ensureGoogleInit();
    if (_initialized) await GoogleSignIn.instance.signOut();
  }
}
