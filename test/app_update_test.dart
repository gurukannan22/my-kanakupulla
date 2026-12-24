import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/app_updates.dart';
import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/data/supabase_app_updates.dart';
import 'package:finance_app/domain/app_update.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/sign_in/sign_in_app.dart';
import 'package:finance_app/ui/screens/sign_in/sign_in_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _page = Uri.parse('https://example.test');

AppRelease _release({int code = 110, int oldest = 1, String notes = ''}) =>
    AppRelease(
      code: code,
      name: '1.0.${code - firstReleaseCode}',
      oldestAllowedCode: oldest,
      notes: notes,
      url: _page,
    );

class _FakeUpdates implements AppUpdates {
  _FakeUpdates(this.release, {this.opens = true});

  AppRelease? release;
  bool offline = false, opens;
  final opened = <Uri>[];
  int? askedCode;

  @override
  Future<int> installedCode() async => 105;
  @override
  Future<AppRelease?> latest() async =>
      offline ? throw StateError('offline') : release;
  @override
  Future<bool> asked(int code) async => askedCode == code;
  @override
  Future<void> rememberAsked(int code) async => askedCode = code;
  @override
  Future<bool> open(Uri url) async {
    opened.add(url);
    return opens;
  }
}

class _SignedOut implements AuthService {
  @override
  Stream<void> get changes => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _open(WidgetTester tester, AppUpdates updates) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(390, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    FinanceApp(
      key: UniqueKey(),
      controller: AppController(repo: DemoRepository()),
      updates: updates,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('an update is required only below the oldest allowed version', () {
    final release = _release(code: 110, oldest: 105);
    expect(release.needFor(104), UpdateNeed.required);
    expect(release.needFor(105), UpdateNeed.available);
    expect(release.needFor(109), UpdateNeed.available);
    expect(release.needFor(110), UpdateNeed.none);
    expect(release.needFor(111), UpdateNeed.none);
    // A build made on a computer can't be updated by a release.
    expect(release.needFor(1), UpdateNeed.none);
  });

  test('a row with an unsafe or missing link is ignored', () {
    final row = {
      'latest_code': 110,
      'latest_name': '1.0.10',
      'oldest_allowed_code': 105,
      'notes': ' Faster ',
      'download_url': 'https://example.test',
    };
    final release = releaseFromRow(row)!;
    expect((release.oldestAllowedCode, release.notes), (105, 'Faster'));
    for (final url in [
      null,
      '',
      'http://example.test',
      'intent://x',
      'https:',
    ]) {
      expect(releaseFromRow({...row, 'download_url': url}), isNull);
    }
  });

  testWidgets('a normal update can wait, is asked once and stays in More', (
    tester,
  ) async {
    final updates = _FakeUpdates(_release(notes: '• Faster lists'));
    await _open(tester, updates);
    expect(find.text('Update available'), findsOneWidget);
    expect(find.textContaining('• Faster lists'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(updates.opened, isEmpty);
    expect(find.byType(Shell), findsOneWidget);

    await _open(tester, updates);
    expect(find.text('Update available'), findsNothing);
    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Update available'));
    await tester.pumpAndSettle();
    expect(updates.opened, [_page]);

    // The next version is asked about again.
    updates.release = _release(code: 111);
    await _open(tester, updates);
    expect(find.text('Version 1.0.11 is ready.'), findsOneWidget);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(updates.opened, [_page, _page]);
  });

  testWidgets('a version that is too old only offers the update', (
    tester,
  ) async {
    final updates = _FakeUpdates(_release(oldest: 106), opens: false);
    await _open(tester, updates);
    expect(find.text('Update to keep using Kanakupulla'), findsOneWidget);
    expect(find.byType(Shell), findsNothing);
    await tester.tap(find.text('Download update'));
    await tester.pumpAndSettle();
    expect(find.textContaining('https://example.test'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the required update fits large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _open(tester, _FakeUpdates(_release(oldest: 106)));
    expect(find.text('Download update'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the app opens with no internet and looks again on return', (
    tester,
  ) async {
    final updates = _FakeUpdates(_release())..offline = true;
    await _open(tester, updates);
    expect(find.byType(Shell), findsOneWidget);
    expect(find.text('Update available'), findsNothing);

    updates.offline = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Update available'), findsOneWidget);
  });

  testWidgets('a signed-out phone is told about updates too', (tester) async {
    kUseGoogleFonts = false;
    Future<void> open(AppUpdates updates) async {
      await tester.pumpWidget(
        SignInApp(key: UniqueKey(), auth: _SignedOut(), updates: updates),
      );
      await tester.pumpAndSettle();
    }

    final updates = _FakeUpdates(_release());
    await open(updates);
    await tester.tap(find.text('Update'));
    await tester.pumpAndSettle();
    expect(updates.opened, [_page]);
    expect(find.byType(SignInScreen), findsOneWidget);

    await open(_FakeUpdates(_release(oldest: 106)));
    expect(find.text('Update to keep using Kanakupulla'), findsOneWidget);
    expect(find.byType(SignInScreen), findsNothing);
  });
}
