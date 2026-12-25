import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../common/control_animation.dart';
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

class _SignInScreenState extends State<SignInScreen>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: kRevealDuration + kMeterDuration,
  );
  late final _fan = _entrance.drive(
    CurveTween(curve: const Interval(0, .6, curve: Curves.easeOutCubic)),
  );
  late final _words = _entrance.drive(
    CurveTween(curve: const Interval(.6, 1, curve: Curves.easeOut)),
  );
  bool _played = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _played = true;
      _entrance.value = 1;
    } else if (!_played) {
      _played = true;
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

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
                        reverse: _error != null,
                        child: Column(
                          children: [
                            AnimatedBuilder(
                              animation: _fan,
                              builder: (_, _) => _CardFan(progress: _fan.value),
                            ),
                            const SizedBox(height: K.s5 * 2),
                            FadeTransition(
                              opacity: _words,
                              child: Column(
                                children: [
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
                            if (_error != null) ...[
                              const SizedBox(height: K.s3),
                              Semantics(
                                liveRegion: true,
                                child: Notice(_error!, tone: K.noticeWarn),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: K.s3),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      backgroundColor: Colors.white,
                      disabledBackgroundColor: Colors.white,
                      foregroundColor: const Color(0xff1f1f1f),
                      disabledForegroundColor: const Color(0xff1f1f1f),
                      side: const BorderSide(color: Color(0xff747775)),
                    ),
                    onPressed: _busy ? null : _google,
                    icon: SizedBox.square(
                      dimension: 18,
                      child: _busy
                          ? const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xff1f1f1f),
                            )
                          : ScaleTransition(
                              scale: _words.drive(Tween(begin: .9, end: 1.0)),
                              child: SvgPicture.asset(
                                'assets/brand/google_g.svg',
                                excludeFromSemantics: true,
                              ),
                            ),
                    ),
                    label: Stack(
                      alignment: Alignment.center,
                      children: [
                        Opacity(
                          opacity: _busy ? 0 : 1,
                          child: const Text(
                            'Continue with Google',
                            textAlign: TextAlign.center,
                          ),
                        ),
                        if (_busy)
                          const Text(
                            'Signing in…',
                            textAlign: TextAlign.center,
                          ),
                      ],
                    ),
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
  const _CardFan({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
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
                left: lerpDouble(78, 8 + i * 70, progress)!,
                top: lerpDouble(8, i == 1 ? 6 : 10, progress)!,
                child: Transform.rotate(
                  angle: turn * progress,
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
    ),
  );
}
