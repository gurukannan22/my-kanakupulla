import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _bank = LedgerAccount(
  id: 'bank',
  name: 'Sample Bank',
  kind: AccountKind.asset,
  ownerId: 'me',
  openingPaise: 10000,
);

AppController _book() {
  final app = decodeBook(null, 'Fixture')..addAccount(_bank);
  app.addTransaction(
    LedgerTransaction(
      id: 'sample-expense',
      workspaceId: 'me',
      title: 'Sample expense',
      date: DateTime.now(),
      kind: TransactionKind.expense,
      postings: const [Posting('bank', -7778), Posting('expense', 7778)],
    ),
  );
  return app;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openAccount(WidgetTester tester, AppController app) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  addTearDown(app.dispose);
  await tester.pumpWidget(FinanceApp(controller: app));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
  await tester.pumpAndSettle();
  final accounts = find.text('Accounts').first;
  if (accounts.evaluate().isEmpty) {
    await tester.scrollUntilVisible(accounts, 220);
    await tester.pumpAndSettle();
  }
  await _tap(tester, accounts);
  await _tap(tester, find.text('Sample Bank'));
}

Future<void> _choose(WidgetTester tester, String choice) async {
  await _tap(tester, find.byTooltip('Adjust balance'));
  await _tap(tester, find.text(choice));
}

void main() {
  testWidgets('a check shows the difference and leaves the ledger untouched', (
    tester,
  ) async {
    final app = _book();
    await _openAccount(tester, app);
    await _choose(tester, 'Check balance');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Actual balance'),
      '10.22',
    );
    await tester.pumpAndSettle();
    expect(find.text('₹12.00 less than recorded'), findsOneWidget);
    expect(
      find.text('Keep this difference open. No record is added.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Keep difference open'));
    expect(app.openBalanceGap?.id, 'bank');
    expect(app.transactions.single.id, 'sample-expense');
    expect(accountBalance(_bank, app.transactions), 2222);

    await _choose(tester, 'Check balance');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Actual balance'),
      '22.22',
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Confirm balance'));
    expect(app.openBalanceGap, isNull);
    expect(app.transactions, hasLength(1));
  });

  testWidgets('records a dated +₹100 correction without inflating totals', (
    tester,
  ) async {
    final app = _book();
    await _openAccount(tester, app);
    expect(find.widgetWithText(FittedBox, '₹22.22'), findsOneWidget);
    await _choose(tester, 'Record balance adjustment');
    expect(find.text('Enter a different balance to save.'), findsOneWidget);
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).controller.text,
      isEmpty,
    );
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Record adjustment'),
          )
          .onPressed,
      isNull,
    );
    await tester.enterText(find.byType(TextFormField), '122.22');
    await tester.pumpAndSettle();
    expect(find.text('Entry today: +₹100.00'), findsOneWidget);
    final before = DateTime.now();
    await _tap(tester, find.text('Record adjustment'));

    expect(find.widgetWithText(FittedBox, '₹122.22'), findsOneWidget);
    expect(find.text('Balance adjustment'), findsOneWidget);
    expect(find.text('+₹100.00'), findsOneWidget);
    final restored = decodeBook(encodeBook(app), 'Restored fixture');
    addTearDown(restored.dispose);
    final entries = restored.ledger.transactionsFor('me');
    final adjustment = entries.singleWhere((t) => t.id.startsWith('adj-'));
    expect(adjustment.balanceAdjustmentPaise, 10000);
    expect(adjustment.date.isBefore(before), isFalse);
    expect(adjustment.postings.map((p) => [p.accountId, p.amountPaise]), [
      ['bank', 10000],
      ['equity', -10000],
    ]);
    expect(restored.history.last['action'], 'Added');
    final month = summarize(entries, adjustment.date);
    expect(month.expensePaise, 7778);
    expect(month.incomePaise, 0);
    await _tap(tester, find.text('Balance adjustment'));
    expect(find.text('Not income or spending'), findsOneWidget);
  });

  testWidgets('previews a zero target opening balance change; cancel is safe', (
    tester,
  ) async {
    final app = _book();
    await _openAccount(tester, app);
    final original = encodeBook(app);
    await _choose(tester, 'Change opening balance');
    await tester.enterText(find.byType(TextFormField), '0.00');
    await tester.pumpAndSettle();
    expect(find.text('Opening balance: ₹100.00 → ₹77.78'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(encodeBook(app), original);
    await _choose(tester, 'Change opening balance');
    await tester.enterText(find.byType(TextFormField), '0.00');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Update opening balance'));
    expect(find.widgetWithText(FittedBox, '₹0.00'), findsOneWidget);
    final restored = decodeBook(encodeBook(app), 'Restored fixture');
    addTearDown(restored.dispose);
    final account = restored.ledger
        .accountsFor('me')
        .singleWhere((a) => a.id == 'bank');
    expect(account.openingPaise, 7778);
    expect(restored.ledger.transactionsFor('me').single.id, 'sample-expense');
  });

  testWidgets('validates paise and shows a signed debit correction', (
    tester,
  ) async {
    final app = _book();
    await _openAccount(tester, app);
    await _choose(tester, 'Record balance adjustment');
    await tester.enterText(find.byType(TextFormField), '0.555');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Record adjustment'));
    expect(
      find.text('Enter a rupee amount with up to two decimal places'),
      findsOneWidget,
    );
    expect(app.ledger.transactionsFor('me'), hasLength(1));
    await tester.enterText(find.byType(TextFormField), '10.55');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Negative (−)'));
    expect(find.text('Entry today: −₹32.77'), findsOneWidget);
    await _tap(tester, find.text('Record adjustment'));
    expect(find.widgetWithText(FittedBox, '−₹10.55'), findsOneWidget);
    expect(find.text('−₹32.77'), findsOneWidget);
    expect(
      summarize(app.ledger.transactionsFor('me'), DateTime.now()).expensePaise,
      7778,
    );
    expect(app.ledger.transactionsFor('together'), isEmpty);
  });

  test('transfers are not adjustments and a stale balance cannot be saved', () {
    final app = _book();
    addTearDown(app.dispose);
    final transfer = LedgerTransaction(
      id: 'card-transfer',
      workspaceId: 'me',
      title: 'Transfer to cash',
      date: DateTime.now(),
      kind: TransactionKind.transfer,
      postings: const [Posting('bank', -1000), Posting('cash', 1000)],
    );
    final accounts = app.ledger.accountsFor('me');
    final initialNetWorth = netWorth(
      accounts,
      app.ledger.transactionsFor('me'),
    );
    app.addTransaction(transfer);
    final entries = app.ledger.transactionsFor('me');
    expect(transfer.balanceAdjustmentPaise, isNull);
    expect(accountBalance(_bank, entries), 1222);
    expect(accountBalance(accounts.first, entries), 1000);
    expect(netWorth(accounts, entries), initialNetWorth);
    final month = summarize(entries, transfer.date);
    expect(month.expensePaise, 7778);
    expect(month.incomePaise, 0);
    expect(
      () => app.reconcileAccountBalance(
        _bank,
        expectedBalance: 2222,
        targetPaise: 12222,
        mode: BalanceAdjustmentMode.record,
      ),
      throwsStateError,
    );
    expect(app.ledger.transactionsFor('me'), hasLength(2));
  });
}
