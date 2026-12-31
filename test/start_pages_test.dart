import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/book_session.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/data/supabase_auth.dart';
import 'package:finance_app/domain/home_board.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/common/start_pages_store.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/screens/more/more_screen.dart';
import 'package:finance_app/ui/screens/payment_popup/payment_popup_screen.dart';
import 'package:finance_app/ui/screens/setup/setup_screen.dart';
import 'package:finance_app/ui/screens/start_pages/permissions_screen.dart';
import 'package:finance_app/ui/screens/start_pages/tutorial_screen.dart';
import 'package:finance_app/ui/shell/start_coordinator.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User;

import 'fake_cloud.dart';

class _Device extends PlatformDeviceServices {
  bool captureEnabled = false;
  bool smsAllowed = false;
  bool readAlerts = false;
  bool showNotifications = false;
  int smsRequests = 0;
  int promptRequests = 0;
  int settingsVisits = 0;
  int launchReads = 0;
  Completer<SharedFile?>? waitingStatement;
  WidgetRequest? widgetRequest;

  @override
  Future<bool> authenticate(String reason) async => true;

  @override
  Future<WidgetRequest?> takeWidgetRequest() async {
    final request = widgetRequest;
    widgetRequest = null;
    return request;
  }

  @override
  Future<SharedFile?> takeSharedStatement() async {
    launchReads++;
    final statement = waitingStatement;
    waitingStatement = null;
    return await statement?.future;
  }

  @override
  Future<CaptureAccess> captureAccess() async => (
    enabled: captureEnabled,
    mail: false,
    sms: smsAllowed,
    notifications: readAlerts,
    prompts: showNotifications,
    battery: false,
    autostart: AutostartState.none,
    overApps: false,
    overAppsAllowed: false,
  );

  @override
  Future<void> setCaptureEnabled(bool enabled) async {
    captureEnabled = enabled;
  }

  @override
  Future<bool> requestCaptureSms() async {
    smsRequests++;
    return false;
  }

  @override
  Future<bool> requestPromptPermission() async {
    promptRequests++;
    return false;
  }

  @override
  Future<bool> openAppSettings() async {
    settingsVisits++;
    return true;
  }
}

class _FailingStartPagesStore extends StartPagesStore {
  const _FailingStartPagesStore({required this.failRead}) : super('owner');

  final bool failRead;

  @override
  Future<Set<StartPage>?> completed() async {
    if (failRead) throw StateError('Could not read startup progress');
    return {};
  }

  @override
  Future<void> finish(StartPage stage) async {
    throw StateError('Could not save startup progress');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const appChannel = MethodChannel('kanakupulla/app');
  const captureChannel = MethodChannel('kanakupulla/capture');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, Map<String, int>> versions;
  late bool fresh;
  late _Device device;

  setUp(() {
    kUseGoogleFonts = false;
    versions = {};
    fresh = true;
    device = _Device();
    messenger.setMockMethodCallHandler(appChannel, (call) async {
      switch (call.method) {
        case 'startPages':
          return {...?versions[call.arguments], 'fresh': fresh ? 1 : 0};
        case 'finishStartPage':
          final args = call.arguments as Map;
          final owner = args['owner'] as String;
          final page = args['page'] as String;
          final version = args['version'] as int;
          (versions[owner] ??= {})[page] = version;
          return null;
        default:
          return null;
      }
    });
    messenger.setMockMethodCallHandler(captureChannel, (call) async {
      if (call.method == 'permissionSettings') {
        return [
          if (device.smsRequests >= 2) 'sms',
          if (device.promptRequests >= 2) 'prompts',
        ];
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(appChannel, null);
    messenger.setMockMethodCallHandler(captureChannel, null);
  });

  Widget view(
    AppController app, {
    bool newSignUp = true,
    String owner = 'owner',
    bool signedIn = false,
    StartPagesStore? store,
    bool dark = false,
    double scale = 1,
    Widget home = const Scaffold(body: Text('Home')),
  }) => BookScope(
    controller: app,
    overrides: [
      startPagesStoreProvider.overrideWithValue(
        store ?? StartPagesStore(owner, newSignUp: newSignUp),
      ),
      justSignedInProvider.overrideWithValue(signedIn),
      deviceServicesProvider.overrideWithValue(device),
    ],
    child: MaterialApp(
      theme: buildTheme(dark ? Brightness.dark : Brightness.light),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: StartCoordinator(child: home),
    ),
  );

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text).hitTestable());
    await tester.pumpAndSettle();
  }

  testWidgets('tutorial and permissions finish before setup waits for cloud', (
    tester,
  ) async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    final cloud = FakeCloud();
    final backup = app.cloudBackup = CloudBackup(
      copy: FakeCloudCopy(cloud, app),
      memory: FakeBackupMemory(),
      book: app,
    );
    await tester.pumpWidget(view(app, signedIn: true));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen), findsOneWidget);
    expect(versions, isEmpty);
    expect(backup.status, BackupStatus.idle);

    await tap(tester, 'Next');
    expect(find.text('Catch payments'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Add a payment'), findsOneWidget);
    expect(versions, isEmpty);

    await tap(tester, 'Skip');
    expect(find.byType(PermissionsScreen), findsOneWidget);
    expect(versions['owner'], {'tutorial': 1});
    expect(device.smsRequests, 0);
    expect(device.promptRequests, 0);
    await tap(tester, 'Not now');
    expect(versions['owner'], {'tutorial': 1, 'permissions': 1});
    expect(find.byType(SetupScreen), findsNothing);

    await backup.load();
    await backup.sync();
    await tester.pumpAndSettle();
    expect(backup.status, BackupStatus.saved);
    expect(find.byType(SetupScreen), findsOneWidget);
  });

  testWidgets('someone who signed up before never gets the tutorial', (
    tester,
  ) async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    await tester.pumpWidget(view(app, newSignUp: false, signedIn: true));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen, skipOffstage: false), findsNothing);
    expect(find.byType(PermissionsScreen), findsOneWidget);
    await tap(tester, 'Not now');
    expect(find.byType(SetupScreen), findsOneWidget);
  });

  testWidgets('a new sign-up on an updated install gets the tutorial', (
    tester,
  ) async {
    fresh = false;
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    await tester.pumpWidget(view(app, signedIn: true));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen), findsOneWidget);
    await tap(tester, 'Skip');
    expect(find.byType(PermissionsScreen, skipOffstage: false), findsNothing);
    expect(find.byType(SetupScreen), findsOneWidget);
  });

  testWidgets('a book with accounts skips the tutorial', (tester) async {
    fresh = false;
    final app = decodeBook(null, 'Owner')
      ..addAccount(
        const LedgerAccount(
          id: 'bank',
          name: 'Bank',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'bank',
          openingPaise: 100,
        ),
      );
    addTearDown(app.dispose);
    await tester.pumpWidget(view(app));
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen, skipOffstage: false), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  test('only the sign-in that made the account counts as a sign-up', () {
    User user(String? latest) => User(
      id: 'u',
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-12-01T10:00:00.120Z',
      lastSignInAt: latest,
    );
    expect(isFirstSignIn(user('2026-12-01T10:00:02.5Z')), isTrue);
    expect(isFirstSignIn(user('2026-12-20T10:00:00Z')), isFalse);
    expect(isFirstSignIn(user(null)), isFalse);
    expect(isFirstSignIn(null), isFalse);
  });

  testWidgets('signing in to an empty book on an updated install opens setup', (
    tester,
  ) async {
    fresh = false;
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    await tester.pumpWidget(view(app, newSignUp: false, signedIn: true));
    await tester.pumpAndSettle();

    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.byType(TutorialScreen, skipOffstage: false), findsNothing);
    expect(find.byType(PermissionsScreen, skipOffstage: false), findsNothing);
  });

  testWidgets('failed startup read still allows first setup', (tester) async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      view(
        app,
        signedIn: true,
        store: const _FailingStartPagesStore(failRead: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.byType(TutorialScreen, skipOffstage: false), findsNothing);
    expect(find.byType(PermissionsScreen, skipOffstage: false), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed completion writes leave the start pages usable', (
    tester,
  ) async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      view(
        app,
        signedIn: true,
        store: const _FailingStartPagesStore(failRead: false),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Skip');
    expect(find.byType(PermissionsScreen), findsOneWidget);
    await tap(tester, 'Not now');
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('More opens permissions and has no tutorial', (tester) async {
    fresh = false;
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      view(app, newSignUp: false, home: const MoreScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MoreScreen), findsOneWidget);
    expect(find.byType(TutorialScreen), findsNothing);
    expect(find.byType(SetupScreen), findsNothing);

    Future<void> openMoreRow(String label) async {
      final row = find.text(label);
      await tester.scrollUntilVisible(
        row,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tap(tester, label);
    }

    await openMoreRow('Permissions');
    expect(find.byType(PermissionsScreen), findsOneWidget);
    await tap(tester, 'Not now');
    expect(find.byType(MoreScreen), findsOneWidget);
    expect(find.text('Tutorial', skipOffstage: false), findsNothing);
    expect(versions, isEmpty);
  });

  testWidgets(
    'tutorial and permission versions belong to the signed-in owner',
    (tester) async {
      final first = decodeBook(null, 'First');
      final other = decodeBook(null, 'Other');
      addTearDown(first.dispose);
      addTearDown(other.dispose);
      Future<void> show(AppController app, String owner) async {
        await tester.pumpWidget(view(app, owner: owner));
        await tester.pumpAndSettle();
      }

      await show(first, 'first');
      await tap(tester, 'Skip');
      await tap(tester, 'Not now');
      await show(other, 'other');
      expect(find.byType(TutorialScreen), findsOneWidget);
      expect(versions['other'], isNull);
      await tap(tester, 'Skip');
      await show(first, 'first');
      expect(find.byType(TutorialScreen), findsNothing);
      expect(find.byType(PermissionsScreen), findsNothing);
      await show(other, 'other');
      expect(find.byType(TutorialScreen), findsNothing);
      expect(find.byType(PermissionsScreen), findsOneWidget);
      expect(versions['other'], {'tutorial': 1});
    },
  );

  testWidgets('unlock and Android launch requests come before start pages', (
    tester,
  ) async {
    final app = decodeBook(null, 'Owner')..setLock(true);
    final statement = device.waitingStatement = Completer<SharedFile?>();
    device.widgetRequest = (page: WidgetPage.budgets, value: '');
    await tester.pumpWidget(
      DeviceSession(
        openBook: () async =>
            OpenBook(controller: app, save: (_) async {}, close: () async {}),
        services: device,
        builder: (book) => view(book, signedIn: true),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unlock Kanakupulla'), findsOneWidget);
    expect(device.launchReads, 0);
    expect(find.byType(TutorialScreen, skipOffstage: false), findsNothing);
    await tap(tester, 'Unlock Kanakupulla');
    expect(device.launchReads, 1);
    expect(find.byType(TutorialScreen), findsNothing);
    expect(find.byType(BudgetsScreen), findsNothing);

    statement.complete((name: 'example.csv', bytes: Uint8List.fromList([1])));
    await tester.pumpAndSettle();
    expect(find.byType(ImportReview), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(BudgetsScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TutorialScreen), findsOneWidget);
    expect(app.sharedStatement, isNull);
    expect(app.widgetRequest, isNull);
    await tap(tester, 'Skip');
    await tap(tester, 'Not now');
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(versions['owner'], {'tutorial': 1, 'permissions': 1});
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });

  testWidgets('payment pop-up is hidden without access to payment sources', (
    tester,
  ) async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    versions['owner'] = {'tutorial': 1};
    await tester.pumpWidget(view(app));
    await tester.pumpAndSettle();

    expect(find.byType(PermissionsScreen), findsOneWidget);
    expect(find.widgetWithText(MenuRow, 'Payment pop-up'), findsNothing);
    expect(find.text('Not now'), findsOneWidget);
  });

  testWidgets('SMS access links to Payment pop-up until capture is turned on', (
    tester,
  ) async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    versions['owner'] = {'tutorial': 1};
    device.smsAllowed = true;
    await tester.pumpWidget(view(app));
    await tester.pumpAndSettle();

    final row = find.widgetWithText(MenuRow, 'Payment pop-up');
    expect(row, findsOneWidget);
    expect(find.text('Turn on to log payments as they happen'), findsOneWidget);
    await tester.ensureVisible(row);
    await tap(tester, 'Payment pop-up');
    expect(find.byType(PaymentPopupScreen), findsOneWidget);
    expect(device.captureEnabled, isFalse);

    final toggle = find.widgetWithText(SwitchListTile, 'Payment pop-up');
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('Log payments as they happen'), findsOneWidget);
    expect(device.captureEnabled, isFalse);
    await tester.tap(find.widgetWithText(FilledButton, 'Turn on'));
    await tester.pumpAndSettle();
    expect(device.captureEnabled, isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(PermissionsScreen), findsOneWidget);
    expect(row, findsNothing);
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets(
    'denied SMS offers Settings and resume checks both alert permissions',
    (tester) async {
      final app = decodeBook(null, 'Owner');
      addTearDown(app.dispose);
      versions['owner'] = {'tutorial': 1};
      await tester.pumpWidget(view(app));
      await tester.pumpAndSettle();
      expect(device.smsRequests, 0);
      expect(device.promptRequests, 0);

      for (var i = 1; i <= 2; i++) {
        await tap(tester, 'Bank SMS');
        expect(device.smsRequests, i - 1);
        await tap(tester, 'Continue');
        expect(device.smsRequests, i);
        expect(find.text('SMS access is off.'), findsOneWidget);
      }
      await tap(tester, 'Bank SMS');
      expect(device.smsRequests, 2);
      expect(device.settingsVisits, 1);

      final alerts = find.widgetWithText(MenuRow, 'Payment app alerts');
      final notifications = find.widgetWithText(MenuRow, 'Notifications');
      device.readAlerts = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: alerts, matching: find.text('Allowed')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: notifications, matching: find.text('Allow')),
        findsOneWidget,
      );
      await tap(tester, 'Notifications');
      expect(device.promptRequests, 1);
      await tap(tester, 'Notifications');
      expect(device.promptRequests, 2);
      expect(
        find.descendant(of: notifications, matching: find.text('Settings')),
        findsOneWidget,
      );
      await tap(tester, 'Notifications');
      expect(device.promptRequests, 2);
      expect(device.settingsVisits, 2);
      expect(find.text('Not now'), findsNothing);
      await tap(tester, 'Done');
      expect(find.text('Home'), findsOneWidget);
    },
  );

  for (final dark in [false, true]) {
    testWidgets('start pages fit 320 × 480 at 200% (dark: $dark)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = decodeBook(null, 'Owner');
      addTearDown(app.dispose);
      await tester.pumpWidget(view(app, dark: dark, scale: 2));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        expect(find.text('Skip').hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tap(tester, 'Next');
      }
      expect(find.text('Skip').hitTestable(), findsOneWidget);
      device.smsAllowed = dark;
      await tap(tester, 'Done');
      final lastRow = dark ? 'Payment pop-up' : 'Notifications';
      await tester.scrollUntilVisible(find.text(lastRow), 120);
      await tester.ensureVisible(find.text(lastRow));
      await tester.pumpAndSettle();
      expect(find.text(lastRow).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, dark ? 'Done' : 'Not now');
      expect(find.text('Home'), findsOneWidget);
    });
  }
}
