import 'package:flutter/material.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/app_services.dart';
import 'sign_in_screen.dart';

/// Shows [child] once signed in, otherwise the sign-in screen.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authServiceProvider);
    ref.watch(authChangesProvider);
    return auth == null || auth.signedIn ? child : SignInScreen(auth: auth);
  }
}
