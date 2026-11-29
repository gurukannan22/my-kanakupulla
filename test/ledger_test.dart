import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/data/demo_repository.dart';

void main() {
  test('rejects unbalanced postings', () {
    expect(
      () => LedgerTransaction(
        id: 'x',
        workspaceId: 'me',
        title: 'x',
        date: DateTime(2026),
        kind: TransactionKind.expense,
        postings: const [Posting('bank', -100), Posting('expense', 99)],
      ),
      throwsArgumentError,
    );
  });
  test('card payment is a balanced transfer, not an expense', () {
    final t = DemoRepository()
        .transactionsFor('me')
        .singleWhere((t) => t.title == 'Card payment');
    expect(t.kind, TransactionKind.transfer);
    expect(t.postings.fold<int>(0, (s, p) => s + p.amountPaise), 0);
  });
  test('private and summary-only records are not visible to a partner', () {
    expect(
      canSeeTransaction(
        viewerId: 'partner',
        ownerId: 'me',
        visibility: Visibility.private,
      ),
      isFalse,
    );
    expect(
      canSeeTransaction(
        viewerId: 'partner',
        ownerId: 'me',
        visibility: Visibility.summaryOnly,
      ),
      isFalse,
    );
    expect(
      canSeeTransaction(
        viewerId: 'partner',
        ownerId: 'me',
        visibility: Visibility.shared,
      ),
      isTrue,
    );
    expect(
      DemoRepository()
          .transactionsFor('together')
          .every((t) => t.visibility == Visibility.shared),
      isTrue,
    );
  });
}
