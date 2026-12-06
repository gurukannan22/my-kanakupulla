import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../application/auth_service.dart';
import '../../common/liquid_backdrop.dart';
import '../../common/notice.dart';
import '../../common/page_heading.dart';
import '../../theme.dart';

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
              title: 'Sign in to Kanakupulla',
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
          ],
        ),
      ),
    ),
  );
}
