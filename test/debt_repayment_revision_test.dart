import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/debts.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Debt fixture(String id) => Debt(
  id: id,
  workspaceId: 'me',
  kind: DebtKind.lent,
  person: 'Sample person',
  amountPaise: 100000,
  date: DateTime(2026, 10, 1),
);

void main() {
  testWidgets('edit and delete a posted repayment from Debt Records', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(320, 680);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final debt = fixture('primary');
    app.addDebt(debt);
    expect(app.repayDebt(debt, 40000, accountId: 'cash'), isTrue);
    final other = fixture('primary-other');
    app.addDebt(other);
    expect(app.debts.first.remainingPaise, 60000);

    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => DebtRecordsPage(debtId: debt.id)),
    );
    await tester.pumpAndSettle();

    Future<void> openEditor() async {
      await tester.tap(find.text('Sample person → Me : Lent - Sample person'));
      await tester.pumpAndSettle();
      final edit = find.text('Edit transaction');
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
    }

    await openEditor();
    final amount = find.widgetWithText(TextFormField, 'Amount (₹)');
    await tester.ensureVisible(amount);
    await tester.enterText(amount, '250');
    final save = find.text('Save transaction');
    await tester.ensureVisible(save);
    final revision = app.durableRevision;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(app.debts.first.remainingPaise, 75000);
    expect(accountBalance(app.accounts.single, app.transactions), 25000);
    expect(app.durableRevision, revision + 1);

    await openEditor();
    final remove = find.text('Delete transaction');
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(app.debts.first.remainingPaise, 100000);
    expect(app.debts.last, same(other));
    expect(app.transactions, isEmpty);
    expect(accountBalance(app.accounts.single, app.transactions), 0);
    expect(app.durableRevision, revision + 2);
    expect(tester.takeException(), isNull);
  });

  test('deleting a full posted repayment preserves cashless progress', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final debt = fixture('primary');
    app.addDebt(debt);
    expect(app.repayDebt(debt, 20000), isTrue);
    expect(app.repayDebt(app.debts.single, 80000, accountId: 'cash'), isTrue);
    expect(app.debts.single.status, DebtStatus.repaid);
    final transaction = app.transactions.single;
    final revision = app.durableRevision;

    expect(
      () => app.revise(transaction, transaction.revised(amount: 81000)),
      throwsStateError,
    );
    expect(app.durableRevision, revision);
    expect(app.transactions.single, same(transaction));

    app.revise(transaction, null);
    expect(app.debts.single.repaidPaise, 20000);
    expect(app.debts.single.status, DebtStatus.active);
    expect(app.debts.single.closedDate, isNull);
    expect(app.durableRevision, revision + 1);
    expect(app.transactions, isEmpty);

    final restored = decodeBook(encodeBook(app), 'Restored');
    addTearDown(restored.dispose);
    expect(restored.debts.single.remainingPaise, 80000);
    expect(restored.debts.single.closedDate, isNull);
  });

  test('increasing a borrowed repayment to the full amount marks it paid', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final debt = Debt(
      id: 'borrowed',
      workspaceId: 'me',
      kind: DebtKind.borrowed,
      person: 'Sample person',
      amountPaise: 100000,
      date: DateTime(2026, 10, 1),
    );
    app.addDebt(debt);
    expect(app.repayDebt(debt, 40000, accountId: 'cash'), isTrue);
    final original = app.transactions.single;
    app.revise(original, original.revised(amount: 100000));
    expect(app.debts.single.remainingPaise, 0);
    expect(app.debts.single.status, DebtStatus.repaid);
    expect(app.debts.single.closedDate, isNotNull);
    expect(accountBalance(app.accounts.single, app.transactions), -100000);
    expect(() => app.revise(original, null), throwsStateError);
    expect(app.debts.single.repaidPaise, 100000);
  });

  test('editing a forgiven debt repayment does not reopen the debt', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final debt = fixture('primary');
    app.addDebt(debt);
    expect(app.repayDebt(debt, 40000, accountId: 'cash'), isTrue);
    app.forgiveDebt(app.debts.single);
    final closedDate = app.debts.single.closedDate;
    final transaction = app.transactions.single;
    app.revise(transaction, transaction.revised(amount: 25000));
    expect(app.debts.single.repaidPaise, 25000);
    expect(app.debts.single.status, DebtStatus.forgiven);
    expect(app.debts.single.closedDate, closedDate);
  });
}
