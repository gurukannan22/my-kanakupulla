import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/budget_editor/budget_editor.dart';
import 'package:finance_app/ui/screens/gold_loans/gold_loans_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/lists/split_list_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime(2025, 2, 1);

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  app.addAccount(
    const LedgerAccount(
      id: 'bank',
      name: 'Bank A',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'bank',
    ),
  );
  return app;
}

LedgerTransaction _lunch({List<Posting>? postings, String? settlesDebtId}) =>
    LedgerTransaction(
      id: 'lunch',
      workspaceId: 'me',
      title: 'Lunch',
      date: _day,
      kind: settlesDebtId == null
          ? TransactionKind.expense
          : TransactionKind.repayment,
      category: settlesDebtId == null ? 'Groceries' : 'Repayment',
      accountLabel: 'Bank A',
      status: RecordStatus.verified,
      settlesDebtId: settlesDebtId,
      postings:
          postings ??
          const [Posting('bank', -20000), Posting('expense', 20000)],
    );

int _balance(AppController app, String id) => accountBalance(
  app.accounts.firstWhere((a) => a.id == id),
  app.transactions,
);

Future<void> _open(WidgetTester tester, AppController app, Widget page) async {
  tester.view.physicalSize = const Size(420, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, find.text('Open'));
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => kUseGoogleFonts = false);

  group('the type of a saved record', () {
    testWidgets('an expense saved by mistake becomes income', (tester) async {
      final app = _book()..addTransaction(_lunch());
      await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
      await _tap(tester, find.text('Type'));
      await _tap(tester, find.text('Income').last);
      await _tap(tester, find.text('Save changes'));
      final saved = app.transactions.single;
      expect(saved.id, 'lunch');
      expect(saved.kind, TransactionKind.income);
      expect(saved.category, 'Income');
      expect(_balance(app, 'bank'), 20000);
    });

    testWidgets('a transfer needs its second account', (tester) async {
      final app = _book()..addTransaction(_lunch());
      await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
      await _tap(tester, find.text('Type'));
      await _tap(tester, find.text('Transfer').last);
      await _tap(tester, find.text('Save changes'));
      expect(find.text('Choose both accounts for a transfer.'), findsOneWidget);
      expect(app.transactions.single.kind, TransactionKind.expense);
    });

    testWidgets('a transfer becomes an expense from the paying account', (
      tester,
    ) async {
      final app = _book()
        ..addTransaction(
          _lunch(
            postings: const [Posting('bank', -20000), Posting('cash', 20000)],
          ).revised(kind: TransactionKind.transfer),
        );
      await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
      await _tap(tester, find.text('Type'));
      await _tap(tester, find.text('Expense').last);
      await _tap(tester, find.text('Save changes'));
      expect(app.transactions.single.kind, TransactionKind.expense);
      expect(_balance(app, 'bank'), -20000);
      expect(_balance(app, 'cash'), 0);
    });

    testWidgets('a record that settles a debt keeps its type', (tester) async {
      final app = _book()
        ..addTransaction(
          _lunch(
            settlesDebtId: 'loan-to-friend',
            postings: const [Posting('bank', 20000), Posting('equity', -20000)],
          ),
        );
      await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
      await _tap(tester, find.text('Type'));
      expect(find.text('Expense'), findsNothing);
      await _tap(tester, find.text('Save changes'));
      expect(app.transactions.single.kind, TransactionKind.repayment);
      expect(_balance(app, 'bank'), 20000);
    });
  });

  testWidgets('deleting a budget asks first and can be undone', (tester) async {
    const budget = Budget(
      id: 'food',
      workspaceId: 'me',
      title: 'Food',
      category: 'Food',
      limitPaise: 500000,
    );
    final app = _book()..saveBudget(budget);
    await _open(tester, app, const BudgetEditor(existing: budget));
    await _tap(tester, find.byTooltip('Delete budget'));
    expect(app.budgets, hasLength(1));
    await _tap(tester, find.text('Delete'));
    expect(app.budgets, isEmpty);
    await _tap(tester, find.text('Undo'));
    expect(app.budgets.single.limitPaise, 500000);
  });

  testWidgets('a pledge on Home opens its own page', (tester) async {
    final app = _book();
    expect(
      app.createGoldLoan(
        GoldLoan(
          id: 'pledge',
          borrower: 'Chain owner',
          lender: 'Lender A',
          opening: 1000000,
          unpaid: 0,
          terms: [PledgeTerms(_day, 900, _day, DateTime(2027, 2, 1))],
        ),
      ),
      isTrue,
    );
    await _open(
      tester,
      app,
      Scaffold(
        body: HomeScreen(onTab: (_) {}, onAdd: () {}),
      ),
    );
    await _tap(tester, find.textContaining('Chain owner').first);
    expect(find.byType(GoldPledgeScreen), findsOneWidget);
  });

  group('split lists', () {
    late AppController app;
    late AppList list;
    late ListMember me, arun, bala;

    setUp(() {
      app = decodeBook(null, 'Fixture')
        ..addAccount(
          const LedgerAccount(
            id: 'bank',
            name: 'Bank A',
            kind: AccountKind.asset,
            ownerId: 'me',
            icon: 'bank',
          ),
        );
      list = app.createSplitList(name: 'Trip', myName: 'Leo');
      arun = app.addSplitMember(listId: list.id, name: 'Arun')!;
      bala = app.addSplitMember(listId: list.id, name: 'Bala')!;
      me = app.membersForList(list.id).firstWhere((m) => m.isMe);
    });
    tearDown(() => app.dispose());

    ListPayment payment() => app.paymentsForList(list.id).single;
    ListPayment record({String? accountId = 'bank', ListMember? to}) =>
        app.recordSplitPayment(
          listId: list.id,
          fromMemberId: arun.id,
          toMemberId: (to ?? me).id,
          amountPaise: 100000,
          date: _day,
          accountId: accountId,
        )!;
    bool change(
      ListPayment p, {
      ListMember? from,
      ListMember? to,
      int amount = 100000,
      String? accountId = 'bank',
    }) => app.updateSplitPayment(
      listId: list.id,
      paymentId: p.id,
      fromMemberId: from?.id ?? p.fromMemberId,
      toMemberId: to?.id ?? p.toMemberId,
      amountPaise: amount,
      date: DateTime(2025, 2, 3),
      note: 'UPI',
      accountId: accountId,
    );

    test('a changed payment changes the record it made', () {
      final p = record();
      final id = app.transactions.single.id;
      expect(change(p, amount: 70000), isTrue);
      expect(payment().amountPaise, 70000);
      expect(payment().note, 'UPI');
      final saved = app.transactions.single;
      expect(saved.id, id);
      expect(saved.date, DateTime(2025, 2, 3));
      expect(saved.settlesListPaymentId, p.id);
      expect(_balance(app, 'bank'), 70000);

      final next = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(next.dispose);
      expect(next.paymentsForList(list.id).single.linkedTransactionId, id);
    });

    test('turning it round makes the record an expense', () {
      final p = record();
      expect(change(p, from: me, to: arun), isTrue);
      final saved = app.transactions.single;
      expect(saved.kind, TransactionKind.expense);
      expect(saved.title, contains('Paid Arun'));
      expect(saved.settlesListPaymentId, isNull);
      expect(payment().linkedTransactionId, saved.id);
      expect(_balance(app, 'bank'), -100000);
    });

    test('the record goes when no account or not me, and can come back', () {
      final p = record();
      expect(change(p, accountId: null), isTrue);
      expect(app.transactions, isEmpty);
      expect(payment().linkedTransactionId, isNull);
      expect(change(payment()), isTrue);
      expect(app.transactions, hasLength(1));
      expect(payment().linkedTransactionId, app.transactions.single.id);
      expect(change(payment(), to: bala), isTrue);
      expect(app.transactions, isEmpty);
      expect(app.paymentsForList(list.id), hasLength(1));
    });

    test('a payment that makes no sense is refused', () {
      final p = record();
      expect(change(p, amount: 0), isFalse);
      expect(change(p, to: arun), isFalse);
      expect(change(p, accountId: 'missing'), isFalse);
      expect(payment().amountPaise, 100000);
      expect(app.transactions.single.amountPaise, 100000);
    });

    testWidgets('a payment is edited from the list', (tester) async {
      record();
      await _open(tester, app, SplitListScreen(listId: list.id));
      await _tap(tester, find.text('Settle up'));
      await _tap(tester, find.textContaining('Arun').last);
      expect(find.text('Edit payment'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, '250');
      await _tap(tester, find.text('Save changes'));
      expect(payment().amountPaise, 25000);
      expect(_balance(app, 'bank'), 25000);
    });

    testWidgets('a list keeps its new name and currency', (tester) async {
      await _open(tester, app, SplitListScreen(listId: list.id));
      await _tap(tester, find.byType(PopupMenuButton<String>).first);
      await _tap(tester, find.text('Edit list'));
      await tester.enterText(
        find.widgetWithText(TextField, 'List name'),
        'Goa',
      );
      await _tap(tester, find.byType(SheetSelectField<String>));
      await _tap(tester, find.text('USD').last);
      await _tap(tester, find.text('Save'));
      expect(app.listById(list.id)!.name, 'Goa');
      expect(app.listById(list.id)!.currency, 'USD');
    });
  });
}
