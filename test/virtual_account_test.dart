import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cloud system accounts do not appear as bank accounts', () async {
    final book = decodeBook(null, 'Example');
    addTearDown(book.dispose);
    final service = SupabaseDbService('test-owner', book);
    const system = [
      {'id': 'seed-a', 'name': 'Income', 'kind': 'income'},
      {'id': 'seed-b', 'name': 'Expenses', 'kind': 'expense'},
    ];
    expect(
      service.restoreFromResponse({'accounts': system, 'meta': null}),
      isFalse,
    );
    expect(book.accounts.single.name, 'Cash');
    expect(
      service.restoreFromResponse({
        'meta': <String, dynamic>{},
        'accounts': [
          ...system,
          {'id': 'saving', 'name': 'Income', 'kind': 'asset'},
        ],
        'transactions': [
          {
            'id': 'receipt',
            'title': 'Test salary',
            'occurred_on': '2026-12-01',
            'kind': 'income',
            'status': 'verified',
            'postings': [
              {'account_id': 'saving', 'amount_paise': 12300},
              {'account_id': 'seed-a', 'amount_paise': -12300},
            ],
          },
        ],
      }),
      isTrue,
    );
    expect(book.accounts.map((a) => a.id), ['saving']);
    expect(book.transactions.single.postings.map((p) => p.accountId), [
      'saving',
      'income',
    ]);
    expect(book.transactions.single.postings.first.amountPaise, 12300);

    // Old on-device ledgers can still have an internal account. Hiding it
    // must not delete the transaction or confuse a real account by name.
    book.repo.addAccount(
      const LedgerAccount(
        id: 'old-seed',
        name: 'Expenses',
        ownerId: 'me',
        kind: AccountKind.expense,
      ),
    );
    book.repo.addTransaction(
      LedgerTransaction(
        id: 'purchase',
        workspaceId: 'me',
        title: 'Test lunch',
        date: DateTime(2026, 12, 1),
        kind: TransactionKind.expense,
        postings: const [Posting('saving', -3500), Posting('old-seed', 3500)],
      ),
    );
    expect(book.activeAccounts.map((a) => a.id), ['saving']);
    final payload = await service.buildPayload();
    final rows = payload['accounts'] as List<Map<String, dynamic>>;
    expect(
      rows.map((r) => r['local_id']),
      unorderedEquals(['saving', 'income', 'expense']),
    );
    expect(payload['transactions'], hasLength(2));
  });
}
