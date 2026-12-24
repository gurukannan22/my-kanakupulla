import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/application/app_controller.dart';

import 'dart:async';

import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/sign_in/sign_in_app.dart';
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

  testWidgets('signing in is the only way in', (tester) async {
    await tester.pumpWidget(
      FinanceApp(
        controller: AppController(repo: DemoRepository()),
        auth: FakeAuth(),
      ),
    );
    expect(find.text('Continue without an account'), findsNothing);
    expect(find.text('Home'), findsNothing);
  });

  testWidgets('a phone with earlier records says they are safe', (
    tester,
  ) async {
    await tester.pumpWidget(
      SignInApp(auth: FakeAuth(), recordsHere: Future.value(true)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('records on this phone are safe'), findsOne);
    expect(find.text('Continue with Google'), findsOneWidget);
  });
}
