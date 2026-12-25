import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/together_budget_spending.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final january = DateTime(2026, 1);
  final february = DateTime(2026, 2);
  final trip = AppList(
    id: 'trip',
    workspaceId: 'together',
    name: 'Trip',
    type: ListType.split,
    visibility: ListVisibility.together,
    status: ListStatus.archived,
    createdAt: january,
    updatedAt: february,
  );
  final first = ListMember(
    id: 'first',
    listId: trip.id,
    name: 'First',
    userId: 'user-1',
    isMe: true,
    joinedAt: january,
    coupleUnitId: 'household',
  );
  final second = ListMember(
    id: 'second',
    listId: trip.id,
    name: 'Second',
    userId: 'user-2',
    joinedAt: january,
    leftAt: DateTime(2026, 1, 31),
    archived: true,
  );
  final friend = ListMember(
    id: 'friend',
    listId: trip.id,
    name: 'Second',
    joinedAt: january,
  );
  ListEntry entry(
    String id,
    DateTime date, {
    String listId = 'trip',
    ListEntryKind kind = ListEntryKind.expense,
    int amountPaise = 12000,
  }) => ListEntry(
    id: id,
    listId: listId,
    title: id,
    date: date,
    kind: kind,
    refundOfEntryId: kind == ListEntryKind.refund ? 'bill' : null,
    payerMemberId: first.id,
    originalMinor: 100,
    currencyCode: 'USD',
    rateToInrMicros: 80000000,
    amountPaise: amountPaise,
    updatedAt: date,
  );

  const billShares = [
    ListEntryShare(entryId: 'bill', memberId: 'first', sharePaise: 3000),
    ListEntryShare(entryId: 'bill', memberId: 'second', sharePaise: 5000),
    ListEntryShare(entryId: 'bill', memberId: 'friend', sharePaise: 4000),
  ];

  test('only calendar days through today consume the current budget', () {
    final bill = entry('bill', DateTime(2026, 1, 31, 23, 59));
    int spent(DateTime today) => togetherBudgetSpending(
      month: january,
      today: today,
      memberId: 'user-1',
      partnerId: 'user-2',
      lists: [trip],
      members: [first, second, friend],
      entries: [bill],
      shares: billShares,
    ).spentPaise;
    expect(spent(DateTime(2026, 1, 30, 23, 59)), 0);
    expect(spent(DateTime(2026, 1, 31)), 8000);
  });

  test('unequal shares on an archived trip agree on both phones', () {
    final bill = entry('bill', DateTime(2026, 1, 31, 23, 59));
    final fromFirst = togetherBudgetSpending(
      month: january,
      today: DateTime(2026, 3),
      memberId: 'user-1',
      partnerId: 'user-2',
      lists: [trip],
      members: [first, second, friend],
      entries: [bill],
      shares: billShares,
    );
    final fromSecond = togetherBudgetSpending(
      month: january,
      today: DateTime(2026, 3),
      memberId: 'user-2',
      partnerId: 'user-1',
      lists: [trip],
      members: [
        first.copyWith(isMe: false),
        second.copyWith(isMe: true),
        friend,
      ],
      entries: [bill],
      shares: billShares,
    );
    expect(fromFirst, (
      spentPaise: 8000,
      incomplete: false,
      unlinkedListName: null,
    ));
    expect(fromSecond, fromFirst);
  });

  test('refund counts in its own month with a signed total', () {
    final entries = [
      entry('previous-year', DateTime(2025, 1, 31)),
      entry('bill', DateTime(2026, 1, 31, 23, 59)),
      entry('refund', february, kind: ListEntryKind.refund, amountPaise: 6000),
    ];
    const shares = [
      ...billShares,
      ListEntryShare(
        entryId: 'previous-year',
        memberId: 'first',
        sharePaise: 12000,
      ),
      ListEntryShare(entryId: 'refund', memberId: 'first', sharePaise: 1500),
      ListEntryShare(entryId: 'refund', memberId: 'second', sharePaise: 2500),
      ListEntryShare(entryId: 'refund', memberId: 'friend', sharePaise: 2000),
    ];
    for (final (month, expected) in [(january, 8000), (february, -4000)]) {
      expect(
        togetherBudgetSpending(
          month: month,
          today: DateTime(2026, 3),
          memberId: 'user-1',
          partnerId: 'user-2',
          lists: [trip],
          members: [first, second, friend],
          entries: entries,
          shares: shares,
        ),
        (spentPaise: expected, incomplete: false, unlinkedListName: null),
      );
    }
  });

  test('missing members and kitty shares are unclear', () {
    for (final unclear in [friend.copyWith(isKitty: true), null]) {
      expect(
        togetherBudgetSpending(
          month: january,
          today: DateTime(2026, 3),
          memberId: 'user-1',
          partnerId: 'user-2',
          lists: [trip],
          members: [first.copyWith(clearUserId: true), second, ?unclear],
          entries: [entry('bill', january)],
          shares: billShares,
        ),
        (spentPaise: 8000, incomplete: true, unlinkedListName: null),
      );
    }
  });

  test('the legacy placeholder leaves an unlinked share on both phones', () {
    for (final (mine, theirs) in [('user-1', 'user-2'), ('user-2', 'user-1')]) {
      expect(
        togetherBudgetSpending(
          month: january,
          today: DateTime(2026, 3),
          memberId: mine,
          partnerId: theirs,
          lists: [trip],
          members: [
            first.copyWith(isMe: mine == 'user-1'),
            second.copyWith(userId: 'partner'),
            friend,
          ],
          entries: [entry('bill', january)],
          shares: billShares,
        ),
        (spentPaise: 3000, incomplete: true, unlinkedListName: 'Trip'),
      );
    }
  });

  test('non-split and private lists are ignored', () {
    expect(
      togetherBudgetSpending(
        month: january,
        today: DateTime(2026, 3),
        memberId: 'user-1',
        partnerId: 'user-2',
        lists: [
          trip.copyWith(type: ListType.shopping),
          trip.copyWith(visibility: ListVisibility.private),
        ],
        members: [first, second, friend],
        entries: [entry('bill', january)],
        shares: billShares,
      ),
      (spentPaise: 0, incomplete: false, unlinkedListName: null),
    );
  });
}
