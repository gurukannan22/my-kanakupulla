import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common/header_block.dart';
import '../../common/page_tint.dart';
import '../../../application/auth_service.dart';
import '../../common/notice.dart';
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
  Widget build(BuildContext context) => PageTint.scope(
    color: PageTint.slate,
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: PageTint.slate,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(K.s5, K.s5, K.s5, K.s4),
            child: OnHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            const _CardFan(),
                            const SizedBox(height: 40),
                            Text('Welcome', style: K.headerNote),
                            const SizedBox(height: K.s2),
                            Semantics(
                              header: true,
                              child: Text(
                                'Sign in to Kanakupulla',
                                textAlign: TextAlign.center,
                                style: K.h1.copyWith(color: K.onTint),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Notice(_error!, tone: K.noticeWarn),
                    ),
                    const SizedBox(height: K.s3),
                  ],
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.onTint,
                      foregroundColor: PageTint.slate,
                    ),
                    onPressed: _busy ? null : _google,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: K.onTint,
                            ),
                          )
                        : const Icon(Icons.login_rounded),
                    label: const Text('Continue with Google'),
                  ),
                  const SizedBox(height: K.s2),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.onTintFill,
                      foregroundColor: K.onTint,
                    ),
                    onPressed: _busy ? null : widget.onSkip,
                    child: const Text('Continue without an account'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Three account cards, each in its own colour, as the app shows them.
class _CardFan extends StatelessWidget {
  const _CardFan();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      width: 250,
      height: 150,
      child: Stack(
        children: [
          for (final (i, (color, icon, turn)) in const [
            (Color(0xffa03c12), Icons.credit_card_rounded, -.14),
            (Color(0xff0b4da2), Icons.account_balance_rounded, 0.0),
            (Color(0xff216b49), Icons.trending_up_rounded, .14),
          ].indexed)
            Positioned(
              left: 8 + i * 70,
              top: i == 1 ? 6 : 10,
              child: Transform.rotate(
                angle: turn,
                child: Container(
                  width: 94,
                  height: 130,
                  alignment: const Alignment(0, -.55),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(K.rMd),
                    border: Border.all(
                      color: PageTint.slate,
                      width: 3,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    ),
                  ),
                  child: Icon(icon, color: K.onTint, size: 34),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
