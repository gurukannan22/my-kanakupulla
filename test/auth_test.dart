import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/application/app_controller.dart';

import 'dart:async';

import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/data/device_offline_choice.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeAuth implements AuthService {
  FakeAuth({this.configured = true, this.cancel = false});
  final bool configured, cancel;
  final _ctrl = StreamController<void>.broadcast();
  bool _in = false;

  @override
  Stream<void> get changes => _ctrl.stream;
  @override
  bool get signedIn => _in;
  @override
  String? get email => _in ? 'test@example.com' : null;
  @override
  String? get displayName => _in ? 'Test User' : null;

  @override
  Future<bool> signInWithGoogle() async {
    if (!configured) throw GoogleNotConfigured();
    if (cancel) return false;
    _in = true;
    _ctrl.add(null);
    return true;
  }

  @override
  Future<void> signOutOthers() async {}

  @override
  Future<void> signOut() async {
    _in = false;
    _ctrl.add(null);
  }
}

void main() {
  testWidgets('signing in with Google opens the app', (tester) async {
    await tester.pumpWidget(
      FinanceApp(
        controller: AppController(repo: DemoRepository()),
        auth: FakeAuth(),
      ),
    );
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsNothing);
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('cancelling the picker stays on sign-in', (tester) async {
    await tester.pumpWidget(
      FinanceApp(
        controller: AppController(repo: DemoRepository()),
        auth: FakeAuth(cancel: true),
      ),
    );
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
  });

  testWidgets('missing client id shows a setup hint', (tester) async {
    await tester.pumpWidget(
      FinanceApp(
        controller: AppController(repo: DemoRepository()),
        auth: FakeAuth(configured: false),
      ),
    );
    await tester.tap(find.text('Continue with Google'));
    await tester.pumpAndSettle();
    expect(find.textContaining('GOOGLE_WEB_CLIENT_ID'), findsOneWidget);
  });

  testWidgets('continue without an account', (tester) async {
    await tester.pumpWidget(
      FinanceApp(
        controller: AppController(repo: DemoRepository()),
        auth: FakeAuth(),
      ),
    );
    await tester.tap(find.text('Continue without an account'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
  });

  testWidgets('the choice to stay offline is kept until a sign-in', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final choice = await DeviceOfflineChoice.load();
    Widget app(Key key) => ProviderScope(
      key: key,
      overrides: [
        authServiceProvider.overrideWithValue(FakeAuth()),
        offlineChoiceProvider.overrideWithValue(choice),
      ],
      child: FinanceApp(controller: AppController(repo: DemoRepository())),
    );
    await tester.pumpWidget(app(const ValueKey(1)));
    await tester.tap(find.text('Continue without an account'));
    await tester.pumpAndSettle();
    expect((await DeviceOfflineChoice.load()).chosen, isTrue);

    await tester.pumpWidget(app(const ValueKey(2)));
    await tester.pumpAndSettle();
    expect(find.text('Continue without an account'), findsNothing);
    expect(find.text('Home'), findsOneWidget);

    await choice.forget();
    expect((await DeviceOfflineChoice.load()).chosen, isFalse);
    await tester.pumpWidget(app(const ValueKey(3)));
    await tester.pumpAndSettle();
    expect(find.text('Continue without an account'), findsOneWidget);
  });
}
