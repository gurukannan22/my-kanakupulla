import 'dart:async';

import 'package:flutter/material.dart';

import '../../../application/auth_service.dart';
import 'sign_in_screen.dart';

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
