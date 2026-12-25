import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/local_pairing.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:finance_app/domain/statistics_period.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/budget_line.dart';
import 'package:finance_app/ui/screens/budget_editor/budget_editor.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter_test/flutter_test.dart';

AppController _book({bool linked = false}) {
  final repo = InMemoryLedger();
  repo.addAccount(
    const LedgerAccount(
      id: 'bank',
      name: 'Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 5000000,
      icon: 'bank',
    ),
  );
  final app = AppController(
    repo: repo,
    pairing: linked
        ? (LocalPairingService()
            ..generateCode()
            ..simulatePartnerJoined())
        : null,
    profileName: 'Leo',
    local: true,
  );
  if (linked) {
    repo.addAccount(
      const LedgerAccount(
        id: 'shared-bank',
        name: 'Shared Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        visibility: Visibility.shared,
        icon: 'bank',
      ),
    );
  }
  return app;
}

LedgerTransaction _expense(
  String id,
  int paise, {
  String space = 'me',
  String category = 'Groceries',
  String? spentFor,
  String? refundOf,
  DateTime? date,
  Visibility visibility = Visibility.private,
  Split? split,
}) => LedgerTransaction(
  id: id,
  workspaceId: space,
  title: id,
  date: date ?? DateTime.now(),
  kind: TransactionKind.expense,
  category: category,
  spentFor: spentFor,
  refundOf: refundOf,
  visibility: visibility,
  split: split,
  accountLabel: 'Bank',
  status: RecordStatus.verified,
  postings: [
    Posting(visibility == Visibility.shared ? 'shared-bank' : 'bank', -paise),
    Posting('expense', paise),
  ],
);

Widget _wrapDark(AppController app, Widget child) => BookScope(
  controller: app,
  child: MaterialApp(
    theme: buildTheme(Brightness.dark),
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(2.0),
      ),
      child: inner!,
    ),
    home: child,
  ),
);

void main() {
  setUp(() {
    kUseGoogleFonts = false;
  });

  test('old book data without spentFor or everyone loads as Not set and Everyone', () {
    final app = _book();
    addTearDown(app.dispose);
    app.addTransaction(_expense('old-1', 15000));
    app.saveBudget(
      const Budget(
        id: 'old-b',
        workspaceId: 'me',
        title: 'Food',
        category: 'Groceries',
        limitPaise: 500000,
      ),
    );
    final raw = jsonDecode(encodeBook(app)) as Map<String, dynamic>;
    (raw['entries'] as List).first.remove('spentFor');
    (raw['budgets'] as List).first.remove('everyone');
    raw.remove('spentForChoices');

    final loaded = decodeBook(jsonEncode(raw), 'Leo');
    addTearDown(loaded.dispose);
    expect(loaded.transactions.single.spentFor, isNull);
    expect(loaded.budgets.single.everyone, isTrue);
    expect(loaded.hasOtherSpentFor, isFalse);
  });

  test('imports stay Not set and never default to Me', () {
    final app = _book();
    addTearDown(app.dispose);
    final line = StatementLine(
      'row-1',
      DateTime(2026, 12, 10),
      'Jio Recharge',
      -29900,
    );
    expect(app.addStatementLine(line, app.accounts.first, 'CSV'), isTrue);
    expect(app.transactions.single.spentFor, isNull);
  });

  test('refund follows original expense category and For', () {
    final app = _book();
    addTearDown(app.dispose);
    final original = _expense(
      'mum-meds',
      100000,
      category: 'Medicines',
      spentFor: 'Mum',
    );
    app.addTransaction(original);
    app.refund(original, 40000);
    final refundTx = app.transactions.firstWhere((t) => t.refundOf == original.id);
    expect(refundTx.category, 'Medicines');
    expect(refundTx.spentFor, 'Mum');
  });

  test('By who adds up in exact paise to spending total, including refunds', () {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final app = _book();
    addTearDown(app.dispose);
    final mumBill = _expense(
      'mum',
      120001,
      category: 'Medicines',
      spentFor: 'Mum',
      date: day,
    );
    app
      ..addTransaction(_expense('me', 50000, spentFor: 'Me', date: day))
      ..addTransaction(mumBill)
      ..addTransaction(
        _expense('pair', 120000, spentFor: 'Me + Anu', date: day),
      )
      ..addTransaction(_expense('unset', 30005, date: day))
      ..addTransaction(
        _expense(
          'pair-split',
          100000,
          spentFor: 'Me + Anu',
          date: day,
          split: const Split(paidByMe: true, mySharePaise: 50000),
        ),
      );
    app.refund(mumBill, 20001);

    final period = StatPeriod(StatRange.month, now);
    final entries = cashEntries(app.transactions);
    final total = flowIn(entries, period.span).expense;
    final groups = groupStats(
      entries,
      period.span,
      period.previous,
      by: StatGroup.recipient,
    );
    final sum = groups.fold<int>(0, (s, g) => s + g.amount);
    expect(sum, total);
    expect(groups.firstWhere((g) => g.name == 'Mum').amount, 100000);
    expect(groups.firstWhere((g) => g.name == 'Me + Anu').amount, 170000);
    expect(groups.firstWhere((g) => g.name == 'Me').amount, 50000);
    expect(groups.firstWhere((g) => g.name.isEmpty).amount, 30005);
  });

  test('templates and planned payments remember For and pass it to records', () {
    final app = _book();
    addTearDown(app.dispose);
    final today = DateTime.now();
    final bill = PlannerItem(
      id: 'mum-jio',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Mum Jio',
      amount: 29900,
      date: today,
      note: 'Mobile & internet',
      account: 'bank',
      spentFor: 'Mum',
    );
    final template = PlannerItem(
      id: 'tpl-outing',
      workspace: 'me',
      type: PlanType.template,
      title: 'Movie',
      amount: 80000,
      note: 'Movies and outings',
      account: 'bank',
      spentFor: 'Me + Anu',
    );
    app
      ..saveItem(bill)
      ..saveItem(template);
    expect(app.recordPlan(bill), isTrue);
    final recorded = app.transactions.single;
    expect(recorded.spentFor, 'Mum');

    final restored = decodeBook(encodeBook(app), 'Leo');
    addTearDown(restored.dispose);
    expect(
      restored.items.firstWhere((i) => i.id == 'tpl-outing').spentFor,
      'Me + Anu',
    );
    expect(restored.transactions.single.spentFor, 'Mum');
  });

  test('Me budget excludes Not set and reports it separately; Everyone includes all', () {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final app = _book();
    addTearDown(app.dispose);
    app
      ..addTransaction(_expense('me', 29900, spentFor: 'Me', date: day))
      ..addTransaction(_expense('mum', 29900, spentFor: 'Mum', date: day))
      ..addTransaction(_expense('unset', 40000, date: day));
    const meBudget = Budget(
      id: 'b-me',
      workspaceId: 'me',
      title: 'My groceries',
      category: 'Groceries',
      limitPaise: 100000,
      everyone: false,
    );
    const allBudget = Budget(
      id: 'b-all',
      workspaceId: 'me',
      title: 'All groceries',
      category: 'Groceries',
      limitPaise: 100000,
      everyone: true,
    );
    expect(budgetSpent(meBudget, app.transactions, now), 29900);
    expect(budgetNotSetSpent(meBudget, app.transactions, now), 40000);
    expect(budgetSpent(allBudget, app.transactions, now), 99800);
    expect(budgetNotSetSpent(allBudget, app.transactions, now), 0);
  });

  test('Together never stores For names or Me-only budgets', () {
    final app = _book(linked: true);
    addTearDown(app.dispose);
    app.addTransaction(_expense('private-mum', 29900, spentFor: 'Mum'));
    app.setWorkspace('together');
    app.addTransaction(
      _expense(
        'shared-dinner',
        120000,
        space: 'together',
        visibility: Visibility.shared,
        spentFor: 'Me + Anu',
        split: const Split(paidByMe: true),
      ),
    );
    app.saveBudget(
      const Budget(
        id: 'tg-b',
        workspaceId: 'together',
        title: 'Shared',
        limitPaise: 500000,
        everyone: false,
      ),
    );
    final shared = app.ledger.transactionsFor('together').single;
    expect(shared.spentFor, isNull);
    expect(app.budgetsFor('together').single.everyone, isTrue);
    expect(app.hasOtherSpentFor, isFalse);
    final summary = summarize(app.ledger.transactionsFor('me'), DateTime.now());
    expect(summary.expensePaise, 29900);
  });

  testWidgets('EntryForm shows For: Me pill and saves Me without touching it in dark 200%', (
    tester,
  ) async {
    final app = _book();
    addTearDown(app.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _wrapDark(app, const EntryFormScreen(entry: EntryKind.expense)),
    );
    await tester.pumpAndSettle();
    expect(find.text('For: Me'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('5').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save record'));
    await tester.pumpAndSettle();
    expect(app.transactions.single.spentFor, 'Me');
  });

  testWidgets('Spending hides By who until another recipient is used; dark 200%', (
    tester,
  ) async {
    final app = _book();
    addTearDown(app.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);
    app.addTransaction(_expense('me-only', 50000, spentFor: 'Me'));

    await tester.pumpWidget(_wrapDark(app, const ReportsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('By who'), findsNothing);
    expect(tester.takeException(), isNull);

    app.addTransaction(_expense('mum', 29900, spentFor: 'Mum'));
    await tester.pumpAndSettle();
    expect(find.text('By who'), findsOneWidget);
    await tester.ensureVisible(find.text('By who'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('By who'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Mum'));
    await tester.pumpAndSettle();
    expect(find.text('Mum'), findsOneWidget);
    await tester.tap(find.text('Mum'));
    await tester.pumpAndSettle();
    expect(find.text('mum'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('BudgetLine shows Not set separately and BudgetEditor defaults to Me in dark 200%', (
    tester,
  ) async {
    final app = _book();
    addTearDown(app.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);

    const budget = Budget(
      id: 'b-me',
      workspaceId: 'me',
      title: 'My groceries',
      category: 'Groceries',
      limitPaise: 100000,
      everyone: false,
    );
    await tester.pumpWidget(
      _wrapDark(
        app,
        const Scaffold(
          body: BudgetLine(
            budget: budget,
            spent: 29900,
            notSetSpent: 40000,
            hidden: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Not set: ₹400 (not counted)'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_wrapDark(app, const BudgetEditor()));
    await tester.pumpAndSettle();
    expect(find.text('Me'), findsOneWidget);
    expect(find.text('Everyone'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
