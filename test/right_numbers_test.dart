import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/record_form.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/budget_line.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/screens/home/spending_card.dart';
import 'package:finance_app/ui/screens/planner/plan_hub.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  return app;
}

Budget _budget(
  String title,
  int rupees, {
  String? category,
  int months = 1,
  DateTime? from,
  DateTime? to,
}) => Budget(
  id: title,
  workspaceId: 'me',
  title: title,
  limitPaise: rupees * 100,
  category: category,
  periodMonths: months,
  startDate: from,
  endDate: to,
);

void _spend(AppController app, String category, int rupees, DateTime date) =>
    app.addTransaction(
      LedgerTransaction(
        id: '$category-$date',
        workspaceId: 'me',
        title: category,
        date: date,
        kind: TransactionKind.expense,
        category: category,
        accountLabel: 'Cash',
        status: RecordStatus.verified,
        postings: recordPostings(
          TransactionKind.expense,
          rupees * 100,
          from: 'cash',
        ),
      ),
    );

Future<void> _show(WidgetTester tester, AppController app, Widget page) async {
  tester.view.physicalSize = const Size(400, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: page),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> _titles(List<Budget> budgets) => [
  for (final b in budgetsForTotal(budgets)) b.title,
];

void main() {
  setUp(() => kUseGoogleFonts = false);
  final now = DateTime.now();
  final first = DateTime(now.year, now.month);

  test('a budget inside a wider one is not totalled again', () {
    final month = _budget('Month', 30000);
    final food = _budget('Food', 6000, category: 'Groceries');
    final eating = _budget('Eating', 3000, category: 'Dining');
    expect(_titles([food, month, eating]), ['Month']);
    expect(_titles([food, eating]), ['Food', 'Eating']);
    expect(_titles([food, _budget('Less food', 5000, category: 'groceries')]), [
      'Less food',
    ]);
    expect(_titles([month, _budget('Same', 30000)]), ['Month']);
    // Another repeat counts other days.
    expect(_titles([month, _budget('Year', 90000, months: 12)]), [
      'Month',
      'Year',
    ]);
  });

  test('one-time budgets are joined only when the dates are inside', () {
    final trip = _budget(
      'Trip',
      50000,
      from: DateTime(2026, 5),
      to: DateTime(2026, 5, 10),
    );
    Budget fuel(DateTime to) => _budget(
      'Fuel',
      5000,
      category: 'Fuel',
      from: DateTime(2026, 5, 2),
      to: to,
    );
    expect(_titles([trip, fuel(DateTime(2026, 5, 9))]), ['Trip']);
    expect(_titles([trip, fuel(DateTime(2026, 5, 12))]), ['Trip', 'Fuel']);
  });

  test('close starts at nine tenths and over starts past the limit', () {
    expect(budgetStatus(8999, 10000), BudgetStatus.within);
    expect(budgetStatus(9000, 10000), BudgetStatus.close);
    expect(budgetStatus(10000, 10000), BudgetStatus.close);
    expect(budgetStatus(10001, 10000), BudgetStatus.over);
  });

  testWidgets('Budgets and Plan agree', (tester) async {
    final app = _book();
    _spend(app, 'Groceries', 5600, first);
    _spend(app, 'Travel', 10000, first);
    app.saveBudget(_budget('Month', 30000));
    app.saveBudget(_budget('Food', 6000, category: 'Groceries'));
    await _show(tester, app, const BudgetsScreen());

    expect(find.text('₹15,600 of ₹30,000 spent'), findsOneWidget);
    expect(find.text('1 on track, 1 close'), findsOneWidget);
    expect(find.text('93%, close'), findsOneWidget);
    expect(budgetSummary(app, now), 'Food close to the limit');

    _spend(app, 'Groceries', 900, first.add(const Duration(minutes: 1)));
    expect(budgetSummary(app, now), 'Food over the limit');
  });

  testWidgets('Home budget and spending leave out future records', (
    tester,
  ) async {
    final app = _book();
    final future = DateTime(now.year, now.month, now.day + 1);
    _spend(app, 'Groceries', 100, now);
    _spend(app, 'Travel', 500, future);
    app.saveBudget(_budget('Monthly', 1000));
    app.setHomeOrder(['Budgets', 'Spending']);
    await _show(tester, app, HomeScreen(onTab: (_) {}, onAdd: () {}));
    final budget = find.byType(BudgetLine);
    await tester.scrollUntilVisible(
      budget,
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(tester.widget<BudgetLine>(budget).spent, 10000);

    await _show(tester, app, const Scaffold(body: SpendingCard()));
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Travel'), findsNothing);
  });

  testWidgets('Home and Budgets agree on a future month', (tester) async {
    final app = AppController(repo: InMemoryLedger(), profileName: 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'cash',
        name: 'Cash',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'cash',
      ),
    );
    final future = DateTime(now.year, now.month + 1, 1);
    _spend(app, 'Travel', 500, future);
    app.saveBudget(_budget('Monthly', 1000));
    app.setHomeOrder(['Budgets', 'Spending']);
    expect(app.month, future);
    await _show(tester, app, HomeScreen(onTab: (_) {}, onAdd: () {}));
    final budget = find.byType(BudgetLine);
    await tester.scrollUntilVisible(
      budget,
      250,
      scrollable: find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(tester.widget<BudgetLine>(budget).spent, 0);
    await _show(tester, app, const BudgetsScreen());
    expect(tester.widget<BudgetLine>(budget).spent, 0);
    await _show(tester, app, const Scaffold(body: SpendingCard()));
    expect(find.text('Nothing spent yet'), findsOneWidget);
  });

  testWidgets('Home compares the same days of last month', (tester) async {
    final app = _book();
    final before = DateTime(now.year, now.month - 1);
    _spend(app, 'Groceries', 1000, before);
    _spend(app, 'Groceries', 1500, first);
    // Later than today last month, so it says nothing about this month yet.
    final later = DateTime(now.year, now.month - 1, now.day + 1);
    final counts = later.month == before.month;
    if (counts) _spend(app, 'Travel', 9000, later);
    await _show(
      tester,
      app,
      const Scaffold(body: SingleChildScrollView(child: SpendingCard())),
    );
    expect(find.textContaining('+50% vs '), findsOneWidget);
    if (counts && now.day > 1) {
      expect(
        find.textContaining('vs 1–${now.day} ${monthShort(before.month)}'),
        findsOneWidget,
      );
    }
  });

  testWidgets('next payments stop after 30 days', (tester) async {
    final app = _book();
    for (final (id, days, rupees) in [('Rent', 5, 800), ('Later', 60, 9000)]) {
      app.saveItem(
        PlannerItem(
          id: id,
          workspace: 'me',
          type: PlanType.bill,
          title: id,
          account: 'cash',
          amount: rupees * 100,
          date: DateTime(now.year, now.month, now.day + days),
        ),
      );
    }
    await _show(tester, app, const PlannerScreen(PlanType.bill));
    expect(find.text('Next 30 days'), findsOneWidget);
    expect(find.text('1 payment'), findsOneWidget);
    expect(find.text('₹800'), findsWidgets);
    expect(find.text('₹9,800'), findsNothing);
  });
}
