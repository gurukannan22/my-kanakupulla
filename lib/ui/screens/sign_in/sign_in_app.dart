import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_updates.dart';
import '../../../application/auth_service.dart';
import '../../common/app_language.dart';
import '../../common/app_update_state.dart';
import '../../common/empty_state.dart';
import '../../theme.dart';
import '../app_update/update_gate.dart';
import 'sign_in_screen.dart';

/// The app before anyone is signed in. No book is open behind it.
class SignInApp extends StatelessWidget {
  const SignInApp({
    super.key,
    required this.auth,
    this.updates,
    this.recordsHere,
    this.signedOutElsewhere = false,
  });
  final AuthService auth;

  /// Finds newer versions of the app. Null skips the check.
  final AppUpdates? updates;

  /// Whether this phone holds records from before signing in was required.
  final Future<bool>? recordsHere;

  /// Whether the main phone signed this one out.
  final bool signedOutElsewhere;

  @override
  Widget build(BuildContext context) => ProviderScope(
    overrides: [appUpdatesProvider.overrideWithValue(updates)],
    child: _Frame(
      child: UpdateGate(
        child: FutureBuilder(
          future: recordsHere,
          builder: (context, found) => SignInScreen(
            auth: auth,
            recordsHere: found.data ?? false,
            signedOutElsewhere: signedOutElsewhere,
          ),
        ),
      ),
    ),
  );
}

/// Shown when sign-in could not start and no earlier book is known.
class StartProblem extends StatefulWidget {
  const StartProblem({super.key, required this.retry});
  final Future<Widget> Function() retry;

  @override
  State<StartProblem> createState() => _StartProblemState();
}

class _StartProblemState extends State<StartProblem> {
  Widget? _app;
  bool _busy = false;

  Future<void> _retry() async {
    setState(() => _busy = true);
    final app = await widget.retry();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (app is! StartProblem) _app = app;
    });
  }

  @override
  Widget build(BuildContext context) =>
      _app ??
      _Frame(
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'Couldn\'t start sign-in',
                  message: 'Check your internet connection. Records on this phone are not affected.',
                  actionLabel: _busy ? 'Trying…' : 'Try again',
                  onAction: _busy ? () {} : _retry,
                ),
              ),
            ),
          ),
        ),
      );
}

class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final brightness = MediaQuery.platformBrightnessOf(context);
    K.light = brightness == Brightness.light;
    return MaterialApp(
      title: 'Kanakupulla',
      locale: appLocale,
      supportedLocales: appLocales,
      localizationsDelegates: appLocalizations,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness),
      home: child,
    );
  }
}
