import 'dart:convert';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/auth_service.dart';
import 'supabase_config.dart';

/// Native Google sign-in on Android/iOS, exchanged for a Supabase session.
class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._auth, {this.webClientId = googleWebClientId});
  final String webClientId;

  final GoTrueClient _auth;
  String? get userId => _user?.id;
  User? get _user => _auth.currentUser;

  /// True from signing up until this person signs in again.
  bool get newSignUp => isFirstSignIn(_user);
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
    try {
      // Removes this phone's session first, so it also works offline.
      await _auth.signOut();
    } finally {
      await _ensureGoogleInit();
      if (_initialized) await GoogleSignIn.instance.signOut();
    }
  }

  @override
  Future<void> signOutOthers() => _auth.signOut(scope: SignOutScope.others);
}

/// Whether the latest sign-in is the one that created the account. Both times
/// come from the server, so the phone's clock does not matter.
bool isFirstSignIn(User? user) {
  final created = DateTime.tryParse(user?.createdAt ?? '');
  final latest = DateTime.tryParse(user?.lastSignInAt ?? '');
  return created != null &&
      latest != null &&
      latest.difference(created).abs() < const Duration(minutes: 10);
}

/// The ID of one sign-in, read from its own access token. It names the device
/// in the signed-in list and is never used to allow anything.
String? sessionIdIn(Session? session) =>
    switch (_sessionClaims(session)?['session_id']) {
      final String id => id,
      _ => null,
    };

/// Authentication timestamps belong to the session and survive token refresh.
DateTime? sessionStartIn(Session? session) {
  final methods = _sessionClaims(session)?['amr'];
  if (methods is! List) return null;
  int? first;
  for (final method in methods) {
    final seconds = method is Map ? method['timestamp'] : null;
    if (seconds is int &&
        seconds > 0 &&
        seconds <= 8640000000000 &&
        (first == null || seconds < first)) {
      first = seconds;
    }
  }
  return first == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(first * 1000, isUtc: true);
}

Map<String, dynamic>? _sessionClaims(Session? session) {
  try {
    final part = session!.accessToken.split('.')[1];
    final claims = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(part))),
    );
    return claims as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
}
