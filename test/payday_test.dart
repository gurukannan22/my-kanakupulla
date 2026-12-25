import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/dues.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/payday.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/savings_planning.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/dues/dues_screen.dart';
import 'package:finance_app/ui/screens/dues/payday_line.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

LedgerAccount _account(
  String id,
  String name,
  int opening, {
  String icon = 'bank',
  DateTime? due,
}) => LedgerAccount(
  id: id,
  name: name,
  kind: icon == 'card' ? AccountKind.liability : AccountKind.asset,
  ownerId: 'me',
  visibility: Visibility.private,
  openingPaise: opening,
  icon: icon,
  cardDetails: icon == 'card' ? CardDetails(paymentDue: due) : null,
);

var _next = 0;
LedgerTransaction _record(
  TransactionKind kind,
  DateTime on,
  List<Posting> postings, {
  String category = 'Other',
}) => LedgerTransaction(
  id: 'record-${_next++}',
  workspaceId: 'me',
  date: on,
  title: 'Record',
  category: category,
  kind: kind,
  visibility: Visibility.private,
  postings: postings,
);

LedgerTransaction _income(
  int paise,
  DateTime on, {
  String category = 'Salary',
}) => _record(TransactionKind.income, on, [
  Posting('bank', paise),
  Posting('income', -paise),
], category: category);

PlannerItem _bill(
  String id,
  int amount,
  DateTime date, {
  String from = 'bank',
  String to = '',
}) => PlannerItem(
  id: id,
  workspace: 'me',
  type: PlanType.bill,
  title: 'Rent',
  amount: amount,
  date: date,
  account: from,
  destinationAccount: to,
  interval: 1,
  payment: PlannedPayment(
    preset: to.isEmpty ? PaymentPreset.rent : PaymentPreset.custom,
  ),
);

void main() {
  group('The next payday', () {
    Payday? on(DateTime now, List<LedgerTransaction> records) =>
        nextPayday(records, {'bank'}, now);

    test('needs two months that agree', () {
      final now = DateTime(2026, 12, 25);
      final one = [_income(100, DateTime(2026, 11, 1))];
      expect(on(now, one), isNull);
      expect(on(now, [...one, _income(100, DateTime(2026, 10, 15))]), isNull);
      expect(
        on(now, [...one, _income(100, DateTime(2026, 10, 2))])?.date.month,
        1,
      );
    });

    test('treats the 30th and the 1st as neighbours', () {
      final found = on(DateTime(2026, 12, 20), [
        _income(100, DateTime(2026, 11, 30)),
        _income(100, DateTime(2026, 10, 30)),
        _income(100, DateTime(2026, 9, 1)),
      ]);
      expect(found, (date: DateTime(2026, 12, 30), waiting: false));
    });

    test('follows the salary, not a larger refund or bonus', () {
      final found = on(DateTime(2026, 12, 25), [
        _income(100, DateTime(2026, 11, 1)),
        _income(900, DateTime(2026, 11, 18), category: 'Gift'),
        _income(100, DateTime(2026, 10, 1)),
        _income(100, DateTime(2026, 12, 1)),
      ]);
      expect(found?.date, DateTime(2027));
    });

    test('two tagged months keep an unrelated receipt from marking pay in', () {
      final now = DateTime(2026, 12, 25);
      final past = [
        _income(3200000, DateTime(2026, 11, 28)),
        _income(3200000, DateTime(2026, 10, 28)),
        _income(3200000, DateTime(2026, 9, 28), category: 'Other'),
      ];
      expect(
        on(now, [
          ...past,
          _income(1900000, DateTime(2026, 12, 24), category: 'Gift'),
        ])?.date,
        DateTime(2026, 12, 28),
      );
      expect(
        on(now, [
          ...past,
          _income(3150000, DateTime(2026, 12, 24), category: 'Other'),
        ])?.date,
        DateTime(2027, 1, 28),
      );
    });

    test('moves on once the salary is in, even early', () {
      final past = [
        _income(100, DateTime(2026, 11, 28)),
        _income(100, DateTime(2026, 10, 28)),
      ];
      expect(on(DateTime(2026, 12, 25), past)?.date, DateTime(2026, 12, 28));
      expect(
        on(DateTime(2026, 12, 25), [
          ...past,
          _income(100, DateTime(2026, 12, 24)),
        ])?.date,
        DateTime(2027, 1, 28),
      );
    });

    test('waits a few days for a late salary, then moves on', () {
      final past = [
        _income(100, DateTime(2026, 11, 1)),
        _income(100, DateTime(2026, 10, 1)),
      ];
      expect(on(DateTime(2026, 12, 4), past), (
        date: DateTime(2026, 12),
        waiting: true,
      ));
      expect(on(DateTime(2026, 12, 9), past), (
        date: DateTime(2027),
        waiting: false,
      ));
    });
  });

  group('Money left', () {
    late AppController app;
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime ahead(int days) =>
        DateTime(today.year, today.month, today.day + days);
    setUp(() {
      kUseGoogleFonts = false;
      app = decodeBook(null, 'Fixture');
      app.addAccount(_account('bank', 'HDFC', 1000000));
      app.addAccount(_account('other', 'SBI', 500000));
    });
    tearDown(() => app.dispose());

    test('says nothing until something is due', () {
      expect(app.moneyTillPayday(today), isNull);
    });

    test('counts 30 days without a payday', () {
      app.saveItem(_bill('rent', 400000, ahead(5)));
      final till = app.moneyTillPayday(today)!;
      expect((till.held, till.due, till.left), (1500000, 400000, 1100000));
      expect(paydayWords(till), (
        title: '₹11,000 after 30 days of dues',
        note: 'Before everyday spending',
      ));
    });

    test('matches Home bank and cash even for older deposit accounts', () {
      app.addAccount(
        _account('deposit', 'Deposit', 900000),
        maturity: ahead(10),
      );
      app.addAccount(
        _account('matured', 'Matured deposit', 800000),
        maturity: ahead(-2),
      );
      app.saveItem(_bill('rent', 400000, ahead(5)));
      expect(
        app.bankAndCashAccounts.map((a) => a.id),
        unorderedEquals(['cash', 'bank', 'other']),
      );
      expect(app.moneyTillPayday(today)!.held, 1500000);
    });

    test(
      'a recorded transfer alone is quiet and its recipient cannot be short',
      () {
        app.addTransaction(
          _record(TransactionKind.expense, today, const [
            Posting('other', -600000),
            Posting('expense', 600000),
          ]),
        );
        app.addTransaction(
          _record(TransactionKind.transfer, ahead(1), const [
            Posting('bank', -50000),
            Posting('other', 50000),
          ]),
        );
        expect(app.moneyTillPayday(today), isNull);
        app.saveItem(_bill('rent', 200000, ahead(3)));
        final till = app.moneyTillPayday(today)!;
        expect((till.due, till.short), (200000, null));
      },
    );

    test(
      'a future card payment also covers a bill paying into the card once',
      () {
        app.addAccount(
          _account('card', 'Axis', -400000, icon: 'card', due: ahead(4)),
        );
        app.saveItem(_bill('card payment', 200000, ahead(3), to: 'card'));
        app.addTransaction(
          _record(TransactionKind.transfer, ahead(1), const [
            Posting('bank', -250000),
            Posting('card', 250000),
          ]),
        );
        expect(app.moneyTillPayday(today)!.due, 400000);
      },
    );

    test('a matched refill with a suffixed occurrence is already recorded', () {
      final date = ahead(2);
      PlannerItem refillWithPack(int pack) => PlannerItem(
        id: 'refill',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Medicine',
        amount: 20000,
        date: date,
        account: 'bank',
        payment: PlannedPayment(
          preset: PaymentPreset.medicine,
          stock: SupplyStock(
            left: 1000,
            perDay: 1000,
            pack: pack,
            countedOn: today,
            refills: 2,
          ),
        ),
      );
      final paid = _record(TransactionKind.expense, today, const [
        Posting('bank', -20000),
        Posting('expense', 20000),
      ]);
      app.addTransaction(paid);
      final refill = refillWithPack(40000);
      app.saveItem(refill);
      app.loadSavingsPlanning({
        'payments': {paid.id: 'refill@${savingsDay(date)}-r2'},
      });
      expect(app.occurrenceRecorded(refill, date), isTrue);
      expect(app.moneyTillPayday(today), isNull);

      // A shorter supply has another refill in range. The next occurrence
      // must use r3, even while the saved plan still points to r2.
      final shorter = refillWithPack(30000);
      app.saveItem(shorter);
      final nextDate = shorter.advance().date!;
      expect(
        app.duesWithin(30, now: today, unrecordedOnly: true).single.date,
        nextDate,
      );
      final nextPaid = _record(TransactionKind.expense, today, const [
        Posting('bank', -20000),
        Posting('expense', 20000),
      ]);
      app.addTransaction(nextPaid);
      app.loadSavingsPlanning({
        'payments': {
          paid.id: 'refill@${savingsDay(date)}-r2',
          nextPaid.id: 'refill@${savingsDay(nextDate)}-r3',
        },
      });
      expect(app.moneyTillPayday(today), isNull);
    });

    test('an archived card still identifies a charge as non-cash', () {
      final card = _account('archived', 'Old card', 0, icon: 'card');
      app.addAccount(card);
      app.editAccount(card, card.name, card.openingPaise, archived: true);
      app.saveItem(_bill('subscription', 10000, ahead(1), from: card.id));
      expect(app.moneyTillPayday(today), isNull);
    });

    test('missing card dates use today and statements inside the forecast', () {
      app.addAccount(_account('axis', 'Axis', 0, icon: 'card'));
      app.addTransaction(
        _record(TransactionKind.expense, ahead(1), const [
          Posting('axis', -10000),
          Posting('expense', 10000),
        ]),
      );
      expect(app.moneyTillPayday(today), isNull);
      app.addTransaction(
        _record(TransactionKind.expense, today, const [
          Posting('axis', -20000),
          Posting('expense', 20000),
        ]),
      );
      final statement = PlannerItem(
        id: 'statement',
        workspace: 'me',
        type: PlanType.card,
        title: 'Axis bill',
        amount: 20000,
        date: ahead(31),
        destinationAccount: 'axis',
      );
      app.saveItem(statement);
      expect(app.moneyTillPayday(today)!.missing, ['Axis due date']);
      app.saveItem(
        PlannerItem.fromJson({
          ...statement.toJson(),
          'date': ahead(30).toIso8601String(),
        }),
      );
      expect(app.moneyTillPayday(today)!.missing, isEmpty);
    });

    test('names the account that runs out first', () {
      app.saveItem(_bill('rent', 1200000, ahead(5)));
      final till = app.moneyTillPayday(today)!;
      expect((till.short?.account.id, till.short?.amount), ('bank', 200000));
      expect(
        paydayWords(till).note,
        'HDFC is ₹2,000 short on ${dayMonth(ahead(5))}. '
        'Your other accounts can cover it.',
      );
    });

    test('a transfer between my accounts costs nothing', () {
      app.saveItem(_bill('move', 300000, ahead(2), from: 'other', to: 'bank'));
      app.saveItem(_bill('rent', 1200000, ahead(5)));
      final till = app.moneyTillPayday(today)!;
      expect((till.due, till.short), (1200000, null));
    });

    test('a bill paid by card takes no cash, the card bill does', () {
      app.addAccount(
        _account('card', 'Axis', -250000, icon: 'card', due: ahead(3)),
      );
      app.saveItem(_bill('net', 90000, ahead(2), from: 'card'));
      expect(app.moneyTillPayday(today)!.due, 250000);
    });

    test('a card payment recorded ahead is not counted twice', () {
      app.addAccount(
        _account('card', 'Axis', -250000, icon: 'card', due: ahead(3)),
      );
      app.addTransaction(
        _record(TransactionKind.transfer, ahead(1), const [
          Posting('bank', -250000),
          Posting('card', 250000),
        ], category: 'Transfer'),
      );
      expect(app.moneyTillPayday(today)!.due, 250000);
    });

    test('a card that owes nothing needs no due date', () {
      app.addAccount(_account('card', 'Axis', 0, icon: 'card'));
      expect(app.moneyTillPayday(today), isNull);
      app.addAccount(_account('card2', 'ICICI', -100, icon: 'card'));
      expect(app.moneyTillPayday(today)!.missing, ['ICICI due date']);
    });

    test('says how much is short before the missing date', () {
      app.addAccount(_account('card', 'Axis', -100, icon: 'card'));
      app.saveItem(_bill('rent', 1900000, ahead(5)));
      expect(paydayWords(app.moneyTillPayday(today)!), (
        title: '₹4,000 short in 30 days',
        note: 'Missing: Axis due date',
      ));
    });

    testWidgets('Dues shows it, and hides it with the balances', (
      tester,
    ) async {
      app.saveItem(_bill('rent', 400000, ahead(5)));
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: const DuesScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('₹11,000 after 30 days'), findsOneWidget);
      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.textContaining('after 30 days'), findsNothing);
    });

    Future<void> openHome(WidgetTester tester, {bool dark = false}) async {
      kUseGoogleFonts = false;
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(dark ? Brightness.dark : Brightness.light),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(dark ? 2 : 1)),
              child: child!,
            ),
            home: Scaffold(
              body: HomeScreen(onTab: (_) {}, onAdd: () {}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final dark in [false, true]) {
      testWidgets('Home shows it and opens Dues, dark and large: $dark', (
        tester,
      ) async {
        app.saveItem(_bill('rent', 400000, ahead(5)));
        await openHome(tester, dark: dark);
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('₹11,000 after 30 days of dues'));
        await tester.pumpAndSettle();
        expect(find.byType(DuesScreen), findsOneWidget);
      });
    }

    testWidgets('Home hides it with the balances', (tester) async {
      app.saveItem(_bill('rent', 400000, ahead(5)));
      app.toggleBalance();
      await openHome(tester);
      expect(find.textContaining('after 30 days'), findsNothing);
    });

    testWidgets('Home names a short account once', (tester) async {
      app.saveItem(_bill('rent', 1200000, ahead(5)));
      await openHome(tester);
      expect(find.text('Before everyday spending'), findsOneWidget);
      expect(find.textContaining('other accounts can cover'), findsNothing);
    });

    testWidgets('Home keeps the warning for hidden Coming up or a later bill', (
      tester,
    ) async {
      app.addAccount(_account('reserve', 'Savings', 2000000));
      app.saveItem(_bill('rent', 1200000, ahead(5)));
      app.setHidden('Upcoming planned payments', true);
      await openHome(tester);
      expect(find.textContaining('other accounts can cover'), findsOneWidget);

      app.setHidden('Upcoming planned payments', false);
      app.addAccount(
        _account('card', 'Axis', -1150000, icon: 'card', due: ahead(2)),
      );
      app.addTransaction(
        _record(TransactionKind.transfer, today, const [
          Posting('bank', -50000),
          Posting('card', 50000),
        ]),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Due in 2d'), findsOneWidget);
      expect(
        find.textContaining('HDFC is ₹1,500 short on ${dayMonth(ahead(2))}'),
        findsOneWidget,
      );
    });

    test('Together has no payday line', () {
      app.saveItem(_bill('rent', 400000, ahead(5)));
      expect(app.moneyTillPayday(today), isNotNull);
      app.setOnlineTogetherLinked(linked: true);
      app.setWorkspace('together');
      expect(app.moneyTillPayday(today), isNull);
    });
  });
}
