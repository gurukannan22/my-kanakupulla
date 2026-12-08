import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/data/device_book_store.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/brand.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/ui/finance_app/finance_app.dart';
import 'package:finance_app/ui/screens/more/more_screen.dart';
import 'package:finance_app/ui/screens/sign_in/sign_in_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoAuth implements AuthService {
  final _ctrl = StreamController<void>.broadcast();
  @override
  Stream<void> get changes => _ctrl.stream;
  @override
  bool get signedIn => false;
  @override
  String? get email => null;
  @override
  String? get displayName => null;
  @override
  Future<bool> signInWithGoogle() async => false;
  @override
  Future<void> signOut() async {}
}

void main() {
  testWidgets('all assets/brand files are bundled and loadable', (
    tester,
  ) async {
    const assets = [
      BrandAssets.logo,
      BrandAssets.logoSvg,
      BrandAssets.logoMark,
      BrandAssets.logoMarkSvg,
      BrandAssets.logoForeground,
      BrandAssets.logoForegroundSvg,
      BrandAssets.logoLockup,
      BrandAssets.logoSquare,
    ];
    for (final path in assets) {
      final data = await tester.runAsync(() => rootBundle.load(path));
      expect(data, isNotNull, reason: path);
      expect(data!.lengthInBytes, greaterThan(0), reason: path);
    }
  });

  testWidgets('Brand renders SVG marks in light and dark themes cleanly', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          home: const Scaffold(
            body: Column(
              children: [
                Brand(),
                Brand(tile: false),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Brand), findsNWidgets(2));
      expect(find.byType(SvgPicture), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Brand appears on SignIn, More, and DeviceSession lock', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = AppController(repo: DemoRepository());
    addTearDown(app.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SignInScreen(auth: _NoAuth(), onSkip: () {}),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Brand), findsOneWidget);

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(body: MoreScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final moreScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Data and display'),
      200,
      scrollable: moreScroll,
    );
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Hide balances'), findsOneWidget);
    expect(find.text('Data and display'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(Brand),
      200,
      scrollable: moreScroll,
    );
    expect(find.byType(Brand), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Version 1.0.0'),
      200,
      scrollable: moreScroll,
    );
    expect(find.text('Version 1.0.0'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byType(Brand)).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.text('Version 1.0.0')).dy),
    );

    final book = decodeBook(null, 'Locked');
    book.setLock(true);
    FlutterSecureStorage.setMockInitialValues({
      'kanakupulla.private.v1.offline': encodeBook(book),
    });
    book.dispose();
    await tester.pumpWidget(
      DeviceSession(
        services: const PlatformDeviceServices(),
        openBook: () =>
            const DeviceBookStore().open(owner: 'offline', name: 'Locked'),
        builder: (controller) => FinanceApp(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unlock Kanakupulla'), findsOneWidget);
    expect(find.byType(BrandIcon), findsNWidgets(2));
    expect(find.byType(Brand), findsOneWidget);
  });

  testWidgets('Shell AppBar displays Brand on Home and titles on other tabs', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = AppController(repo: DemoRepository());
    addTearDown(app.dispose);

    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: find.byType(AppBar), matching: find.byType(Brand)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Home')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Home'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Records'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.byType(Brand)),
      findsNothing,
    );
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Records')),
      findsOneWidget,
    );
  });
}
