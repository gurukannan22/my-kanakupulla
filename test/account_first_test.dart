import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/common/chosen_account.dart';
import 'package:finance_app/ui/common/page_tint.dart';
import 'package:finance_app/ui/common/segmented.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/transactions/record_period.dart';
import 'package:finance_app/ui/screens/transactions/records_header.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction _record(
  String id,
  String title,
  String account,
  int paise,
  DateTime date, {
  TransactionKind kind = TransactionKind.expense,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: title,
  kind: kind,
  date: date,
  category: 'Groceries',
  accountLabel: account,
  status: RecordStatus.verified,
  postings: [
    Posting(account, kind == TransactionKind.income ? paise : -paise),
    Posting(kind.name, kind == TransactionKind.income ? -paise : paise),
  ],
);

AppController _book() {
  final app = AppController(
    repo: InMemoryLedger(),
    profileName: 'Test',
    local: true,
  );
  addTearDown(app.dispose);
  for (final (id, name) in [('one', 'First Bank'), ('two', 'Second Bank')]) {
    app.addAccount(
      LedgerAccount(id: id, name: name, kind: AccountKind.asset, ownerId: 'me'),
    );
  }
  final now = DateTime.now();
  app
    ..addTransaction(_record('a', 'Vegetables', 'one', 25000, now))
    ..addTransaction(_record('b', 'Petrol', 'two', 90000, now));
  return app;
}

Future<void> _open(WidgetTester tester, AppController app) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(FinanceApp(controller: app));
  await tester.pumpAndSettle();
}

void main() {
  test('a month period opens on the latest month with records', () {
    final today = DateTime(2026, 12, 24);
    RecordPeriod latest(List<DateTime> dates) => RecordPeriod.latest([
      for (final (i, d) in dates.indexed) _record('$i', 'x', 'one', 100, d),
    ], today);
    expect(latest([]).month, DateTime(2026, 12));
    expect(
      latest([DateTime(2026, 9, 3), DateTime(2026, 10, 2)]).month,
      DateTime(2026, 10),
    );
    // A record dated ahead does not hide the past.
    expect(
      latest([DateTime(2027, 2, 3), DateTime(2026, 10, 2)]).month,
      DateTime(2026, 10),
    );

    final october = RecordPeriod.month(DateTime(2026, 10));
    expect(october.includes(DateTime(2026, 10, 31), today), isTrue);
    expect(october.includes(DateTime(2026, 11), today), isFalse);
    expect(october.title(today), 'October');
    expect(RecordPeriod.month(DateTime(2025, 3)).title(today), 'March 2025');
    const week = RecordPeriod.preset(AccountRecordRange.week);
    expect(week.title(today), 'Last 7 days');
    expect(week.includes(DateTime(2026, 12, 1), today), isFalse);
  });

  test('period totals keep spending and income apart', () {
    final day = DateTime(2026, 12, 2);
    final totals = recordTotals([
      _record('a', 'Shop', 'one', 25000, day),
      _record('b', 'Bus', 'one', 5000, day),
      _record('c', 'Pay', 'one', 900000, day, kind: TransactionKind.income),
    ]);
    expect(totals, (spent: 30000, received: 900000));
  });

  test('white text reads on every page colour, and links read in dark', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    for (final color in [
      PageTint.slate,
      PageTint.together,
      Colors.amber,
      Colors.lime,
      Colors.pink,
      Colors.lightBlue,
    ]) {
      expect(contrast(deepTint(color), Colors.white), greaterThan(4.5));
      expect(
        contrast(paleTint(deepTint(color)), const Color(0xff0f151c)),
        greaterThan(4.5),
      );
    }
  });

  testWidgets('choosing an account colours Home and narrows Records', (
    tester,
  ) async {
    final app = _book();
    await _open(tester, app);
    Color tint() => PageTint.of(tester.element(find.byType(AccountPills)));
    final pill = find.descendant(
      of: find.byType(AccountPills),
      matching: find.text('First Bank'),
    );
    expect(tint(), PageTint.slate);

    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(tint(), deepTint(accountPageColor(app, app.accounts.first)));
    expect(find.text('Current balance'), findsOneWidget);
    expect(find.text('Vegetables'), findsOneWidget);
    expect(find.text('Petrol'), findsNothing);

    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    expect(find.text('Vegetables').hitTestable(), findsOneWidget);
    expect(find.text('Petrol').hitTestable(), findsNothing);

    // Back goes to Home first, then to all accounts.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Current balance').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tint(), PageTint.slate);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Back leaves choosing records before it leaves Records', (
    tester,
  ) async {
    await _open(tester, _book());
    await tester.tap(find.byType(NavigationDestination).at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select records').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Select all').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Select all').hitTestable(), findsNothing);
    expect(find.text('Vegetables').hitTestable(), findsOneWidget);
  });

  testWidgets('Home with no accounts offers to add the first one', (
    tester,
  ) async {
    final app = AppController(
      repo: InMemoryLedger(),
      profileName: 'Test',
      local: true,
    );
    addTearDown(app.dispose);
    await _open(tester, app);
    await tester.tap(find.text('Add account').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(AddAccountScreen), findsOneWidget);
  });

  testWidgets('a tab name never breaks at large text', (tester) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: tintedTheme(Brightness.light, PageTint.slate),
        home: Scaffold(
          body: Segmented<int>(
            value: 0,
            options: const {
              0: 'Monthly',
              1: 'Quarterly',
              2: 'Yearly',
              3: 'One-time',
            },
            onChanged: (_) {},
          ),
        ),
      ),
    );
    final heights = {
      for (final name in ['Monthly', 'Quarterly', 'Yearly', 'One-time'])
        tester.getSize(find.text(name)).height,
    };
    expect(heights, hasLength(1), reason: 'every name is on one line');
    expect(tester.takeException(), isNull);
  });
}
