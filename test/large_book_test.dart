import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction _record(int i, DateTime date) => LedgerTransaction(
  id: 't$i',
  workspaceId: 'me',
  title: 'Shop $i',
  category: i.isEven ? 'Groceries' : 'Fuel',
  date: date,
  kind: TransactionKind.expense,
  refundOf: i == 7 ? 't5' : null,
  postings: i == 7
      ? const [Posting('bank', 40), Posting('expense', -40)]
      : [Posting('bank', -100 - i), Posting('expense', 100 + i)],
);

InMemoryLedger _ledger(int count) {
  final now = DateTime.now();
  return InMemoryLedger(
    accounts: const [
      LedgerAccount(
        id: 'bank',
        name: 'Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 5000,
      ),
    ],
    transactions: [
      for (var i = 0; i < count; i++)
        _record(i, now.subtract(Duration(hours: i * 3))),
    ],
  );
}

/// Counts how often a screen reads the records.
class _CountingLedger extends InMemoryLedger {
  _CountingLedger(InMemoryLedger from)
    : super(
        accounts: from.accountsFor('me'),
        transactions: from.transactionsFor('me'),
      );
  int reads = 0;

  @override
  List<LedgerTransaction> transactionsFor(String workspaceId) {
    reads++;
    return super.transactionsFor(workspaceId);
  }
}

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('sums kept with the records match working them out again', () {
    final ledger = _ledger(40);
    final bank = ledger.accountsFor('me').single;
    void check() {
      final kept = ledger.transactionsFor('me');
      final plain = [...kept];
      final month = plain.first.date;
      expect(kept, isA<RecordList>());
      expect(accountBalance(bank, kept), accountBalance(bank, plain));
      expect(netWorth([bank], kept), netWorth([bank], plain));
      expect(expenseShares(kept), expenseShares(plain));
      expect(expenseCategories(kept), expenseCategories(plain));
      final (a, b) = (summarize(kept, month), summarize(plain, month));
      expect((a.incomePaise, a.expensePaise), (b.incomePaise, b.expensePaise));
    }

    check();
    final before = ledger.transactionsFor('me');
    expect(ledger.transactionsFor('me'), same(before));
    ledger.addTransaction(_record(99, DateTime.now()));
    expect(ledger.transactionsFor('me').first.id, 't99');
    expect(before, hasLength(40));
    check();
    ledger.removeTransaction('me', 't3');
    expect(ledger.transactionsFor('me'), hasLength(40));
    check();
  });

  test('records on the same date keep the order they were added in', () {
    final day = DateTime(2026, 12, 1);
    final ledger = InMemoryLedger(
      transactions: [for (var i = 0; i < 60; i++) _record(i, day)],
    );
    expect(
      [for (final t in ledger.transactionsFor('me')) t.id],
      [for (var i = 0; i < 60; i++) 't$i'],
    );
  });

  testWidgets('scrolling Home does not read the records once per record', (
    tester,
  ) async {
    final ledger = _CountingLedger(_ledger(400));
    final app = AppController(repo: ledger, profileName: 'Owner', local: true);
    addTearDown(app.dispose);
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pump(const Duration(seconds: 1));
    ledger.reads = 0;
    for (var i = 0; i < 20; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Customise Home'), findsOneWidget);
    expect(ledger.reads, lessThan(200));
  });
}
