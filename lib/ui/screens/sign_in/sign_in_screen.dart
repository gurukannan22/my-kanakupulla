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
  const SignInScreen({
    super.key,
    required this.auth,
    this.recordsHere = false,
    this.signedOutElsewhere = false,
  });
  final AuthService auth;

  /// This phone holds records from before signing in was required.
  final bool recordsHere;

  /// The main phone signed this one out.
  final bool signedOutElsewhere;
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
          : 'Could not sign in. Check your internet connection and try again.';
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
                            const SizedBox(height: K.s3),
                            Text(
                              widget.signedOutElsewhere
                                  ? 'You were signed out from your main phone. Sign in again to use your records here.'
                                  : widget.recordsHere
                                  ? 'The records on this phone are safe. After you sign in, you can add them to your account.'
                                  : 'Your records are saved to your account, so they are there on any phone.',
                              textAlign: TextAlign.center,
                              style: K.headerNote,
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
                      disabledBackgroundColor: K.onTintMuted,
                      disabledForegroundColor: PageTint.slate,
                    ),
                    onPressed: _busy ? null : _google,
                    icon: _busy
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: PageTint.slate,
                            ),
                          )
                        : const Icon(Icons.login_rounded),
                    label: Text(_busy ? 'Signing in…' : 'Continue with Google'),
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
