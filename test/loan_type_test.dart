import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/loan_type.dart';
import 'package:finance_app/ui/common/loan_fields.dart';
import 'package:finance_app/ui/common/record_presentation.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerAccount _loan(String? type) => LedgerAccount(
  id: 'l',
  name: 'Loan',
  kind: AccountKind.liability,
  ownerId: 'me',
  icon: 'loan',
  openingPaise: -100000,
  bankDetails: type == null ? null : BankDetails(accountType: type),
);

void main() {
  test('loan types read back from their saved label', () {
    for (final type in LoanType.values) {
      expect(LoanType.fromLabel(type.label), type);
    }
    expect(LoanType.fromLabel('Savings'), isNull);
    expect(_loan('Home loan').loanType, LoanType.home);
    expect(_loan(null).loanType, LoanType.other);
    expect(
      const LedgerAccount(
        id: 'b',
        name: 'Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'bank',
        openingPaise: 0,
        bankDetails: BankDetails(accountType: 'Home loan'),
      ).loanType,
      isNull,
    );
  });

  test('a loan name comes from its lender and type', () {
    expect(suggestedLoanName('Home loan', 'HDFC Bank'), 'HDFC Bank home loan');
    expect(suggestedLoanName('Car loan', ' '), 'Car loan');
    expect(suggestedLoanName(null, 'HDFC Bank'), isNull);
  });

  test('records show the filtered account balance after each record', () {
    const bank = LedgerAccount(
      id: 'bank',
      name: 'Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'bank',
      openingPaise: 1000000,
    );
    LedgerTransaction tx(String id, int day, List<Posting> postings) =>
        LedgerTransaction(
          id: id,
          workspaceId: 'me',
          title: id,
          date: DateTime(2026, 12, day),
          kind: TransactionKind.expense,
          postings: postings,
        );
    final records = [
      tx('tea', 3, const [Posting('bank', -8000), Posting('expense', 8000)]),
      tx('cash', 2, const [Posting('cash', -25000), Posting('expense', 25000)]),
      tx('lunch', 1, const [
        Posting('bank', -10000),
        Posting('expense', 10000),
      ]),
    ];
    final after = balancesAfter(bank, records);
    expect(after['lunch'], 990000);
    expect(after['tea'], 982000);
    // A record that never touched this account gets no balance.
    expect(after.containsKey('cash'), isFalse);
  });

  test('all records show every bank account together, and nothing else', () {
    LedgerAccount bank(String id, int opening) => LedgerAccount(
      id: id,
      name: id,
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'bank',
      openingPaise: opening,
    );
    LedgerTransaction tx(String id, int day, List<Posting> postings) =>
        LedgerTransaction(
          id: id,
          workspaceId: 'me',
          title: id,
          date: DateTime(2026, 12, day),
          kind: TransactionKind.expense,
          postings: postings,
        );
    final records = [
      tx('fd', 4, const [Posting('hdfc', -500000), Posting('fd', 500000)]),
      tx('move', 3, const [Posting('hdfc', -100), Posting('kotak', 100)]),
      tx('card', 2, const [Posting('card', -25000), Posting('expense', 25000)]),
      tx('food', 1, const [Posting('hdfc', -8000), Posting('expense', 8000)]),
    ];
    final after = combinedBalancesAfter([
      bank('hdfc', 1600000),
      bank('kotak', 124000),
    ], records);
    expect(after['food'], 1716000);
    // Moving money between banks leaves the total alone.
    expect(after['move'], 1716000);
    // Money into an FD leaves the banks.
    expect(after['fd'], 1216000);
    // A card purchase never touched a bank.
    expect(after.containsKey('card'), isFalse);

    // Same-day records keep the list's order, newest first.
    final sameDay = combinedBalancesAfter(
      [bank('hdfc', 100000)],
      [
        tx('later', 5, const [
          Posting('hdfc', -1000),
          Posting('expense', 1000),
        ]),
        tx('earlier', 5, const [
          Posting('hdfc', -2000),
          Posting('expense', 2000),
        ]),
      ],
    );
    expect(sameDay['later'], 97000);
    expect(sameDay['earlier'], 98000);
  });
}
