import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/more/more_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'auth_test.dart' show FakeAuth;

class _Copy implements CloudCopy {
  bool offline = false;
  @override
  Future<String> readMark() async => '';
  @override
  String markOf(Object copy) => '';
  @override
  bool onPhone(Object copy) => true;
  @override
  Future<Object?> fetch() async => null;
  @override
  Future<bool> push(String mark) async {
    if (offline) throw StateError('offline');
    return true;
  }

  @override
  Future<void> restore(Object copy) async {}
}

class _Memory implements BackupMemory {
  BackupTodo todo = BackupTodo.none;
  DateTime? at;
  @override
  Future<BackupTodo> readTodo() async => todo;
  @override
  Future<void> writeTodo(BackupTodo value) async => todo = value;
  @override
  Future<DateTime?> readSavedAt() async => at;
  @override
  Future<void> writeSavedAt(DateTime value) async => at = value;
  @override
  Future<List<String>> readMarks() async => const [];
  @override
  Future<void> writeMarks(List<String> marks) async {}
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  late AppController app;
  late FakeAuth auth;
  late _Copy copy;

  setUp(() {
    app = decodeBook(null, 'Fixture');
    auth = FakeAuth();
    copy = _Copy();
    app.cloudBackup = CloudBackup(copy: copy, memory: _Memory(), book: app);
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
    copy.offline = true;
    await show(tester);
    await app.cloudBackup!.bookSaved(app.durableRevision);
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn\'t back up'), findsOneWidget);

    copy.offline = false;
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
}
