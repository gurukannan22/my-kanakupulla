import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/app_services.dart';
import 'sign_in_screen.dart';

/// Shows [child] once signed in (or once the person chose to stay offline),
/// otherwise the sign-in screen.
class AuthGate extends ConsumerStatefulWidget {
  const AuthGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends ConsumerState<AuthGate> {
  late bool _offline = ref.read(offlineChoiceProvider)?.chosen ?? false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authServiceProvider);
    ref.watch(authChangesProvider);
    return auth == null || auth.signedIn || _offline
        ? widget.child
        : SignInScreen(
            auth: auth,
            onSkip: () {
              unawaited(ref.read(offlineChoiceProvider)?.remember());
              setState(() => _offline = true);
            },
          );
  }
}
