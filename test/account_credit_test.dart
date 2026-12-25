import 'package:finance_app/domain/term_deposit.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/account_tile_color.dart';
import 'package:finance_app/ui/common/bank_logo.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/card_brand.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/finance_app/finance_app.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const sampleCard = LedgerAccount(
  id: 'card-sample',
  name: 'Test card',
  kind: AccountKind.liability,
  ownerId: 'me',
  icon: 'card',
  openingPaise: -51500,
  cardDetails: CardDetails(
    limitPaise: 12000000,
    lowAvailablePaise: 11950000,
    showAvailableFirst: true,
  ),
);
Finder get _vertical => find
    .byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    )
    .first;
const limitKey = ValueKey('credit-limit');
const thresholdKey = ValueKey('low-available-credit');

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> show(WidgetTester tester, AppController app, Widget page) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(760, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(app.dispose);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: page),
    ),
  );
  await tester.pumpAndSettle();
}

LedgerTransaction expense(String id, DateTime date) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  kind: TransactionKind.expense,
  date: date,
  postings: const [Posting('card-sample', -100), Posting('expense', 100)],
);

void main() {
  testWidgets('card balances and last payment agree through today', (
    tester,
  ) async {
    final now = DateTime.now();
    final app = decodeBook(null, 'Fixture');
    const card = LedgerAccount(
      id: 'dated-card',
      name: 'Dated card fixture',
      kind: AccountKind.liability,
      ownerId: 'me',
      icon: 'card',
      openingPaise: -300000,
      cardDetails: CardDetails(
        limitPaise: 1000000,
        lowAvailablePaise: 725000,
        showAvailableFirst: true,
      ),
    );
    app
      ..addAccount(card)
      ..addAccount(
        const LedgerAccount(
          id: 'dated-bank',
          name: 'Bank fixture',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'bank',
        ),
      );
    void pay(String id, int amount, DateTime date) {
      app.addTransaction(
        LedgerTransaction(
          id: id,
          workspaceId: 'me',
          title: id,
          kind: TransactionKind.transfer,
          date: date,
          postings: [Posting('dated-bank', -amount), Posting(card.id, amount)],
        ),
      );
    }

    pay(
      'Tomorrow’s payment',
      150000,
      DateTime(now.year, now.month, now.day + 1),
    );

    await show(
      tester,
      app,
      const AccountDetailScreen(accountId: 'dated-card', workspaceId: 'me'),
    );
    tester.view.physicalSize = const Size(320, 840);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();

    final scroll = find.byType(Scrollable).first;
    Future<void> see(String label, [double delta = 140]) async {
      final text = find.text(label);
      await tester.scrollUntilVisible(text, delta, scrollable: scroll);
      expect(text, findsOneWidget);
    }

    expect(find.text('₹7,000.00'), findsOneWidget);
    await see('30.0% used');
    await see('₹3,000.00');
    await see('Low available credit');
    await see('No bank-to-card payments recorded yet.');
    expect(accountBalance(card, app.transactions), -150000);

    pay(
      'Payment dated today',
      50000,
      DateTime(now.year, now.month, now.day, 23, 59, 59),
    );
    await tester.pumpAndSettle();
    await see('₹500.00', -140);
    await see('₹7,500.00', -140);
    expect(find.text('Low available credit'), findsNothing);
    await see('25.0% used');
    expect(accountBalance(card, app.transactions), -100000);

    app.toggleBalance();
    await tester.pumpAndSettle();
    await see('Last bill paid', -140);
    expect(find.text('₹7,500.00'), findsNothing);
    expect(find.text('25.0% used'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test(
    'archiving preserves history and prevents stale automatic bill posts',
    () {
      final previous = DateTime.now().subtract(const Duration(days: 1));
      final book = AppController(repo: DemoRepository(), local: true)
        ..addAccount(sampleCard)
        ..addTransaction(expense('original entry', previous));
      final bill = PlannerItem(
        id: 'archive-bill',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Scheduled payment',
        date: previous,
        amount: 200,
        autoPost: true,
        account: sampleCard.id,
      );
      book.saveItem(bill);
      book.editAccount(
        sampleCard,
        sampleCard.name,
        sampleCard.openingPaise,
        archived: true,
      );
      final archived = book.accounts.singleWhere((a) => a.id == sampleCard.id);
      expect(archived.archived, isTrue);
      expect(book.activeAccounts.any((a) => a.id == archived.id), isFalse);
      expect(accountBalance(archived, book.transactions), -51600);
      final count = book.transactions.length;
      book.recordDueBills(DateTime.now());
      expect(book.transactions.length, count);
      expect(book.items.singleWhere((i) => i.id == bill.id).done, isFalse);
      final restored = decodeBook(encodeBook(book), 'test');
      expect(
        restored.accounts.singleWhere((a) => a.id == archived.id).archived,
        isTrue,
      );
      expect(restored.activeAccounts.any((a) => a.id == archived.id), isFalse);
      book.editAccount(
        archived,
        archived.name,
        archived.openingPaise,
        archived: false,
      );
      expect(book.activeAccounts.any((a) => a.id == archived.id), isTrue);
      book.recordDueBills(DateTime.now());
      expect(book.transactions.length, count + 1);
      book.dispose();
      restored.dispose();
    },
  );

  testWidgets('Accounts lists banks, cards, investments and loans apart', (
    tester,
  ) async {
    final app = AppController(repo: DemoRepository(), local: true)
      ..addAccount(sampleCard)
      ..addAccount(
        const LedgerAccount(
          id: 'acct-loan',
          name: 'Car loan',
          ownerId: 'me',
          kind: AccountKind.liability,
          icon: 'loan',
          openingPaise: -500000,
        ),
      )
      ..addAccount(
        const LedgerAccount(
          id: 'acct-fund',
          name: 'Index fund',
          ownerId: 'me',
          kind: AccountKind.asset,
          icon: 'invest',
          openingPaise: 200000,
        ),
      );
    await show(tester, app, const AccountsScreen());
    final headings = ['Credit cards', 'Investments', 'Loans'];
    for (final heading in headings) {
      expect(find.text(heading), findsWidgets);
    }
    final tops = [
      for (final h in headings) tester.getTopLeft(find.text(h).first).dy,
    ];
    expect(tops, orderedEquals([...tops]..sort()));
    // Each row sits under its own heading.
    expect(tester.getTopLeft(find.text('Car loan')).dy, greaterThan(tops.last));
    expect(find.text('Owed ₹5,000'), findsOneWidget);
  });

  testWidgets(
    'Home, Accounts and Investments include the same archived balance',
    (tester) async {
      final app = decodeBook(null, 'Fixture')
        ..addAccount(
          const LedgerAccount(
            id: 'matured-fd',
            name: 'Matured deposit',
            ownerId: 'me',
            kind: AccountKind.asset,
            icon: 'fd',
            openingPaise: 5200000,
          ),
          depositTerms: DepositTerms(maturity: DateTime(2020)),
        )
        ..addAccount(
          const LedgerAccount(
            id: 'archived-fund',
            name: 'Archived fund',
            ownerId: 'me',
            kind: AccountKind.asset,
            icon: 'invest',
            archived: true,
            openingPaise: 800000,
          ),
        );
      final held = netWorth(app.accounts, app.transactions);
      await show(tester, app, const AccountsScreen());
      expect(find.text('Investments'), findsOneWidget);
      expect(find.text('Matured deposit'), findsNothing);
      expect(find.text('₹60,000'), findsOneWidget);
      await tap(tester, find.text('Investments'));
      expect(find.text('₹60,000'), findsWidgets);
      expect(find.text('Matured'), findsOneWidget);
      await tap(tester, find.text('Matured'));
      expect(find.text('Matured deposit'), findsOneWidget);
      expect(find.text('Update value'), findsNothing);
      expect(netWorth(app.accounts, app.transactions), held);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: HomeScreen(onTab: (_) {}, onAdd: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final homeTotal = find.text('Worth ₹60,000');
      await tester.scrollUntilVisible(homeTotal, 140, scrollable: _vertical);
      expect(homeTotal, findsOneWidget);
    },
  );

  testWidgets('archived card opens from Accounts without losing its balance', (
    tester,
  ) async {
    final app = AppController(repo: DemoRepository(), local: true)
      ..addAccount(sampleCard);
    app.editAccount(
      sampleCard,
      sampleCard.name,
      sampleCard.openingPaise,
      archived: true,
    );
    await show(tester, app, const AccountsScreen());
    expect(find.text('Archived'), findsOneWidget);
    await tap(tester, find.text(sampleCard.name));
    expect(find.text('Available credit (est.)'), findsOneWidget);
    expect(find.text('₹515.00'), findsOneWidget);
  });

  test(
    'available credit is a paise estimate and does not hide over-limit debt',
    () {
      const card = CardDetails(
        limitPaise: 12000000,
        lowAvailablePaise: 11948500,
      );
      expect(card.owedPaise(-51500), 51500);
      expect(card.availablePaise(-51500), 11948500);
      expect(card.isLowAvailable(-51500), isTrue);
      expect(card.availablePaise(-13000000), 0);
      expect(card.owedPaise(-13000000), 13000000);
      expect(card.owedPaise(200), 0);
      expect(card.availablePaise(200), 12000000);
      expect(const CardDetails().availablePaise(-51500), isNull);
    },
  );

  test(
    'range boundaries use inclusive local days and clamp leap-day dates',
    () {
      final now = DateTime(2024, 8, 31, 21);
      expect(
        AccountRecordRange.week.includes(DateTime(2024, 8, 25), now),
        isTrue,
      );
      expect(
        AccountRecordRange.week.includes(DateTime(2024, 8, 24, 23, 59), now),
        isFalse,
      );
      expect(
        AccountRecordRange.month.includes(DateTime(2024, 8, 2), now),
        isTrue,
      );
      expect(
        AccountRecordRange.month.includes(DateTime(2024, 8, 1), now),
        isFalse,
      );
      expect(
        AccountRecordRange.quarter.includes(DateTime(2024, 6, 9), now),
        isTrue,
      );
      expect(
        AccountRecordRange.quarter.includes(DateTime(2024, 6, 8), now),
        isFalse,
      );
      expect(
        AccountRecordRange.halfYear.includes(DateTime(2024, 2, 29), now),
        isTrue,
      );
      expect(
        AccountRecordRange.halfYear.includes(DateTime(2024, 2, 28), now),
        isFalse,
      );
      expect(
        AccountRecordRange.year.includes(DateTime(2023, 8, 31), now),
        isTrue,
      );
      expect(
        AccountRecordRange.year.includes(DateTime(2023, 8, 30), now),
        isFalse,
      );
      expect(
        AccountRecordRange.week.includes(DateTime(2024, 9, 1), now),
        isFalse,
      );
      expect(
        AccountRecordRange.all.includes(DateTime(2024, 9, 1), now),
        isTrue,
      );
    },
  );

  test('metadata round-trips in the existing book format without postings', () {
    final app = decodeBook(null, 'Fixture');
    app.addAccount(sampleCard);
    app.editAccount(
      sampleCard,
      sampleCard.name,
      sampleCard.openingPaise,
      cardDetails: CardDetails(
        limitPaise: 12000000,
        lowAvailablePaise: 50000,
        paymentDue: DateTime(2026, 12, 10),
      ),
    );
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(app.dispose);
    addTearDown(restored.dispose);
    final card = restored.accounts.last;
    expect(card.kind, AccountKind.liability);
    expect(card.cardDetails?.paymentDue, DateTime(2026, 12, 10));
    expect(card.cardDetails?.limitPaise, 12000000);
    expect(card.cardDetails?.lowAvailablePaise, 50000);
    expect(accountBalance(card, restored.transactions), -51500);
    expect(restored.transactions, isEmpty);
    expect(restored.accounts.first.cardDetails, isNull);
  });

  testWidgets(
    'opens both card amounts and cancel does not alter ledger or limit',
    (tester) async {
      final app = decodeBook(null, 'Fixture')..addAccount(sampleCard);
      await show(
        tester,
        app,
        const AccountDetailScreen(accountId: 'card-sample', workspaceId: 'me'),
      );
      expect(find.text('₹1,19,485.00'), findsOneWidget);
      expect(find.text('₹515.00'), findsOneWidget);
      expect(find.text('Low available credit'), findsOneWidget);
      await tap(tester, find.byTooltip('Edit account'));
      await tester.ensureVisible(find.byKey(limitKey));
      await tester.enterText(find.byKey(limitKey), '100');
      expect(find.byType(AlertDialog), findsNothing);
      await tap(tester, find.byTooltip('Close'));
      expect(app.accounts.last.cardDetails?.limitPaise, 12000000);
      expect(app.transactions, isEmpty);
    },
  );

  testWidgets('edit card supports other provider banks and clearing them', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture')..addAccount(sampleCard);
    await show(
      tester,
      app,
      const AccountDetailScreen(accountId: 'card-sample', workspaceId: 'me'),
    );
    await tap(tester, find.byTooltip('Edit account'));
    await tap(tester, find.byKey(const ValueKey('provider-bank-picker')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search banks'),
      'Example Co-operative Bank',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Other bank'));
    expect(find.text('Example Co-operative Bank'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      app.accounts.last.cardDetails?.providerBank,
      'Example Co-operative Bank',
    );

    await tap(tester, find.byTooltip('Edit account'));
    expect(find.text('Example Co-operative Bank'), findsOneWidget);
    await tap(tester, find.byTooltip('Clear provider bank'));
    await tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(app.accounts.last.cardDetails?.providerBank, isNull);
    expect(
      app.accounts.last.cardDetails?.limitPaise,
      sampleCard.cardDetails?.limitPaise,
    );
  });

  testWidgets('deleting an unused card returns to Accounts', (tester) async {
    final app = decodeBook(null, 'Fixture')..addAccount(sampleCard);
    await show(tester, app, const AccountsScreen());
    await tap(tester, find.text(sampleCard.name));
    await tap(tester, find.byTooltip('Edit account'));
    await tap(tester, find.byTooltip('Delete account'));
    await tap(tester, find.text('Cancel'));
    expect(app.accounts, contains(sampleCard));
    await tap(tester, find.byTooltip('Delete account'));
    await tap(tester, find.text('Delete'));

    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text(sampleCard.name), findsNothing);
    expect(app.accounts, isNot(contains(sampleCard)));
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    expect(restored.accounts.any((a) => a.id == sampleCard.id), isFalse);
  });

  test('deletion preserves records and planned payment account links', () {
    final app = decodeBook(null, 'Fixture')..addAccount(sampleCard);
    addTearDown(app.dispose);
    final plan = PlannerItem(
      id: 'scheduled-card-payment',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Pay card',
      account: 'cash',
      destinationAccount: sampleCard.id,
    );
    app.saveItem(plan);
    expect(app.deleteAccount(sampleCard), isFalse);
    app.removeItem(plan.id);
    app.addTransaction(expense('Card purchase', DateTime.now()));
    expect(app.deleteAccount(sampleCard), isFalse);
    expect(app.accounts, contains(sampleCard));
    expect(app.transactions, hasLength(1));
  });

  testWidgets(
    'filters account records and net movement without mutating balance',
    (tester) async {
      final now = DateTime.now();
      final app = decodeBook(null, 'Fixture')..addAccount(sampleCard);
      app.addTransaction(
        expense('Earlier expense', DateTime(now.year, now.month, now.day - 17)),
      );
      await show(
        tester,
        app,
        const AccountDetailScreen(accountId: 'card-sample', workspaceId: 'me'),
      );
      Future<void> showRecord() => tester.scrollUntilVisible(
        find.text('Earlier expense'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await showRecord();
      expect(find.text('Net account movement: −₹1.00'), findsOneWidget);
      await tap(tester, find.text('7D'));
      expect(find.text('Earlier expense'), findsNothing);
      expect(find.text('No records in this date range.'), findsOneWidget);
      await tap(tester, find.text('30D'));
      await showRecord();
      expect(accountBalance(app.accounts.last, app.transactions), -51600);
    },
  );

  testWidgets(
    '30-day trend excludes future and older records and respects Hide balances',
    (tester) async {
      final now = DateTime.now();
      DateTime day(int offset, [int hour = 0]) =>
          DateTime(now.year, now.month, now.day + offset, hour);
      final app = decodeBook(null, 'Fixture');
      app.addAccount(
        const LedgerAccount(
          id: 'trend-bank',
          name: 'Trend fixture',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 90000,
        ),
      );
      void post(String id, int amount, DateTime date) {
        final kind = amount < 0
            ? TransactionKind.expense
            : TransactionKind.income;
        app.addTransaction(
          LedgerTransaction(
            id: id,
            title: id,
            workspaceId: 'me',
            kind: kind,
            date: date,
            postings: [
              Posting('trend-bank', amount),
              Posting(kind.name, -amount),
            ],
          ),
        );
      }

      post('Before this window', 10000, day(-30, 23));
      post('In-window debit', -35000, day(-29));
      post('Later today credit', 10000, day(0, 23));
      post('Future credit', 75000, day(1));
      await show(
        tester,
        app,
        const AccountDetailScreen(accountId: 'trend-bank', workspaceId: 'me'),
      );
      tester.view.physicalSize = const Size(320, 760);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.textContaining('−25%'), findsOneWidget);
      expect(
        find.text(
          'Figures are through today. With future-dated records: ₹1,500.00.',
        ),
        findsOneWidget,
      );
      final list = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      final filter = find.text('30D');
      await tester.scrollUntilVisible(filter, 150, scrollable: list);
      await tap(tester, filter);
      final net = find.text('Net account movement: −₹250.00');
      await tester.scrollUntilVisible(net, 150, scrollable: list);
      expect(net, findsOneWidget);
      expect(find.text('Future credit'), findsNothing);
      expect(find.text('Before this window'), findsNothing);
      app.toggleBalance();
      await tester.pumpAndSettle();
      final summary = find.text('Trend fixture');
      if (summary.evaluate().isEmpty) {
        await tester.scrollUntilVisible(summary, -160, scrollable: list);
      }
      expect(find.text('Last 30 days'), findsNothing);
      expect(find.textContaining('−25%'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'creating a card stores INR limit and preserves private defaults',
    (tester) async {
      final app = decodeBook(null, 'Fixture');
      await show(tester, app, const AddAccountScreen());
      await tap(tester, find.text('Credit card'));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Synthetic card',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '515');
      await tap(tester, find.byKey(const ValueKey('provider-bank-picker')));
      await tester.enterText(
        find.widgetWithText(TextField, 'Search banks'),
        'ICICI',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('ICICI Bank'));
      await tester.ensureVisible(find.byKey(limitKey));
      await tester.enterText(find.byKey(limitKey), '1,20,000');
      await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
      final account = app.accounts.last;
      expect(account.name, 'Synthetic card');
      expect(account.kind, AccountKind.liability);
      expect(account.visibility.name, 'private');
      expect(account.cardDetails?.limitPaise, 12000000);
      expect(account.cardDetails?.providerBank, 'ICICI Bank');
      expect(account.openingPaise, -51500);
    },
  );

  test('card co-brand, network, last four and colour round-trip in backup', () {
    expect(inferCardCoBrand('Amazon Pay ICICI'), 'Amazon Pay');
    expect(inferCardCoBrand('ICICI Coral RuPay'), isNull);
    expect(normalizeLastFour('4821'), '4821');
    expect(normalizeLastFour('48'), isNull);

    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      LedgerAccount(
        id: 'c-coral',
        name: 'Coral RuPay',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        cardDetails: CardDetails(
          providerBank: 'ICICI Bank',
          network: 'RuPay',
          lastFour: '4821',
          colorValue: cardSwatchColors[1].$1.toARGB32(),
        ),
      ),
    );

    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    final saved = restored.accounts.firstWhere((a) => a.id == 'c-coral');
    expect(saved.cardDetails?.providerBank, 'ICICI Bank');
    expect(saved.cardDetails?.network, 'RuPay');
    expect(saved.cardDetails?.lastFour, '4821');
    expect(saved.cardDetails?.colorValue, cardSwatchColors[1].$1.toARGB32());
  });

  testWidgets(
    'AddAccountScreen auto-detects co-brand, validates last 4, and saves card colour',
    (tester) async {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      await show(tester, app, const AddAccountScreen());
      await tap(tester, find.text('Credit card'));

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Amazon Pay ICICI',
      );
      await tester.pumpAndSettle();
      expect(find.text('Amazon Pay'), findsOneWidget);

      await tap(tester, find.byKey(const ValueKey('provider-bank-picker')));
      await tester.enterText(
        find.widgetWithText(TextField, 'Search banks'),
        'ICICI',
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('ICICI Bank'));

      await tap(tester, find.text('Card network'));
      await tap(tester, find.text('Visa').last);
      await tester.ensureVisible(find.byKey(const ValueKey('card-last-four')));
      await tester.enterText(
        find.byKey(const ValueKey('card-last-four')),
        '12',
      );
      await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
      expect(find.text('Enter 4 digits'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('card-last-four')));
      await tester.enterText(
        find.byKey(const ValueKey('card-last-four')),
        '1234',
      );
      final coralSwatch = cardSwatchColors[1].$1.toARGB32();
      await tap(tester, find.byKey(ValueKey('card-color-$coralSwatch')));
      await tap(tester, find.widgetWithText(FilledButton, 'Add account'));

      final saved = app.accounts.last;
      expect(saved.cardDetails?.providerBank, 'ICICI Bank');
      expect(saved.cardDetails?.coBrand, 'Amazon Pay');
      expect(saved.cardDetails?.network, 'Visa');
      expect(saved.cardDetails?.lastFour, '1234');
      expect(saved.cardDetails?.colorValue, coralSwatch);
    },
  );

  testWidgets(
    'same-bank cards differentiate via co-brand logo, network tag, and custom colour',
    (tester) async {
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      final coralColor = cardSwatchColors[1].$1.toARGB32();
      const amazonCard = LedgerAccount(
        id: 'card-apay',
        name: 'Amazon Pay',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        openingPaise: -450000,
        cardDetails: CardDetails(
          providerBank: 'ICICI Bank',
          coBrand: 'Amazon Pay',
          network: 'Visa',
          lastFour: '1234',
        ),
      );
      final coralCard = LedgerAccount(
        id: 'card-coral',
        name: 'Coral RuPay',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        openingPaise: -120000,
        cardDetails: CardDetails(
          providerBank: 'ICICI Bank',
          network: 'RuPay',
          lastFour: '4821',
          colorValue: coralColor,
        ),
      );
      app.addAccount(amazonCard);
      app.addAccount(coralCard);

      expect(
        homeAccountTileColor(amazonCard, 0),
        isNot(equals(homeAccountTileColor(coralCard, 1))),
      );
      expect(
        homeAccountTileColor(coralCard, 1),
        isNot(equals(bankColor('ICICI Bank'))),
      );

      await tester.pumpWidget(FinanceApp(controller: app));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Credit cards'),
        120,
        scrollable: _vertical,
      );
      await tester.pumpAndSettle();
      expect(find.text('Credit cards'), findsOneWidget);
      expect(find.text('Owed ₹5,700 · 2 cards'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('••1234'),
        120,
        scrollable: _vertical,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CoBrandLogo), findsOneWidget);
      // The network shows as its logo beside the last four digits.
      expect(find.text('••1234'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is PaymentNetworkLogo && w.network == 'Visa',
        ),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('••4821'),
        120,
        scrollable: _vertical,
      );
      await tester.pumpAndSettle();
      expect(find.byType(BankLogo), findsOneWidget);
      expect(find.text('••4821'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await show(tester, app, const AccountsScreen());
      expect(
        find.text('ICICI Bank · Amazon Pay · Visa · ••1234'),
        findsOneWidget,
      );
      expect(find.text('ICICI Bank · RuPay · ••4821'), findsOneWidget);

      await show(
        tester,
        app,
        const AccountDetailScreen(accountId: 'card-apay', workspaceId: 'me'),
      );
      expect(
        find.text('ICICI Bank · Amazon Pay · Visa · •••• 1234'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Home separates Credit cards grid, masks Owed total, and hides section when empty',
    (tester) async {
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(412, 915);
      addTearDown(tester.view.reset);

      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);

      await tester.pumpWidget(FinanceApp(controller: app));
      await tester.pumpAndSettle();

      expect(find.text('My accounts'), findsOneWidget);
      expect(find.text('1 active'), findsOneWidget);
      expect(find.text('Credit cards'), findsNothing);
      expect(find.byTooltip('Add credit card'), findsNothing);

      app.addAccount(
        const LedgerAccount(
          id: 'card-apay',
          name: 'Amazon Pay',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
          openingPaise: -450000,
          cardDetails: CardDetails(
            providerBank: 'ICICI Bank',
            coBrand: 'Amazon Pay',
            network: 'Visa',
            lastFour: '1234',
          ),
        ),
      );
      app.addAccount(
        const LedgerAccount(
          id: 'card-coral',
          name: 'Coral RuPay',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
          openingPaise: -120000,
          cardDetails: CardDetails(
            providerBank: 'ICICI Bank',
            network: 'RuPay',
            lastFour: '4821',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 active'), findsOneWidget);
      expect(find.text('Credit cards'), findsOneWidget);
      expect(find.text('Owed ₹5,700 · 2 cards'), findsOneWidget);
      expect(find.text('Add account'), findsOneWidget);

      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.text('1 active'), findsOneWidget);
      expect(find.text('Owed ₹ •••• · 2 cards'), findsOneWidget);

      await tap(tester, find.byTooltip('Add credit card'));
      expect(find.text('Card name'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
