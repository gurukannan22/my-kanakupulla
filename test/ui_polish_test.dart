import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/k_card.dart';
import 'package:finance_app/ui/common/money_label.dart';
import 'package:finance_app/ui/common/record_presentation.dart';
import 'package:finance_app/ui/common/tx_row.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/home/month_card.dart';
import 'package:finance_app/ui/screens/home/net_worth_card.dart';
import 'package:finance_app/ui/screens/home/spending_card.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _category = 'Groceries and household essentials';
const _title = 'Synthetic grocery transaction';

LedgerTransaction _expense(
  String id,
  DateTime date,
  int amount,
  String category, {
  String? refundOf,
  RecordStatus status = RecordStatus.verified,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  date: date,
  title: refundOf == null ? _title : 'Refund of an earlier purchase',
  kind: TransactionKind.expense,
  category: category,
  refundOf: refundOf,
  status: status,
  postings: [Posting('cash', -amount), Posting('expense', amount)],
);

DateTime _dashboardDay(int monthOffset, int day) {
  final today = DateTime.now();
  return DateTime(today.year, today.month + monthOffset, day);
}

AppController _fixture() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  return app;
}

Future<void> _mount(
  WidgetTester tester,
  AppController app,
  Widget child,
) async {
  kUseGoogleFonts = false;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _scrollable => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 130, scrollable: _scrollable.last);
  }
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('secondary text has readable contrast against the card and canvas', () {
    double contrast(Color background, Color foreground) {
      final a = background.computeLuminance() + .05;
      final b = foreground.computeLuminance() + .05;
      return a > b ? a / b : b / a;
    }

    for (final background in [K.surface, K.canvas]) {
      for (final text in [K.small.color!, K.label.color!, K.eyebrow.color!]) {
        expect(contrast(background, text), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets('statement preview identifies its target account at large text', (
    tester,
  ) async {
    final app = _fixture();
    await _mount(
      tester,
      app,
      ImportReview(
        loadStatement: () async => PickedStatement(
          source: 'synthetic-november-2026-household-statement.csv',
          lines: [StatementLine('row', _dashboardDay(0, 10), _title, -2200)],
        ),
      ),
    );
    await _tap(tester, find.text('Choose statement'));
    final target = find.textContaining('Account: Cash');
    await tester.scrollUntilVisible(target, 125, scrollable: _scrollable.first);
    expect(target, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'compact spending card shows net spending and masks it in semantics',
    (tester) async {
      final app = _fixture();
      final sem = tester.ensureSemantics();
      try {
        app.addTransaction(
          _expense('prior', _dashboardDay(-1, 1), 100000, 'Travel'),
        );
        app.addTransaction(
          _expense('current', _dashboardDay(0, 1), 100000, _category),
        );
        app.addTransaction(
          _expense(
            'refund',
            _dashboardDay(0, 1),
            -60000,
            'Travel',
            refundOf: 'prior',
          ),
        );
        await _mount(
          tester,
          app,
          const SingleChildScrollView(child: SpendingCard()),
        );

        expect(
          find.textContaining('₹400 this month · −60% vs '),
          findsOneWidget,
        );
        expect(find.text(_category), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(tester.takeException(), isNull);

        app.toggleBalance();
        await tester.pumpAndSettle();
        expect(find.textContaining('₹ ••••'), findsWidgets);
        expect(
          find.bySemanticsLabel(RegExp(r'₹(400|1,000|1000)')),
          findsNothing,
        );
        expect(find.textContaining(' vs '), findsNothing);
      } finally {
        sem.dispose();
      }
    },
  );

  testWidgets('Balance Trend splits net worth into what you have and owe', (
    tester,
  ) async {
    final app = _fixture();
    final base = app.accounts.map((a) => netWorth([a], app.transactions));
    final have0 = base.where((b) => b > 0).fold<int>(0, (s, b) => s + b);
    final owe0 = base.where((b) => b < 0).fold<int>(0, (s, b) => s - b);
    app.addAccount(
      const LedgerAccount(
        id: 'fd',
        name: 'FD',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'fd',
        openingPaise: 27425900,
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'gold',
        name: 'Gold loan',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'loan',
        openingPaise: -25000000,
      ),
    );
    await _mount(
      tester,
      app,
      const SingleChildScrollView(child: NetWorthCard()),
    );
    expect(find.text('You have'), findsOneWidget);
    expect(find.text(money(have0 + 27425900)), findsOneWidget);
    expect(find.text('You owe'), findsOneWidget);
    expect(find.text(money(owe0 + 25000000)), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('a small change stays a gentle slope in the balance trend', () {
    final small = trendHeights([-497829300, -497829300, -497874300]);
    expect(small.first - small.last, lessThan(0.01));
    final large = trendHeights([0, 100000]);
    expect(large.last - large.first, closeTo(0.7, 0.0001));
    expect(trendHeights([0, 0]), [0.5, 0.5]);
  });

  testWidgets('a small fall in net worth is not shown as a rise', (
    tester,
  ) async {
    final app = _fixture();
    app.addAccount(
      const LedgerAccount(
        id: 'loan',
        name: 'Loan',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'loan',
        openingPaise: -50000000,
      ),
    );
    app.addTransaction(_expense('tea', _dashboardDay(0, 1), 45000, _category));
    await _mount(
      tester,
      app,
      const SingleChildScrollView(child: NetWorthCard()),
    );
    expect(find.text('Down under 1% this month'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home chart puts linked refunds in the edited category', (
    tester,
  ) async {
    final app = _fixture();
    final original = _expense(
      'purchase',
      _dashboardDay(0, 9),
      60000,
      'Shopping',
    );
    app.addTransaction(original);
    app.addTransaction(
      _expense(
        'refund',
        _dashboardDay(0, 10),
        -30000,
        'Shopping',
        refundOf: original.id,
      ),
    );
    app.addTransaction(
      _expense('other', _dashboardDay(0, 11), 15000, 'Travel'),
    );
    await _mount(
      tester,
      app,
      const SingleChildScrollView(child: SpendingCard()),
    );

    app.revise(original, original.revised(category: 'Groceries'));
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('67%'), findsOneWidget);
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('₹450 this month'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a refund-only month is not shown as an empty chart', (
    tester,
  ) async {
    final app = _fixture();
    app.addTransaction(
      _expense('prior', _dashboardDay(-1, 10), 100000, 'Travel'),
    );
    app.addTransaction(
      _expense(
        'refund',
        _dashboardDay(0, 12),
        -60000,
        'Travel',
        refundOf: 'prior',
      ),
    );
    await _mount(
      tester,
      app,
      const SingleChildScrollView(child: SpendingCard()),
    );
    expect(find.textContaining('−₹600 this month'), findsOneWidget);
    expect(find.text('Refunds exceeded spending this month.'), findsOneWidget);
  });

  testWidgets('a refund is a credit, not a second debit in Activity', (
    tester,
  ) async {
    final app = _fixture();
    app.addTransaction(
      _expense('prior', DateTime(2026, 10, 10), 100000, 'Travel'),
    );
    app.addTransaction(
      _expense(
        'refund',
        DateTime(2026, 11, 12),
        -60000,
        'Travel',
        refundOf: 'prior',
      ),
    );
    await _mount(tester, app, const TransactionsScreen());
    // The month's total says it, and the record has an incoming arrow.
    expect(find.text('+₹600'), findsOneWidget);
    expect(
      find.descendant(of: find.byType(TxRow), matching: find.text('₹600')),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.south_west_rounded), findsWidgets);
    expect(find.text('Cash · Refund'), findsOneWidget);
    expect(find.text('−₹600'), findsNothing);
  });

  testWidgets(
    'activity search and review filter are easy to clear independently',
    (tester) async {
      final app = _fixture();
      app.addTransaction(
        _expense(
          'one',
          DateTime(2026, 11, 10),
          2200,
          'Groceries',
          status: RecordStatus.needsReview,
        ),
      );
      await _mount(tester, app, const TransactionsScreen());

      final search = find.byType(TextField);
      await tester.scrollUntilVisible(
        search,
        130,
        scrollable: _scrollable.first,
      );
      await tester.enterText(search, 'not a match');
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Clear search'));
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);

      await _tap(tester, find.byTooltip('Filters'));
      await _tap(tester, find.text('Needs review only'));
      await _tap(tester, find.text('Apply filters'));
      final remove = find.byTooltip('Remove needs review filter');
      await _tap(tester, remove);
      expect(remove, findsNothing);
      await tester.scrollUntilVisible(
        find.byTooltip('Filters'),
        -110,
        scrollable: _scrollable.first,
      );
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'records screen groups by day, counts filters, resets filters, and selects all',
    (tester) async {
      final app = _fixture();
      final today = DateUtils.dateOnly(DateTime.now());
      final yesterday = today.subtract(const Duration(days: 1));
      app.addTransaction(_expense('t1', today, 1500, 'Coffee'));
      app.addTransaction(_expense('t2', today, 2500, 'Snacks'));
      app.addTransaction(_expense('y1', yesterday, 4000, 'Fuel'));
      await _mount(tester, app, const TransactionsScreen());

      expect(find.textContaining('Today ·'), findsOneWidget);
      expect(find.textContaining('3 records'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('Yesterday ·'),
        150,
        scrollable: _scrollable.first,
      );
      expect(find.textContaining('Yesterday ·'), findsOneWidget);
      await tester.fling(_scrollable.first, const Offset(0, 2000), 4000);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Filters').hitTestable(), findsOneWidget);

      await _tap(tester, find.byTooltip('Filters'));
      await _tap(tester, find.text('Expense').last);
      await _tap(tester, find.text('Apply filters'));
      expect(find.byTooltip('Filters, 1 on'), findsOneWidget);
      expect(find.byTooltip('Remove type filter'), findsOneWidget);

      await _tap(tester, find.byTooltip('Filters, 1 on'));
      await _tap(tester, find.text('Reset'));
      await _tap(tester, find.text('Apply filters'));
      expect(find.byTooltip('Filters'), findsOneWidget);
      expect(find.byTooltip('Remove type filter'), findsNothing);

      await _tap(tester, find.byTooltip('Select records'));
      expect(find.text('0 of 3 selected'), findsOneWidget);
      await _tap(tester, find.text('Select all'));
      expect(find.text('3 of 3 selected'), findsOneWidget);
      expect(find.text('Categorize (3)'), findsOneWidget);
      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('0 of 3 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Exit selection'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'home screen shows everyday total, quick actions, unframed cash flow card, and budgets empty action',
    (tester) async {
      final app = _fixture()
        ..addTransaction(
          _expense('home-spent', DateTime.now(), 5500, _category),
        );
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: HomeScreen(onTab: (_) {}, onAdd: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('My accounts'), findsOneWidget);
      expect(find.text('Bank and cash'), findsOneWidget);
      expect(find.text('Shortcuts'), findsOneWidget);
      for (final shortcut in [
        'Budgets',
        'Goals',
        'Subscriptions',
        'Payments',
        'Debts',
        'Lists',
        'Statistics',
        'Import',
      ]) {
        // Budgets and Goals are also sections further down.
        expect(find.text(shortcut), findsWidgets);
      }
      for (final action in ['Add budget', 'Create goal']) {
        await tester.scrollUntilVisible(
          find.text(action),
          200,
          scrollable: _scrollable.first,
        );
      }

      await tester.scrollUntilVisible(
        find.text('Cash flow'),
        200,
        scrollable: _scrollable.first,
      );
      final monthCard = find.byType(MonthCard);
      expect(monthCard, findsOneWidget);
      expect(
        find.descendant(of: monthCard, matching: find.byType(KCard)),
        findsNothing,
      );

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Home replaces left with a private balance check at large text', (
    tester,
  ) async {
    final app = _fixture();
    await _mount(tester, app, HomeScreen(onTab: (_) {}, onAdd: () {}));
    expect(find.byType(MonthCard), findsNothing);
    final cash = app.accounts.single;
    app.addTransaction(
      _expense('home-cash-spent', DateTime.now(), 5500, _category),
    );
    await tester.pumpAndSettle();
    final line = find.textContaining(
      'Spent ₹55 · Debt paid ₹0 · Invested ₹0 · Saved ₹0',
    );
    await tester.scrollUntilVisible(line, 200, scrollable: _scrollable.first);
    expect(find.textContaining('Left −₹55'), findsOneWidget);

    expect(
      app.saveBalanceCheck(cash, expectedBalance: -5500, targetPaise: 0),
      isTrue,
    );
    await tester.pumpAndSettle();
    expect(line, findsOneWidget);
    expect(find.textContaining('Left −₹55'), findsNothing);
    final check = find.text("Check cash balance to see what's left");
    await tester.scrollUntilVisible(check, -200, scrollable: _scrollable.first);
    expect(check, findsOneWidget);
    expect(tester.takeException(), isNull);

    app.toggleBalance();
    await tester.pumpAndSettle();
    expect(find.byType(MonthCard), findsNothing);
    expect(check, findsNothing);
    app.toggleBalance();
    app.setOnlineTogetherLinked(linked: true);
    app.setWorkspace('together');
    await tester.pumpAndSettle();
    expect(check, findsNothing);
  });

  testWidgets('home Loans section stays visible and lists any non-card debt', (
    tester,
  ) async {
    final app = _fixture();
    kUseGoogleFonts = false;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 2400);
    addTearDown(tester.view.reset);

    Future<void> pump() async {
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: HomeScreen(onTab: (_) {}, onAdd: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    // Nothing owed yet: the shown section offers to add a loan.
    await pump();
    expect(find.text('Add a loan'), findsOneWidget);
    expect(find.text('Nothing owed'), findsOneWidget);

    // A liability saved under another type still counts as a loan.
    app.addAccount(
      const LedgerAccount(
        id: 'home-loan',
        name: 'Home loan',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'bank',
        openingPaise: -2500000,
      ),
    );
    await pump();
    expect(find.text('Add a loan'), findsNothing);
    expect(find.text('Home loan'), findsOneWidget);

    // A typed loan shows its type; a gold pledge shows with its renewal.
    app.addAccount(
      const LedgerAccount(
        id: 'car-loan',
        name: 'Car EMI',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'loan',
        openingPaise: -800000,
        bankDetails: BankDetails(
          bankName: 'HDFC Bank',
          accountType: 'Car loan',
        ),
      ),
    );
    final now = DateTime.now();
    expect(
      app.createGoldLoan(
        GoldLoan(
          id: 'pledge',
          borrower: 'Me',
          lender: 'Muthoot Finance',
          pieces: const [(name: 'Chain', mg: 14500)],
          opening: 5000000,
          unpaid: 0,
          terms: [
            PledgeTerms(
              now.subtract(const Duration(days: 10)),
              1200,
              now.add(const Duration(days: 20)),
              now.add(const Duration(days: 20)),
            ),
          ],
        ),
      ),
      isTrue,
    );
    await pump();
    expect(find.text('Car EMI'), findsOneWidget);
    expect(find.text('Car loan'), findsOneWidget);
    expect(find.textContaining('Muthoot Finance · Renews'), findsOneWidget);

    app.setHidden('Loans', true);
    await pump();
    expect(find.text('Home loan'), findsNothing);
  });

  testWidgets(
    'home credit card tile with nothing owed draws no usage line and dues show a pill',
    (tester) async {
      final app = _fixture();
      final today = DateTime.now();
      app.addAccount(
        const LedgerAccount(
          id: 'card-clear',
          name: 'Amazon Pay',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
          cardDetails: CardDetails(
            providerBank: 'ICICI Bank',
            coBrand: 'Amazon Pay',
            network: 'Visa',
            lastFour: '1111',
            limitPaise: 1000000,
          ),
        ),
      );
      app.addAccount(
        LedgerAccount(
          id: 'card-due',
          name: 'Coral',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
          openingPaise: -100000,
          cardDetails: CardDetails(
            providerBank: 'ICICI Bank',
            network: 'RuPay',
            lastFour: '2222',
            limitPaise: 1000000,
            paymentDue: DateTime(today.year, today.month, today.day + 3),
          ),
        ),
      );
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: HomeScreen(onTab: (_) {}, onAdd: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only the card that owes money draws a meter.
      expect(find.bySemanticsLabel(RegExp('limit used')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^Amazon Pay.*limit used')),
        findsNothing,
      );
      expect(find.text('Due in 3d'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'home credit card tiles show utilisation bar when limit is set and hide it when masked',
    (tester) async {
      final app = _fixture();
      app.addAccount(
        const LedgerAccount(
          id: 'card-limit',
          name: 'Tata Neu Plus',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
          openingPaise: -250000,
          cardDetails: CardDetails(
            providerBank: 'HDFC Bank',
            coBrand: 'Tata Neu',
            network: 'RuPay',
            lastFour: '9012',
            limitPaise: 1000000,
          ),
        ),
      );
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: HomeScreen(onTab: (_) {}, onAdd: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final used = find.bySemanticsLabel(RegExp('25% of limit used'));
      expect(used, findsOneWidget);
      final bar = find.byWidgetPredicate(
        (w) => w is FractionallySizedBox && w.widthFactor != null,
      );
      expect(bar, findsOneWidget);
      expect(
        tester.widget<FractionallySizedBox>(bar).widthFactor,
        closeTo(.25, .001),
      );

      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('limit used')), findsNothing);
      expect(bar, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'upcoming planned payments on Home share right edge, show routes, and stack cleanly at 200% text',
    (tester) async {
      final app = _fixture();
      final today = DateUtils.dateOnly(DateTime.now());
      app.addAccount(
        const LedgerAccount(
          id: 'hdfc',
          name: 'HDFC Savings',
          kind: AccountKind.asset,
          ownerId: 'me',
        ),
      );
      app.addAccount(
        const LedgerAccount(
          id: 'rd-goal',
          name: 'House RD',
          kind: AccountKind.asset,
          ownerId: 'me',
        ),
      );
      app.saveItem(
        PlannerItem(
          id: 'bill-overdue',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Broadband fiber bill',
          amount: 118000,
          date: today.subtract(const Duration(days: 2)),
          note: 'Utilities',
          account: 'hdfc',
          interval: 1,
        ),
      );
      app.saveItem(
        PlannerItem(
          id: 'bill-transfer',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Monthly savings sweep',
          amount: 500000,
          date: today,
          account: 'hdfc',
          destinationAccount: 'rd-goal',
          interval: 1,
        ),
      );
      app.saveItem(
        PlannerItem(
          id: 'bill-variable',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Electricity',
          amount: 240000,
          date: today.add(const Duration(days: 5)),
          note: 'Utilities',
          account: 'cash',
          payment: const PlannedPayment(variableAmount: true),
        ),
      );

      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: HomeScreen(onTab: (_) {}, onAdd: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Coming up'),
        220,
        scrollable: _scrollable.first,
      );
      await tester.scrollUntilVisible(
        find.text('Electricity'),
        180,
        scrollable: _scrollable.first,
      );

      expect(find.text('HDFC Savings · Monthly · Utilities'), findsOneWidget);
      expect(find.text('HDFC Savings → House RD · Monthly'), findsOneWidget);
      expect(find.text('₹1,180'), findsOneWidget);
      expect(find.text('₹5,000'), findsOneWidget);
      expect(find.text('Est. ₹2,400'), findsOneWidget);
      expect(find.text('2 days late'), findsOneWidget);
      expect(find.text('Due today'), findsOneWidget);

      final billRight = tester.getTopRight(find.text('₹1,180')).dx;
      final transferRight = tester.getTopRight(find.text('₹5,000')).dx;
      final estRight = tester.getTopRight(find.text('Est. ₹2,400')).dx;
      expect(transferRight, closeTo(billRight, 0.5));
      expect(estRight, closeTo(billRight, 0.5));

      final dueRight = tester.getTopRight(find.text('Due today')).dx;
      expect(dueRight, closeTo(billRight, 0.5));
      expect(tester.takeException(), isNull);

      // Verify compact 320px width at 200% text scale stacks without overflow.
      await _mount(tester, app, HomeScreen(onTab: (_) {}, onAdd: () {}));
      await tester.scrollUntilVisible(
        find.text('Broadband fiber bill'),
        220,
        scrollable: _scrollable.first,
      );
      expect(find.text('₹1,180'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'records colour money in green, money out plain and transfers blue',
    (tester) async {
      final app = _fixture();
      final today = DateUtils.dateOnly(DateTime.now());
      app.addAccount(
        const LedgerAccount(
          id: 'bank',
          name: 'Bank',
          kind: AccountKind.asset,
          ownerId: 'me',
        ),
      );
      final income = LedgerTransaction(
        id: 'inc-1',
        workspaceId: 'me',
        title: 'Salary',
        date: today,
        kind: TransactionKind.income,
        category: 'Salary',
        postings: [
          const Posting('bank', 50000),
          const Posting('income', -50000),
        ],
      );
      final expense = _expense('exp-1', today, 20000, 'Groceries');
      final refund = LedgerTransaction(
        id: 'ref-1',
        workspaceId: 'me',
        title: 'Refund',
        date: today,
        kind: TransactionKind.expense,
        category: 'Groceries',
        refundOf: 'exp-1',
        postings: [
          const Posting('cash', 10000),
          const Posting('expense', -10000),
        ],
      );
      final transfer = LedgerTransaction(
        id: 'trf-1',
        workspaceId: 'me',
        title: 'Transfer',
        date: today,
        kind: TransactionKind.transfer,
        postings: [const Posting('bank', -15000), const Posting('cash', 15000)],
      );
      final posAdj = LedgerTransaction(
        id: 'adj-pos',
        workspaceId: 'me',
        title: 'Opening',
        date: today,
        kind: TransactionKind.transfer,
        postings: [const Posting('bank', 5000), const Posting('equity', -5000)],
      );
      final negAdj = LedgerTransaction(
        id: 'adj-neg',
        workspaceId: 'me',
        title: 'Correction',
        date: today,
        kind: TransactionKind.transfer,
        postings: [const Posting('bank', -3000), const Posting('equity', 3000)],
      );

      for (final t in [income, expense, refund, transfer, posAdj, negAdj]) {
        app.addTransaction(t);
      }

      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: const Scaffold(body: TransactionsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(recordAmountColor(income), K.positive);
      expect(recordAmountColor(refund), K.positive);
      expect(recordAmountColor(posAdj), K.positive);
      expect(recordAmountColor(expense), K.text);
      expect(recordAmountColor(negAdj), K.text);
      expect(recordAmountColor(transfer), K.transfer);

      Color amountColorFor(String text) {
        final label = find.descendant(
          of: find.byType(TxRow),
          matching: find.byWidgetPredicate(
            (w) =>
                w is MoneyLabel &&
                (w.amount == text || w.semanticsLabel == text),
          ),
        );
        return tester
            .widget<Text>(
              find.descendant(of: label.first, matching: find.byType(Text)),
            )
            .style!
            .color!;
      }

      expect(amountColorFor(signedAmount(income)), K.positive);
      expect(amountColorFor(signedAmount(expense)), K.text);
      expect(amountColorFor(signedAmount(refund)), K.positive);
      expect(amountColorFor(signedAmount(transfer)), K.transfer);
      expect(amountColorFor(signedAmount(posAdj)), K.positive);
      expect(amountColorFor(signedAmount(negAdj)), K.text);

      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(amountColorFor('₹ ••••'), K.muted);
    },
  );
}
