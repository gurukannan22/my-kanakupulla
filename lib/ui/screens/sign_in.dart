import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../auth/auth_service.dart';
import '../theme.dart';
import '../widgets.dart';

/// Shows [child] once signed in (or once the person chose to stay offline),
/// otherwise the sign-in screen.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.auth, required this.child});
  final AuthService auth;
  final Widget child;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<void> _sub;
  bool _offline = false;

  @override
  void initState() {
    super.initState();
    _sub = widget.auth.changes.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.auth.signedIn || _offline
      ? widget.child
      : SignInScreen(
          auth: widget.auth,
          onSkip: () => setState(() => _offline = true),
        );
}

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.auth, required this.onSkip});
  final AuthService auth;
  final VoidCallback onSkip;
  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.signInWithGoogle();
    } catch (e) {
      _error = e is GoogleNotConfigured
          ? e.toString()
          : 'Could not sign in with Google. Please try again.';
      if (kDebugMode) debugPrint('Google sign-in failed (${e.runtimeType}).');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => LiquidBackdrop(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Image.asset(
              'assets/brand/logo.png',
              width: 72,
              height: 72,
              semanticLabel: 'Kanakupulla',
            ),
          ),
          const SizedBox(height: 40),
          const PageHeading(
            eyebrow: 'Welcome',
            title: 'Your money, your space.',
            subtitle: 'Sign in to open your private book on this device.',
          ),
          const SizedBox(height: 32),
          FilledButton.icon(
            onPressed: _busy ? null : _google,
            icon: _busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.login_rounded),
            label: const Text('Continue with Google'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 14),
            Notice(_error!, tone: K.noticeWarn),
          ],
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy ? null : widget.onSkip,
            child: const Text('Continue without an account'),
          ),
          Text(
            'Without an account, records stay on this device only.',
            style: K.small,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
    ),
  );
}

/// Makes the [AuthService] reachable from any screen (e.g. Settings).
class AuthScope extends InheritedWidget {
  const AuthScope({super.key, required this.auth, required super.child});
  final AuthService auth;

  static AuthService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuthScope>()?.auth;

  @override
  bool updateShouldNotify(AuthScope old) => old.auth != auth;
}

/// Settings group: who is signed in, with sign in / sign out.
class AccountGroup extends StatelessWidget {
  const AccountGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.maybeOf(context);
    if (auth == null) return const SizedBox.shrink();
    return StreamBuilder<void>(
      stream: auth.changes,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: MenuGroup(
          title: 'Account',
          children: auth.signedIn
              ? [
                  MenuRow(
                    icon: Icons.account_circle_outlined,
                    title: auth.displayName ?? 'Signed in',
                    subtitle: auth.email ?? 'Google account',
                  ),
                  MenuRow(
                    icon: Icons.logout_rounded,
                    tone: K.peach,
                    title: 'Sign out',
                    subtitle: 'You can sign back in any time',
                    onTap: () async {
                      final nav = Navigator.of(context);
                      await auth.signOut();
                      if (nav.mounted) nav.popUntil((r) => r.isFirst);
                    },
                  ),
                ]
              : [
                  MenuRow(
                    icon: Icons.login_rounded,
                    title: 'Sign in with Google',
                    subtitle: 'Not signed in · Records stay on this device',
                    onTap: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        await auth.signInWithGoogle();
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              e is GoogleNotConfigured
                                  ? e.toString()
                                  : 'Could not sign in with Google.',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ],
        ),
      ),
    );
  }
}
