import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/dues.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/dues.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/reminder_plan.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/dues/dues_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/plan_editor/plan_editor.dart';
import 'package:finance_app/ui/screens/planner/upcoming_bill.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

LedgerAccount _card({DateTime? due, int? billing, int opening = 0}) =>
    LedgerAccount(
      id: 'card',
      name: 'Axis Ace',
      kind: AccountKind.liability,
      ownerId: 'me',
      visibility: Visibility.private,
      icon: 'card',
      openingPaise: opening,
      cardDetails: CardDetails(paymentDue: due, billingDay: billing),
    );

const _bank = LedgerAccount(
  id: 'bank',
  name: 'HDFC',
  kind: AccountKind.asset,
  ownerId: 'me',
  visibility: Visibility.private,
  openingPaise: 10000000,
  icon: 'bank',
);

LedgerTransaction _spend(int paise, DateTime on) => LedgerTransaction(
  id: 'spend-$on',
  workspaceId: 'me',
  date: on,
  title: 'Shop',
  category: 'Shopping',
  kind: TransactionKind.expense,
  visibility: Visibility.private,
  postings: [Posting('card', -paise), Posting('expense', paise)],
);

LedgerTransaction _pay(int paise, DateTime on, {String from = 'bank'}) =>
    LedgerTransaction(
      id: 'pay-$on',
      workspaceId: 'me',
      date: on,
      title: 'Card bill',
      category: 'Transfer',
      kind: TransactionKind.transfer,
      visibility: Visibility.private,
      postings: [Posting(from, -paise), Posting('card', paise)],
    );

PlannerItem _plan({
  String id = 'rent',
  DateTime? date,
  int? remind,
  int interval = 1,
  int amount = 1500000,
  String to = '',
  PaymentPreset preset = PaymentPreset.rent,
  int? left,
}) => PlannerItem(
  id: id,
  workspace: 'me',
  type: PlanType.bill,
  title: 'Rent',
  amount: amount,
  date: date ?? DateTime(2026, 12, 31),
  account: 'bank',
  destinationAccount: to,
  interval: interval,
  payment: PlannedPayment(
    preset: preset,
    remindDays: remind,
    paymentsLeft: left,
  ),
);

CardDue _due(
  LedgerAccount card,
  List<LedgerTransaction> records,
  DateTime on,
) => cardDues([card], records, on).single;

void main() {
  group('A card', () {
    // Billed on the 15th and due on the 5th.
    final card = _card(due: DateTime(2026, 9, 5), billing: 15);
    final records = [
      _spend(200000, DateTime(2026, 12, 10)),
      _spend(50000, DateTime(2026, 12, 20)),
    ];

    test('comes round every month and asks for what was billed', () {
      final due = _due(card, records, DateTime(2026, 12, 25));
      expect(due.date, DateTime(2027, 1, 5));
      expect((due.amount, due.billed), (200000, true));
    });

    test('counts what was paid since the bill', () {
      final part = [...records, _pay(150000, DateTime(2026, 12, 22))];
      expect(_due(card, part, DateTime(2026, 12, 25)).amount, 50000);
      final all = [...records, _pay(200000, DateTime(2026, 12, 22))];
      expect(_due(card, all, DateTime(2026, 12, 25)).amount, 0);
    });

    test('stays late until it is paid or the next bill comes', () {
      expect(
        _due(card, records, DateTime(2027, 1, 8)).date,
        DateTime(2027, 1, 5),
      );
      final paid = [...records, _pay(200000, DateTime(2027, 1, 7))];
      final next = _due(card, paid, DateTime(2027, 1, 8));
      expect(next.date, DateTime(2027, 2, 5));
      expect((next.amount, next.billed), (50000, false));
      // The bill of 15 January takes in what was left.
      final billed = _due(card, records, DateTime(2027, 1, 16));
      expect((billed.date, billed.amount), (DateTime(2027, 2, 5), 250000));
    });

    test('due on the 31st keeps the last day of short months', () {
      final end = _card(due: DateTime(2026, 12, 31), opening: -100);
      expect(_due(end, [], DateTime(2027, 2, 10)).date, DateTime(2027, 2, 28));
      expect(_due(end, [], DateTime(2027, 3, 20)).date, DateTime(2027, 3, 31));
    });
  });

  group('The list of dues', () {
    final today = DateTime(2026, 12, 25);
    final card = _card(due: DateTime(2026, 12, 28), opening: -500000);
    List<Due> dues(List<PlannerItem> plans, {bool repeats = true}) => duesUntil(
      DateTime(2027, 1, 24),
      today: today,
      plans: plans,
      cards: cardDues([card], [], today),
      repeats: repeats,
    );

    test('puts cards and plans together, soonest first', () {
      final list = dues([
        _plan(),
        _plan(id: 'late', date: DateTime(2026, 12, 20)),
      ]);
      expect(list.map((d) => d.plan?.id ?? d.card!.id), [
        'late',
        'card',
        'rent',
        'late',
      ]);
      expect(
        dues([_plan(interval: 0), _plan(id: 'late')], repeats: false).length,
        3,
      );
    });

    test('does not ask twice for a card that a plan or statement pays', () {
      final part = dues([
        _plan(
          id: 'emi',
          date: DateTime(2026, 12, 27),
          to: 'card',
          amount: 200000,
        ),
      ]);
      expect(part.firstWhere((d) => d.card != null).amount, 300000);
      final statement = PlannerItem(
        id: 'statement',
        workspace: 'me',
        type: PlanType.card,
        title: 'Axis bill',
        amount: 480000,
        date: DateTime(2026, 12, 28),
        destinationAccount: 'card',
      );
      expect(dues([statement]).single.amount, 480000);
    });

    test('keeps this bill when a statement from another month is unpaid', () {
      PlannerItem statement(DateTime date, int amount) => PlannerItem(
        id: 'statement',
        workspace: 'me',
        type: PlanType.card,
        title: 'Axis bill',
        amount: amount,
        date: date,
        destinationAccount: 'card',
      );
      // Rs 1,000 left from November is already inside the Rs 5,000 owed.
      final older = dues([statement(DateTime(2026, 11, 28), 100000)]);
      expect(older.map((d) => d.amount), [100000, 400000]);
      // January's statement says nothing about the bill due on 28 December.
      final later = dues([statement(DateTime(2027, 1, 20), 70000)]);
      expect(later.map((d) => d.amount), [500000, 70000]);
    });

    test('a statement replaces only the nearest estimate under ten days', () {
      final early = (
        card: card,
        date: DateTime(2027, 1, 1),
        amount: 500000,
        billed: true,
      );
      final late = (
        card: card,
        date: DateTime(2027, 1, 15),
        amount: 600000,
        billed: true,
      );
      final statement = PlannerItem(
        id: 'statement',
        workspace: 'me',
        type: PlanType.card,
        title: 'Axis bill',
        date: DateTime(2027, 1, 9),
        amount: 450000,
        destinationAccount: card.id,
      );
      List<Due> withStatement(PlannerItem item) => duesUntil(
        DateTime(2027, 1, 31),
        today: today,
        plans: [item],
        cards: [early, late],
      );
      expect(
        withStatement(statement)
            .where((d) => d.card != null)
            .map((d) => d.date),
        [early.date],
      );
      final tenAway = PlannerItem.fromJson({
        ...statement.toJson(),
        'date': DateTime(2027, 1, 25).toIso8601String(),
      });
      expect(
        withStatement(tenAway).where((d) => d.card != null).map((d) => d.date),
        [early.date, late.date],
      );
    });

    test('says how near a date is', () {
      expect(dueInWords(DateTime(2026, 12, 28), today), 'Due in 3 days');
      expect(dueInWords(DateTime(2026, 12, 24), today), '1 day late');
      expect(dueInWords(today, today), 'Due today');
    });
  });

  group('Reminders', () {
    final now = DateTime(2026, 12, 25, 12);
    test('are set for the next three dates, early and on the day', () {
      final set = planReminders([_plan(remind: 3)], now);
      expect(set.map((r) => r.day), [
        DateTime(2026, 12, 28),
        DateTime(2026, 12, 31),
        DateTime(2027, 1, 28),
        DateTime(2027, 1, 31),
        DateTime(2027, 2, 25),
        DateTime(2027, 2, 28),
      ]);
      expect({for (final r in set) r.slot}.length, 6);
    });

    test('stop with the schedule, and are off without a choice', () {
      expect(planReminders([_plan(remind: 0, left: 1)], now).length, 1);
      expect(planReminders([_plan()], now), isEmpty);
    });

    test('carry only an id and a date', () {
      final tag = ReminderTag.decode(ReminderTag('x', now).encode())!;
      expect((tag.id, tag.on, tag.kept), ('x', now, false));
      expect(ReminderTag.decode('capture-1'), isNull);
      expect(ReminderTag.decode('{"a":1}'), isNull);
      final text = reminderText(_plan(remind: 1));
      expect(text, isNot(contains('Rent')));
    });
  });

  test('a card is repaid from the account used last', () {
    expect(
      usualPayer(
        'card',
        [
          _pay(1, DateTime(2026, 12, 5), from: 'gone'),
          _pay(1, DateTime(2026, 11, 5)),
        ],
        usable: {'bank'},
      ),
      'bank',
    );
  });

  test('rent with automatic recording is added on its date', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(_bank);
    app.saveItem(
      PlannerItem.fromJson({
        ..._plan(date: DateTime(2026, 12, 20)).toJson(),
        'autoPost': true,
        'auto': true,
      }),
    );
    app.recordDueBills(DateTime(2026, 12, 25));
    expect(app.transactions.where((t) => t.title == 'Rent').length, 1);
    app.recordDueBills(DateTime(2026, 12, 25));
    expect(app.transactions.where((t) => t.title == 'Rent').length, 1);
  });

  group('On screen', () {
    late AppController app;
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime ahead(int days) =>
        DateTime(today.year, today.month, today.day + days);
    setUp(() {
      kUseGoogleFonts = false;
      app = decodeBook(null, 'Fixture');
      app.addAccount(_bank);
      app.addAccount(_card(due: ahead(3), opening: -250000));
      app.saveItem(_plan(date: today));
    });
    tearDown(() => app.dispose());

    Future<void> show(WidgetTester tester, Widget page) async {
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: page),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('dues list the card and the rent, and Repay is filled in', (
      tester,
    ) async {
      await show(tester, const DuesScreen());
      expect(find.byType(DueRow), findsNWidgets(app.duesWithin(30).length));
      expect(find.text('Due today'), findsOneWidget);
      expect(find.text('Due in 3 days'), findsOneWidget);
      await tester.tap(find.text('Axis Ace').first);
      await tester.pumpAndSettle();
      final form = tester.widget<EntryFormScreen>(find.byType(EntryFormScreen));
      expect((form.toAccountId, form.amountPaise), ('card', 250000));
      expect(find.textContaining('2,500'), findsWidgets);
    });

    testWidgets('card repayment uses the amount on the due row', (
      tester,
    ) async {
      await show(
        tester,
        Scaffold(
          body: DueRow(
            Due.card(
              app.activeAccounts.firstWhere((a) => a.id == 'card'),
              today,
              75000,
              true,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Axis Ace'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EntryFormScreen>(find.byType(EntryFormScreen))
            .amountPaise,
        75000,
      );
    });

    testWidgets('card repayment fallback excludes tomorrow’s transfer', (
      tester,
    ) async {
      final saved = app.activeAccounts.firstWhere((a) => a.id == 'card');
      app.editAccount(
        saved,
        saved.name,
        saved.openingPaise,
        cardDetails: const CardDetails(),
      );
      final card = app.activeAccounts.firstWhere((a) => a.id == 'card');
      expect(app.cardDuesOn(today), isEmpty);
      app.addTransaction(_pay(75000, ahead(1)));
      await show(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => repayCard(context, app, card),
              child: const Text('Repay'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Repay'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<EntryFormScreen>(find.byType(EntryFormScreen))
            .amountPaise,
        250000,
      );
    });

    testWidgets('a late Paid tap never records the next month', (tester) async {
      await show(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => openReminder(context, app, (
              id: 'rent',
              on: ahead(-31),
              pay: true,
            )),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(DuePaymentScreen), findsOneWidget);
      expect(app.transactions.where((t) => t.title == 'Rent'), isEmpty);
    });

    testWidgets('rent can be recorded automatically and remind each time', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1200, 6000);
      addTearDown(tester.view.reset);
      await show(tester, PlanEditor(PlanType.bill, existing: app.items.single));
      expect(find.text('Record automatically when due'), findsOneWidget);
      expect(find.text('No reminder'), findsOneWidget);
    });
  });
}
