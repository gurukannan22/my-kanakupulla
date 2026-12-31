import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/record_form.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/edit_row.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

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

LedgerTransaction _record({
  TransactionKind kind = TransactionKind.expense,
  String category = 'Groceries',
  int paise = 20000,
}) => LedgerTransaction(
  id: 'saved',
  workspaceId: 'me',
  title: 'Lunch',
  date: DateTime(2025, 2, 1, 9, 30),
  kind: kind,
  category: category,
  accountLabel: 'Bank A',
  status: RecordStatus.verified,
  postings: recordPostings(kind, paise, from: 'bank', to: 'cash'),
);

Future<void> _open(
  WidgetTester tester,
  AppController app,
  Widget page, {
  Size size = const Size(420, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        key: UniqueKey(),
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
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _keys(WidgetTester tester, List<String> keys) async {
  for (final key in keys) {
    await _tap(tester, find.text(key).last);
  }
}

List<String> _fields(WidgetTester tester) => [
  for (final row in tester.widgetList<EditRow>(find.byType(EditRow))) row.label,
];

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('accounts are checked by one rule', () {
    String? check(
      TransactionKind kind,
      String? from, {
      String? to,
      Set<String> usable = const {'bank', 'cash'},
    }) => recordAccountProblem(kind: kind, from: from, to: to, usable: usable);

    expect(check(TransactionKind.expense, 'bank'), isNull);
    expect(check(TransactionKind.transfer, 'bank', to: 'cash'), isNull);
    expect(
      check(TransactionKind.expense, null, usable: {}),
      'Create an account first.',
    );
    expect(
      check(TransactionKind.income, 'closed'),
      'Select an active account before saving.',
    );
    expect(
      check(TransactionKind.transfer, 'bank'),
      'Choose both accounts for a transfer.',
    );
    expect(
      check(TransactionKind.transfer, 'bank', to: 'bank'),
      'Choose two different accounts for a transfer.',
    );
  });

  test('postings balance for every type', () {
    for (final kind in TransactionKind.values) {
      final postings = recordPostings(kind, 12345, from: 'bank', to: 'cash');
      expect(postings.fold<int>(0, (sum, p) => sum + p.amountPaise), 0);
    }
    expect(
      recordPostings(
        TransactionKind.expense,
        500,
        from: 'bank',
        refund: true,
      ).first.amountPaise,
      500,
    );
  });

  for (final (entry, kind) in [
    (EntryKind.expense, TransactionKind.expense),
    (EntryKind.income, TransactionKind.income),
    (EntryKind.transfer, TransactionKind.transfer),
    (EntryKind.repayment, TransactionKind.repayment),
  ]) {
    testWidgets('a new and a saved ${kind.name} have the same fields', (
      tester,
    ) async {
      final app = _book()..addTransaction(_record(kind: kind));
      await _open(tester, app, EntryFormScreen(entry: entry));
      await _tap(tester, find.byTooltip('More record details'));
      final fields = _fields(tester);
      expect(fields, containsAll(['Amount', 'Date', 'Time', 'Status', 'Type']));
      expect(find.widgetWithText(TextField, 'Note'), findsOneWidget);
      expect(find.text('Labels'), findsOneWidget);

      await _open(
        tester,
        app,
        EntryFormScreen.saved(app.transactions.single, key: UniqueKey()),
      );
      expect(_fields(tester), fields);
      expect(find.widgetWithText(TextField, 'Note'), findsOneWidget);
      expect(find.text('Labels'), findsOneWidget);
    });
  }

  testWidgets('a saved record needs an amount too', (tester) async {
    final app = _book()..addTransaction(_record());
    await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
    await _tap(tester, find.text('Amount'));
    await _keys(tester, ['0']);
    await _tap(tester, find.byTooltip('Save record'));
    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(app.transactions.single.amountPaise, 20000);

    // The error also shows when saving from the details.
    await _tap(tester, find.byTooltip('Back to details'));
    await _tap(tester, find.byTooltip('Save record'));
    expect(find.text('Enter an amount greater than zero'), findsOneWidget);

    await _keys(tester, ['4', '0', '+', '2', '.', '5']);
    await _tap(tester, find.byTooltip('Save record'));
    expect(app.transactions.single.amountPaise, 4250);
    expect(app.transactions.single.id, 'saved');
  });

  testWidgets('Back from the amount keeps the details and the change', (
    tester,
  ) async {
    final app = _book()..addTransaction(_record());
    await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
    await _tap(tester, find.text('Amount'));
    await _keys(tester, ['7', '5']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Record detail'), findsOneWidget);
    expect(find.text('₹75'), findsOneWidget);
    expect(find.text('−₹75'), findsOneWidget);
    expect(app.transactions.single.amountPaise, 20000);
  });

  testWidgets('an empty note uses the category, new or saved', (tester) async {
    final app = _book()..addTransaction(_record());
    await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
    await tester.enterText(find.widgetWithText(TextField, 'Note'), '');
    await _tap(tester, find.byTooltip('Save record'));
    final saved = app.transactions.single;
    expect(saved.title, 'Groceries');
    expect(saved.category, 'Groceries');
    expect(saved.date, DateTime(2025, 2, 1, 9, 30));
    expect(saved.amountPaise, 20000);
  });

  testWidgets('a record on an archived account can still be changed', (
    tester,
  ) async {
    final app = _book()..addTransaction(_record());
    final bank = app.accounts.firstWhere((a) => a.id == 'bank');
    app.editAccount(bank, bank.name, 0, archived: true);
    await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
    expect(find.text('Bank A'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Note'), 'Dinner');
    await _tap(tester, find.byTooltip('Save record'));
    expect(app.transactions.single.title, 'Dinner');
    expect(app.transactions.single.postings.first.accountId, 'bank');
  });

  testWidgets('a saved repayment can be linked to a debt once', (tester) async {
    final app = _book()
      ..addTransaction(
        _record(kind: TransactionKind.repayment, category: 'Repayment'),
      )
      ..addDebt(
        Debt(
          id: 'asha',
          workspaceId: 'me',
          kind: DebtKind.lent,
          person: 'Asha',
          amountPaise: 50000,
          date: DateTime(2025),
        ),
      );
    await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
    await _tap(tester, find.text('From debt or split'));
    await _tap(tester, find.textContaining('Asha').last);
    await _tap(tester, find.byTooltip('Save record'));
    final saved = app.transactions.single;
    expect(saved.settlesDebtId, 'asha');
    expect(saved.category, 'Debt repayment');
    expect(app.debts.single.remainingPaise, 30000);

    // Changing it again moves the debt by the difference only.
    await _open(tester, app, EntryFormScreen.saved(saved, key: UniqueKey()));
    expect(find.text('Asha'), findsOneWidget);
    await _tap(tester, find.text('Amount'));
    await _keys(tester, ['1', '0', '0']);
    await _tap(tester, find.byTooltip('Save record'));
    expect(app.debts.single.remainingPaise, 40000);
  });

  testWidgets('a copy is added as a new record', (tester) async {
    final app = _book()..addTransaction(_record());
    await _open(
      tester,
      app,
      EntryFormScreen.saved(app.transactions.single, copy: true),
    );
    expect(find.text('Duplicate record'), findsOneWidget);
    expect(find.byTooltip('Delete record'), findsNothing);
    await _tap(tester, find.text('Save copy'));
    expect(app.transactions, hasLength(2));
    final copy = app.transactions.firstWhere((t) => t.id != 'saved');
    expect(copy.amountPaise, 20000);
    expect(copy.title, 'Lunch');
    expect(DateUtils.isSameDay(copy.date, DateTime.now()), isTrue);
  });

  testWidgets('the amount can be typed where the keypad has no room', (
    tester,
  ) async {
    final app = _book()..addTransaction(_record());
    await _open(
      tester,
      app,
      EntryFormScreen.saved(app.transactions.single),
      size: const Size(800, 360),
    );
    await _tap(tester, find.text('Amount'));
    await _tap(tester, find.text('Tap to change the amount'));
    await tester.enterText(find.byType(TextFormField).last, '99');
    await _tap(tester, find.text('Change amount'));
    await _tap(tester, find.byTooltip('Save record'));
    expect(app.transactions.single.amountPaise, 9900);
    expect(tester.takeException(), isNull);
  });
}
