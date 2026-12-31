import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_controller.dart';
import '../../application/app_updates.dart';
import '../../application/auth_service.dart';
import '../../application/device_services.dart';
import '../../application/gold_prices.dart';
import '../../application/provider_directory.dart';
import '../../application/together_repository.dart';
import '../common/app_language.dart';
import '../common/app_services.dart';
import '../common/app_update_state.dart';
import '../common/book_scope.dart';
import '../common/keyboard_motion.dart';
import '../common/screenshot_gesture_guard.dart';
import '../common/start_pages_store.dart';
import '../screens/app_update/update_gate.dart';
import '../screens/sign_in/auth_gate.dart';
import '../shell/shell.dart';
import '../theme.dart';

class FinanceApp extends StatelessWidget {
  const FinanceApp({
    super.key,
    required this.controller,
    this.auth,
    this.services,
    this.bankLogos,
    this.together,
    this.providers,
    this.updates,
    this.goldPrices,
    this.justSignedIn = false,
    this.startPages,
  });

  /// Offers the short setup when the book is still empty.
  final bool justSignedIn;
  final StartPagesStore? startPages;

  /// Sign-in provider. Null (as in tests) skips the sign-in screen.
  final AuthService? auth;

  final AppController controller;
  final DeviceServices? services;
  final BankLogoSource? bankLogos;
  final TogetherRepository? together;

  /// Banks, lenders and platforms people added for everyone.
  final ProviderDirectory? providers;

  /// Today's gold price, for gold held by weight.
  final GoldPrices? goldPrices;

  /// Finds newer versions of the app. Null skips the check.
  final AppUpdates? updates;

  @override
  Widget build(BuildContext context) {
    final book = BookScope(
      controller: controller,
      overrides: [
        deviceServicesProvider.overrideWithValue(services),
        bankLogoSourceProvider.overrideWithValue(bankLogos),
        togetherRepositoryProvider.overrideWithValue(together),
        providerDirectoryProvider.overrideWithValue(providers),
        goldPricesProvider.overrideWithValue(goldPrices),
        appUpdatesProvider.overrideWithValue(updates),
        justSignedInProvider.overrideWithValue(justSignedIn),
        startPagesStoreProvider.overrideWithValue(startPages),
      ],
      child: const _FinanceView(),
    );
    final auth = this.auth;
    return auth == null
        ? book
        : ProviderScope(
            overrides: [authServiceProvider.overrideWithValue(auth)],
            child: book,
          );
  }
}

final _appearanceProvider = Provider.autoDispose(
  (ref) =>
      ref.watch(bookStateProvider.select((book) => book.controller.appearance)),
  dependencies: [bookStateProvider],
);

class _FinanceView extends ConsumerStatefulWidget {
  const _FinanceView();

  @override
  ConsumerState<_FinanceView> createState() => _FinanceViewState();
}

class _FinanceViewState extends ConsumerState<_FinanceView>
    with WidgetsBindingObserver {
  Brightness _brightness(String appearance) => switch (appearance) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => WidgetsBinding.instance.platformDispatcher.platformBrightness,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  /// Design tokens are static, so a scheme change also rebuilds descendants
  /// that don't independently subscribe to the Flutter theme.
  void _applyBrightness(Brightness brightness) {
    final light = brightness == Brightness.light;
    if (light == K.light) return;
    K.light = light;
    void refresh(Element element) {
      element.markNeedsBuild();
      element.visitChildren(refresh);
    }

    (context as Element).visitChildren(refresh);
  }

  @override
  void didChangePlatformBrightness() {
    if (ref.read(_appearanceProvider) == 'system') setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = _brightness(ref.watch(_appearanceProvider));
    _applyBrightness(brightness);
    final auth = ref.watch(authServiceProvider);
    return MaterialApp(
      title: 'Kanakupulla',
      locale: appLocale,
      supportedLocales: appLocales,
      localizationsDelegates: appLocalizations,
      scrollBehavior: const FinanceScrollBehavior(),
      builder: (context, child) =>
          Theme.of(context).platform == TargetPlatform.android
          ? ScreenshotGestureGuard(child: child!)
          : child!,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brightness),
      themeAnimationDuration: Duration.zero,
      home: KeyboardStill(
        child: UpdateGate(
          child: auth == null ? const Shell() : const AuthGate(child: Shell()),
        ),
      ),
    );
  }
}
