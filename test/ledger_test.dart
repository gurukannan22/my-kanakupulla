import 'package:flutter_test/flutter_test.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/domain/couple_link.dart';
import 'package:finance_app/application/local_pairing.dart';
import 'package:finance_app/domain/money.dart';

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

  group('pairing', () {
    test(
      'generating a code invites; own code and bad formats are rejected',
      () {
        final p = LocalPairingService();
        final link = p.generateCode();
        expect(link.status, CoupleStatus.inviting);
        expect(p.joinWithCode(link.code!), isA<JoinRejected>());
        expect(p.joinWithCode('ab'), isA<JoinRejected>());
        expect(p.link.status, CoupleStatus.inviting);
      },
    );
    test('a valid code links, and leaving returns to solo', () {
      final p = LocalPairingService();
      expect(p.joinWithCode('abc-234'), isA<Joined>());
      expect(p.link.isLinked, isTrue);
      expect(p.joinWithCode('XYZ789'), isA<JoinRejected>());
      p.leave();
      expect(p.link.status, CoupleStatus.solo);
    });
    test('codes expire', () {
      var now = DateTime(2026, 11, 29, 10);
      final p = LocalPairingService(clock: () => now);
      p.generateCode();
      now = now.add(pairingCodeLifetime);
      expect(p.link.status, CoupleStatus.solo);
    });
  });

  LedgerTransaction shared(int paise, {required bool paidByMe}) =>
      LedgerTransaction(
        id: '$paise$paidByMe',
        workspaceId: 'together',
        title: 'x',
        date: DateTime(2026, 11, 2),
        kind: TransactionKind.expense,
        split: Split(paidByMe: paidByMe),
        postings: [Posting('shared', -paise), Posting('expense', paise)],
      );

  test('shared balance nets splits and settlements', () {
    final tx = [shared(1000, paidByMe: true), shared(400, paidByMe: false)];
    expect(netSharedBalance(tx, const []), 500 - 200);
    expect(
      netSharedBalance(tx, [
        Settlement(amountPaise: 300, fromMe: false, date: DateTime(2026)),
      ]),
      0,
    );
  });

  test('month summary skips transfers and counts only my share', () {
    final repo = DemoRepository();
    final m = summarize(repo.transactionsFor('me'), DateTime(2026, 11));
    expect(m.incomePaise, 13500000);
    expect(m.expensePaise, 84250 + 42000 + 285000 + 64900);
    expect(
      summarize([
        shared(1000, paidByMe: true),
      ], DateTime(2026, 11)).expensePaise,
      500,
    );
  });

  test('account balance is opening plus postings', () {
    final repo = DemoRepository();
    final card = repo.accountsFor('me').singleWhere((a) => a.id == 'card');
    expect(
      accountBalance(card, repo.transactionsFor('me')),
      -3425000 - 84250 + 1850000 - 64900,
    );
  });

  test('amount parsing', () {
    expect(parseRupees('42.5'), 4250);
    expect(parseRupees('1,250'), 125000);
    expect(parseRupees('0'), isNull);
    expect(parseRupees('1.234'), isNull);
    expect(parseRupees('abc'), isNull);
  });
  test('budget counts matching expenses in the selected space and month', () {
    final repo = DemoRepository();
    const all = Budget(
      id: 'b',
      workspaceId: 'me',
      title: 'All',
      limitPaise: 1000000,
    );
    const food = Budget(
      id: 'f',
      workspaceId: 'me',
      title: 'Food',
      limitPaise: 1000000,
      category: 'groceries',
    );
    final tx = [
      ...repo.transactionsFor('me'),
      ...repo.transactionsFor('together'),
    ];
    expect(
      budgetSpent(all, tx, DateTime(2026, 11)),
      84250 + 42000 + 285000 + 64900,
    );
    expect(budgetSpent(food, tx, DateTime(2026, 11)), 84250);
    expect(budgetSpent(all, tx, DateTime(2026, 10)), 0);
  });
}
