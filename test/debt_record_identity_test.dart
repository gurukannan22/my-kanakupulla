import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('repayment history uses the complete debt identifier, not a prefix', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final date = DateTime(2026, 11, 1);
    Debt loan(String id) => Debt(
      id: id,
      workspaceId: 'me',
      kind: DebtKind.lent,
      person: 'Same borrower',
      amountPaise: 10000,
      date: date,
    );
    final first = loan('fixture');
    final second = loan('fixture-next');
    app.addDebt(first);
    app.addDebt(second);
    expect(app.repayDebt(second, 2500, accountId: 'cash'), isTrue);
    final payment = app.transactions.single;
    expect(app.recordsForDebt(first), isEmpty);
    expect(app.recordsForDebt(app.debts.last).map((t) => t.id), [payment.id]);

    final restored = decodeBook(encodeBook(app), 'Restored');
    addTearDown(restored.dispose);
    expect(restored.recordsForDebt(restored.debts.first), isEmpty);
    expect(restored.recordsForDebt(restored.debts.last).map((t) => t.id), [
      payment.id,
    ]);
  });

  test('a legacy repayment stays in Activity without guessing its debt', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final date = DateTime(2026, 11, 1);
    for (final id in ['one', 'two']) {
      app.addDebt(
        Debt(
          id: id,
          workspaceId: 'me',
          kind: DebtKind.lent,
          person: 'Same borrower',
          amountPaise: 10000,
          date: date,
        ),
      );
    }
    app.addTransaction(
      LedgerTransaction(
        id: 'debt-repay-17',
        workspaceId: 'me',
        title: 'Repaid by Same borrower',
        date: date,
        kind: TransactionKind.transfer,
        category: 'Debt repayment',
        postings: const [Posting('cash', 2500), Posting('equity', -2500)],
      ),
    );
    for (final debt in app.debts) {
      expect(app.recordsForDebt(debt), isEmpty);
    }
    expect(app.transactions.single.id, 'debt-repay-17');
    expect(accountBalance(app.accounts.single, app.transactions), 2500);
  });
}
