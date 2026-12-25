import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/more/more_screen.dart';
import 'package:finance_app/ui/screens/devices/devices_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'auth_test.dart' show FakeAuth;
import 'fake_cloud.dart';

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  late AppController app;
  late FakeAuth auth;
  late FakeCloud cloud;

  setUp(() {
    app = decodeBook(null, 'Fixture');
    auth = FakeAuth();
    cloud = FakeCloud();
    app.cloudBackup = CloudBackup(
      copy: FakeCloudCopy(cloud, app),
      memory: FakeBackupMemory(),
      book: app,
    );
  });
  tearDown(() => app.dispose());

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authServiceProvider.overrideWithValue(auth)],
        child: BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const Scaffold(body: MoreScreen()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapSignOut(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text('Sign out'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
  }

  testWidgets('signed out, More offers sign-in and no backup row', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('Backup'), findsNothing);
  });

  testWidgets('signed in, the account shows once with its backup', (
    tester,
  ) async {
    await auth.signInWithGoogle();
    await show(tester);
    expect(find.text('test@example.com'), findsOneWidget);
    expect(find.text('Sign in with Google'), findsNothing);
    expect(find.text('Starts after your next change'), findsOneWidget);
  });

  testWidgets('a failed backup can be tried again', (tester) async {
    await auth.signInWithGoogle();
    cloud.offline = true;
    await show(tester);
    await app.cloudBackup!.bookSaved(app.durableRevision);
    await tester.pumpAndSettle();
    expect(find.textContaining('Not backed up yet'), findsOneWidget);

    cloud.offline = false;
    await tester.tap(find.text('Backup'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last backed up'), findsOneWidget);
  });

  testWidgets('signing out asks first', (tester) async {
    await auth.signInWithGoogle();
    await show(tester);
    await tapSignOut(tester);
    expect(find.text('Sign out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isTrue);

    await tapSignOut(tester);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(auth.signedIn, isFalse);
  });

  testWidgets('another device can be signed out from here', (tester) async {
    await auth.signInWithGoogle();
    await app.cloudBackup!.bookSaved(app.durableRevision);
    cloud.state = CloudState(
      mark: 'other:1',
      seen: {...cloud.state.seen, 'other': 1},
      devices: [
        ...cloud.state.devices,
        SignedInDevice(id: 'tablet', name: 'Tablet', seen: DateTime.now()),
      ],
    );
    await app.cloudBackup!.sync();
    await show(tester);
    await tester.tap(find.text('Signed-in devices'));
    await tester.pumpAndSettle();
    expect(find.text('Tablet'), findsOneWidget);
    expect(find.textContaining('Main phone, This phone'), findsOneWidget);
    expect(find.textContaining('Android 16, app 1.0.0'), findsOneWidget);

    await tester.tap(find.text('Sign out').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(
      cloud.state.devices.firstWhere((d) => d.id == 'tablet').signOut,
      isTrue,
    );
    expect(find.textContaining('when it next connects'), findsOneWidget);
    expect(auth.signedIn, isTrue);
  });

  /// Adds a tablet that signed in at [since] to the cloud's list.
  Future<void> addTablet(DateTime since) async {
    await auth.signInWithGoogle();
    await app.cloudBackup!.bookSaved(app.durableRevision);
    cloud.state = CloudState(
      mark: 'other:1',
      seen: {...cloud.state.seen, 'other': 1},
      devices: [
        for (final d in cloud.state.devices) d.asMain(false),
        SignedInDevice(
          id: 'tablet',
          name: 'Tablet',
          seen: DateTime.now(),
          since: since,
        ),
      ],
    );
    await app.cloudBackup!.sync();
  }

  testWidgets('signing out on the main phone signs out the others', (
    tester,
  ) async {
    await addTablet(DateTime.now().add(const Duration(minutes: 1)));
    await show(tester);
    await tapSignOut(tester);
    expect(find.text('Sign out everywhere?'), findsOneWidget);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(auth.signedIn, isFalse);
    expect(cloud.state.devices.map((d) => (d.id, d.signOut)), [
      ('tablet', true),
    ]);
  });

  testWidgets('offline, the main phone says the others stay signed in', (
    tester,
  ) async {
    await addTablet(DateTime.now().add(const Duration(minutes: 1)));
    await show(tester);
    cloud.offline = true;
    await tapSignOut(tester);
    await tester.tap(find.text('Sign out').last);
    await tester.pumpAndSettle();
    expect(find.text('Other devices are still signed in'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isTrue);
  });

  testWidgets('waiting devices have their own heading and do not count', (
    tester,
  ) async {
    await addTablet(DateTime.now().add(const Duration(minutes: 1)));
    expect(await app.cloudBackup!.signOutDevices('tablet'), isTrue);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const DevicesScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 device'), findsOneWidget);
    expect(find.text('2 devices'), findsNothing);
    expect(find.text('Waiting to sign out'), findsOneWidget);
    expect(find.text('Tablet'), findsOneWidget);
  });

  testWidgets('another phone must become the main one first', (tester) async {
    await addTablet(DateTime(2026));
    await show(tester);
    await tester.tap(find.text('Signed-in devices'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out'), findsNothing);
    await tester.tap(find.text('Make this the main phone'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out all other devices'), findsOneWidget);
    expect(cloud.state.devices.where((d) => d.main).map((d) => d.id), [
      'phone',
    ]);
  });
}
