import 'dart:async';
import 'dart:io';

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
  Future<void> signOutOthers() async {}

  @override
  Future<void> signOut() async {}
}

void main() {
  test('Android matches the Flutter launch colour in both modes', () {
    String resource(String path) =>
        File('android/app/src/main/res/$path').readAsStringSync();
    for (final qualifier in ['values', 'values-night']) {
      expect(
        resource('$qualifier/colors.xml'),
        contains('<color name="launch_background">#245C43</color>'),
      );
      expect(
        resource('$qualifier/styles.xml'),
        contains('name="android:windowBackground">@color/launch_background'),
      );
      final splash = resource('$qualifier-v31/styles.xml');
      expect(
        splash,
        contains(
          'name="android:windowSplashScreenBackground">@color/launch_background',
        ),
      );
      expect(
        splash,
        contains(
          'name="android:windowSplashScreenAnimatedIcon">@drawable/launch_logo',
        ),
      );
    }
    for (final qualifier in ['drawable', 'drawable-v21']) {
      expect(
        resource('$qualifier/launch_background.xml'),
        contains('@drawable/launch_logo'),
      );
    }
    final logo = resource('drawable/launch_logo.xml');
    expect(logo, contains('android:width="288dp"'));
    expect(logo, contains('android:height="288dp"'));
    expect(BrandAssets.tileColor, const Color(0xff245c43));
  });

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
      'assets/brand/google_g.svg',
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
            body: Column(children: [Brand(), Brand(tile: false)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Brand), findsNWidgets(2));
      expect(find.byType(SvgPicture), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Brand appears on More and the DeviceSession lock', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = AppController(repo: DemoRepository());
    addTearDown(app.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: SignInScreen(auth: _NoAuth()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in to Kanakupulla'), findsOneWidget);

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

  testWidgets('the tabs start with the accounts, not a logo', (tester) async {
    kUseGoogleFonts = false;
    final app = AppController(repo: DemoRepository());
    addTearDown(app.dispose);

    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();

    // The accounts sit at the top instead of a logo or a page name.
    expect(find.byType(Brand), findsNothing);
    expect(find.text('Home'), findsOneWidget);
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
    expect(find.byType(Brand), findsNothing);
    expect(find.text('Search records'), findsOneWidget);
  });
}
