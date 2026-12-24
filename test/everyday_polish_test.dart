import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/together_repository.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/record_search.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/online_couple/online_couple_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/screens/sign_in/sign_in_screen.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

import 'support/statistics_book.dart';

LedgerTransaction _record(
  String id, {
  String title = 'Lunch',
  String category = 'Dining out',
  int paise = 45000,
  DateTime? date,
  String from = 'cash',
  String? to,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: title,
  category: category,
  date: date ?? DateTime.now(),
  kind: to == null ? TransactionKind.expense : TransactionKind.transfer,
  postings: [Posting(from, -paise), Posting(to ?? 'expense', paise)],
);

/// A linked space whose next save fails.
class _Together implements TogetherRepository {
  Object? failure;
  final saved = <String>[];
  final _now = TogetherOverview(
    memberId: 'me',
    workspaceId: 'ws',
    partnerId: 'asha',
    partnerName: 'Asha',
    budgets: [(id: 'b', title: 'Food', limitPaise: 1234500)],
  );

  @override
  TogetherOverview get cached => _now;
  @override
  Future<TogetherOverview> refresh() async => _now;
  @override
  Future<void> addGoal(String space, String title, int targetPaise) async {
    if (failure case final error?) {
      failure = null;
      throw error;
    }
    saved.add('$title $targetPaise');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SlowAuth implements AuthService {
  final asked = Completer<bool>();
  @override
  Future<bool> signInWithGoogle() => asked.future;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => kUseGoogleFonts = false);

  AppController open() {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    return app;
  }

  Future<void> show(
    WidgetTester tester,
    AppController app,
    Widget home, {
    TogetherRepository? together,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        overrides: [togetherRepositoryProvider.overrideWithValue(together)],
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: Scaffold(body: home),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('search finds words in any order and exact amounts', () {
    final lunch = _record('a', paise: 125050);
    expect(recordMatches(lunch, ''), isTrue);
    expect(recordMatches(lunch, 'dining LUNCH'), isTrue);
    expect(recordMatches(lunch, '1250'), isTrue);
    expect(recordMatches(lunch, '₹1,250.5'), isTrue);
    expect(recordMatches(lunch, 'lunch 1250.50'), isTrue);
    expect(recordMatches(lunch, '125'), isFalse);
    expect(recordMatches(lunch, '1250.7'), isFalse);
    expect(recordMatches(lunch, 'lunch rent'), isFalse);
  });

  group('Records', () {
    testWidgets('an empty search offers the dates that have a match', (
      tester,
    ) async {
      final app = open()
        ..addTransaction(_record('new'))
        ..addTransaction(
          _record('old', title: 'Boots', date: DateTime(2024, 3, 2)),
        );
      await show(tester, app, const TransactionsScreen());
      await tester.tap(find.byTooltip('Change period'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last 7 days').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'boots');
      await tester.pumpAndSettle();
      expect(find.text('No matches in Last 7 days'), findsOneWidget);
      await tester.tap(find.text('Search all dates'));
      await tester.pumpAndSettle();
      expect(find.text('Boots'), findsWidgets);
      expect(find.textContaining('No matches'), findsNothing);
    });

    testWidgets('an empty search offers the other accounts', (tester) async {
      final app = open()
        ..addAccount(
          const LedgerAccount(
            id: 'bank',
            name: 'Bank',
            kind: AccountKind.asset,
            ownerId: 'me',
            icon: 'bank',
          ),
        )
        ..addTransaction(_record('boots', title: 'Boots', from: 'bank'));
      await show(tester, app, const TransactionsScreen());
      await tester.tap(find.text('Cash'));
      await tester.pumpAndSettle();
      expect(find.text('No records yet'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '450');
      await tester.pumpAndSettle();
      expect(find.text('No matches in Cash'), findsOneWidget);
      await tester.tap(find.text('Search all accounts'));
      await tester.pumpAndSettle();
      expect(find.text('Boots'), findsWidgets);
    });

    testWidgets('changing many categories skips transfers and can be undone', (
      tester,
    ) async {
      final app = open()
        ..addAccount(
          const LedgerAccount(
            id: 'bank',
            name: 'Bank',
            kind: AccountKind.asset,
            ownerId: 'me',
            icon: 'bank',
          ),
        )
        ..addTransaction(_record('lunch'))
        ..addTransaction(
          _record('move', title: 'Withdraw', category: 'Transfer', to: 'bank'),
        );
      await show(tester, app, const TransactionsScreen());
      await tester.tap(find.byTooltip('Select records'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Categorize (2)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groceries').last);
      await tester.pumpAndSettle();
      String category(String id) =>
          app.transactions.firstWhere((t) => t.id == id).category;
      expect(category('lunch'), 'Groceries');
      expect(category('move'), 'Transfer');
      expect(
        find.text('1 record moved to Groceries. 1 left as it was.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(category('lunch'), 'Dining out');
    });
  });

  group('A record', () {
    Future<void> start(WidgetTester tester, AppController app) async {
      await show(
        tester,
        app,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => openEntryForm(context, EntryKind.expense),
            child: const Text('Start'),
          ),
        ),
      );
      await tester.tap(find.text('Start'));
      await tester.pumpAndSettle();
    }

    testWidgets('closes at once when nothing was entered', (tester) async {
      await start(tester, open());
      await tester.tap(find.text('Income'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Start'), findsOneWidget);
    });

    testWidgets('asks before an entered amount is lost', (tester) async {
      await start(tester, open());
      await tester.tap(find.text('7'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard changes?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('₹7'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard changes'));
      await tester.pumpAndSettle();
      expect(find.text('Start'), findsOneWidget);
    });

    testWidgets('a transfer with one account offers to add another', (
      tester,
    ) async {
      await start(tester, open());
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add an account'));
      await tester.pumpAndSettle();
      expect(find.byType(EntryFormScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Together', () {
    testWidgets('a failed save keeps what was typed', (tester) async {
      final repo = _Together()..failure = const TogetherFailure('Try later.');
      await show(
        tester,
        open(),
        OnlineCoupleScreen(repository: repo),
        together: repo,
      );
      await tester.ensureVisible(find.text('Add goal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add goal'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Goa trip');
      await tester.enterText(find.byType(TextFormField).last, '5000');
      await tester.tap(find.widgetWithText(FilledButton, 'Add goal'));
      await tester.pumpAndSettle();
      expect(find.text('Try later.'), findsOneWidget);
      expect(find.text('Goa trip'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add goal'));
      await tester.pumpAndSettle();
      expect(repo.saved, ['Goa trip 500000']);
      expect(find.text('Try later.'), findsNothing);
    });

    testWidgets('amounts hide with the rest of the app', (tester) async {
      final repo = _Together();
      await show(
        tester,
        open(),
        OnlineCoupleScreen(repository: repo),
        together: repo,
      );
      expect(find.textContaining('12,345'), findsWidgets);
      await tester.tap(find.byTooltip('Hide balances'));
      await tester.pumpAndSettle();
      expect(find.textContaining('12,345'), findsNothing);
      expect(find.byTooltip('Show balances'), findsOneWidget);
    });
  });

  testWidgets('Show amounts can be seen in Statistics', (tester) async {
    final app = fullStatisticsBook()..toggleBalance();
    addTearDown(app.dispose);
    if (app.showBalance) app.toggleBalance();
    await show(tester, app, const ReportsScreen());
    expect(find.text('Show amounts'), findsOneWidget);
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets('tabs on a coloured header can be read', (tester) async {
    await show(tester, open(), const EntryFormScreen(entry: EntryKind.expense));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
  });

  testWidgets('signing in says so while it waits', (tester) async {
    final auth = _SlowAuth();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: SignInScreen(auth: auth),
      ),
    );
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    expect(find.text('Signing in…'), findsOneWidget);
    auth.asked.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Continue with Google'), findsOneWidget);
  });
}
