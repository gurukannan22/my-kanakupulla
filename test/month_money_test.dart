import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/month_money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'month uses separate spending, principal, investment and savings amounts',
    () {
      final today = DateTime(2026, 12, 18);
      final yesterday = DateTime(2026, 12, 17);
      LedgerTransaction row(
        String id,
        TransactionKind kind,
        String from,
        String to,
        int amount, {
        DateTime? date,
        String? refundOf,
      }) => LedgerTransaction(
        id: id,
        workspaceId: 'me',
        title: id,
        date: date ?? yesterday,
        kind: kind,
        refundOf: refundOf,
        postings: [Posting(from, -amount), Posting(to, amount)],
      );
      final result = monthMoney(
        today: today,
        records: [
          row(
            'previous purchase',
            TransactionKind.expense,
            'bank',
            'expense',
            5000,
            date: DateTime(2026, 11, 30),
          ),
          row('pay', TransactionKind.income, 'income', 'bank', 120000),
          row('purchase', TransactionKind.expense, 'card', 'expense', 20000),
          row(
            'refund',
            TransactionKind.expense,
            'expense',
            'bank',
            4000,
            refundOf: 'previous purchase',
          ),
          row('interest', TransactionKind.expense, 'bank', 'expense', 3000),
          row('card payment', TransactionKind.transfer, 'bank', 'card', 20000),
          row(
            'loan principal',
            TransactionKind.transfer,
            'bank',
            'loan',
            12000,
          ),
          row(
            'borrowed principal',
            TransactionKind.transfer,
            'bank',
            'equity',
            3000,
          ),
          row(
            'fund an invested goal',
            TransactionKind.transfer,
            'bank',
            'fund',
            20000,
          ),
          row(
            'fund a cash goal',
            TransactionKind.transfer,
            'bank',
            'reserve',
            10000,
          ),
          row(
            'use savings',
            TransactionKind.expense,
            'reserve',
            'expense',
            2000,
            date: today,
          ),
          row(
            'invest savings',
            TransactionKind.transfer,
            'reserve',
            'fund',
            3000,
            date: today,
          ),
          row('value-test', TransactionKind.transfer, 'equity', 'fund', 90000),
          row('adj-test', TransactionKind.transfer, 'equity', 'bank', 8000),
          row(
            'future',
            TransactionKind.expense,
            'bank',
            'expense',
            20000,
            date: DateTime(2026, 12, 19),
          ),
        ],
        cashAccounts: {'bank', 'reserve'},
        loanAccounts: {'loan'},
        investments: {'fund'},
        goalDestination: (r) => switch (r.id) {
          'fund an invested goal' => 'fund',
          'fund a cash goal' => 'reserve',
          _ => null,
        },
        repaidBorrowing: (r) => r.id == 'borrowed principal',
      );
      expect(result, (
        spent: 21000,
        debtPaid: 15000,
        invested: 23000,
        saved: 5000,
        left: 56000,
      ));
    },
  );
}
