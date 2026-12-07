import 'package:flutter/material.dart';

import '../../application/app_controller.dart';
import '../../application/auth_service.dart';
import '../../application/device_services.dart';
import '../../application/together_repository.dart';
import '../common/app_scope.dart';
import '../common/auth_scope.dart';
import '../common/device_scope.dart';
import '../common/screenshot_gesture_guard.dart';
import '../common/together_scope.dart';
import '../screens/sign_in/auth_gate.dart';
import '../shell/shell.dart';
import '../theme.dart';

class FinanceApp extends StatefulWidget {
  const FinanceApp({
    super.key,
    required this.controller,
    this.auth,
    this.services,
    this.bankLogos,
    this.together,
  });

  /// Sign-in provider. Null (as in tests) skips the sign-in screen.
  final AuthService? auth;

  final AppController controller;
  final DeviceServices? services;
  final BankLogoSource? bankLogos;
  final TogetherRepository? together;

  @override
  State<FinanceApp> createState() => _FinanceAppState();
}

class _FinanceAppState extends State<FinanceApp> with WidgetsBindingObserver {
  AppController get _controller => widget.controller;

  Brightness get _brightness => switch (_controller.appearance) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => WidgetsBinding.instance.platformDispatcher.platformBrightness,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_syncBrightness);
    K.light = _brightness == Brightness.light;
  }

  /// Design tokens are read statically, so a scheme change rebuilds every
  /// element in place (keeping state) once the tokens have switched.
  void _syncBrightness() {
    final light = _brightness == Brightness.light;
    if (light == K.light || !mounted) return;
    K.light = light;
    setState(() {});
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  @override
  void didChangePlatformBrightness() => _syncBrightness();

  @override
  void didUpdateWidget(covariant FinanceApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      oldWidget.controller.removeListener(_syncBrightness);
      _controller.addListener(_syncBrightness);
      _syncBrightness();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_syncBrightness);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope(
      controller: _controller,
      child: MaterialApp(
        title: 'Kanakupulla',
        scrollBehavior: const FinanceScrollBehavior(),
        builder: (context, child) =>
            Theme.of(context).platform == TargetPlatform.android
            ? ScreenshotGestureGuard(child: child!)
            : child!,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(K.light ? Brightness.light : Brightness.dark),
        themeAnimationDuration: Duration.zero,
        home: widget.auth == null
            ? const Shell()
            : AuthGate(auth: widget.auth!, child: const Shell()),
      ),
    );
    final auth = widget.auth;
    final together = widget.together;
    final child = auth == null ? app : AuthScope(auth: auth, child: app);
    return DeviceScope(
      services: widget.services,
      bankLogos: widget.bankLogos,
      child: together == null
          ? child
          : TogetherScope(repository: together, child: child),
    );
  }
}
