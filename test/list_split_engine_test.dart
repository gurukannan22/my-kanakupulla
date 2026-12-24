import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 16, 10, 0);

  AppList splitList({String currency = 'INR'}) => AppList(
    id: 'trip-1',
    workspaceId: 'me',
    name: 'Bangkok Trip',
    type: ListType.split,
    visibility: ListVisibility.private,
    currency: currency,
    createdAt: now,
    updatedAt: now,
  );

  ListMember member(
    String id,
    String name, {
    int sortOrder = 0,
    bool isMe = false,
    bool isKitty = false,
    String? coupleUnitId,
    String? upiId,
    DateTime? joinedAt,
    DateTime? leftAt,
  }) => ListMember(
    id: id,
    listId: 'trip-1',
    name: name,
    isMe: isMe,
    isKitty: isKitty,
    coupleUnitId: coupleUnitId,
    upiId: upiId,
    joinedAt: joinedAt ?? DateTime(2026, 12, 1),
    leftAt: leftAt,
    sortOrder: sortOrder,
  );

  group('Pure-Dart split engine & rounding', () {
    test('3-way split ₹100.00 breaks remainder tie strictly payer-first', () {
      final m1 = member('m1', 'Leo', sortOrder: 0, isMe: true);
      final m2 = member('m2', 'Arun', sortOrder: 1);
      final m3 = member('m3', 'Divya', sortOrder: 2);
      final all = [m1, m2, m3];

      final payer1 = computeEntryShares(
        entryId: 'e1',
        totalPaise: 10000,
        mode: SplitMode.equal,
        participants: all,
        payerMemberId: m1.id,
      );
      final byId1 = {for (final s in payer1) s.memberId: s.sharePaise};
      expect(byId1, {'m1': 3334, 'm2': 3333, 'm3': 3333});
      expect(payer1.fold<int>(0, (s, x) => s + x.sharePaise), 10000);

      final payer2 = computeEntryShares(
        entryId: 'e2',
        totalPaise: 10000,
        mode: SplitMode.equal,
        participants: all,
        payerMemberId: m2.id,
      );
      final byId2 = {for (final s in payer2) s.memberId: s.sharePaise};
      expect(byId2, {'m1': 3333, 'm2': 3334, 'm3': 3333});
      expect(payer2.fold<int>(0, (s, x) => s + x.sharePaise), 10000);
    });

    test('exact, percent, and shares modes sum identically to totalPaise', () {
      final m1 = member('m1', 'Leo', sortOrder: 0, isMe: true);
      final m2 = member('m2', 'Arun', sortOrder: 1);
      final m3 = member('m3', 'Divya', sortOrder: 2);
      final all = [m1, m2, m3];

      final exact = computeEntryShares(
        entryId: 'ex',
        totalPaise: 400000,
        mode: SplitMode.exact,
        participants: all,
        inputValues: {'m1': 123456, 'm2': 176544, 'm3': 100000},
      );
      expect(exact.firstWhere((s) => s.memberId == 'm1').sharePaise, 123456);
      expect(exact.fold<int>(0, (s, x) => s + x.sharePaise), 400000);

      final percent = computeEntryShares(
        entryId: 'pct',
        totalPaise: 100001,
        mode: SplitMode.percent,
        participants: all,
        payerMemberId: m3.id,
        inputValues: {'m1': 5000, 'm2': 2500, 'm3': 2500},
      );
      expect(percent.fold<int>(0, (s, x) => s + x.sharePaise), 100001);

      final shares = computeEntryShares(
        entryId: 'sh',
        totalPaise: 10000,
        mode: SplitMode.shares,
        participants: all,
        payerMemberId: m1.id,
        inputValues: {'m1': 2, 'm2': 1, 'm3': 1},
      );
      final byId = {for (final s in shares) s.memberId: s.sharePaise};
      expect(byId, {'m1': 5000, 'm2': 2500, 'm3': 2500});
    });

    test('item-level split allocates items, tax 18%, tip, and discount proportionally', () {
      final m1 = member('m1', 'Leo', sortOrder: 0, isMe: true);
      final m2 = member('m2', 'Arun', sortOrder: 1);
      final m3 = member('m3', 'Divya', sortOrder: 2);
      final all = [m1, m2, m3];

      // Items: Pad Thai ₹400 (m1, m2 -> 200 each), Tom Yum ₹200 (m3 -> 200),
      // Mango Rice ₹300 (all -> 100 each). Subtotals: m1=300, m2=300, m3=300 (900).
      // Wait, make unequal: Pad Thai ₹400 (m1 only), Soup ₹200 (m2, m3 -> 100 each).
      // Subtotals: m1=400, m2=100, m3=100 (600).
      // Tax 18% = ₹108, Tip = ₹52, Discount = ₹60 -> net total = ₹700 (70000 paise).
      final items = [
        ListEntryItem(
          id: 'i1',
          entryId: 'e-item',
          name: 'Pad Thai',
          amountPaise: 40000,
          participantMemberIds: ['m1'],
          sortOrder: 0,
        ),
        ListEntryItem(
          id: 'i2',
          entryId: 'e-item',
          name: 'Tom Yum',
          amountPaise: 20000,
          participantMemberIds: ['m2', 'm3'],
          sortOrder: 1,
        ),
      ];
      final shares = computeEntryShares(
        entryId: 'e-item',
        totalPaise: 70000,
        mode: SplitMode.item,
        participants: all,
        payerMemberId: m1.id,
        items: items,
        taxPaise: 10800,
        tipPaise: 5200,
        discountPaise: 6000,
      );
      final byId = {for (final s in shares) s.memberId: s.sharePaise};
      // Ratio 4:1:1 over 70000 -> 46667 (payer gets remainder), 11667, 11666?
      // Exact: 70000*4/6 = 46666.666 (rem 4/6), 70000*1/6 = 11666.666 (rem 4/6).
      // All have equal remainder 4/6, tie break puts payer m1 first, then m2!
      expect(byId['m1']! + byId['m2']! + byId['m3']!, 70000);
      expect(byId['m1'], 46667);
      expect(byId['m2'], 11667);
      expect(byId['m3'], 11666);
    });

    test('multi-currency THB conversion and historical rate lock', () {
      expect(supportedCurrencyCodes, contains('THB'));
      // 1,000.00 THB (100000 satang) @ 2.45 INR/THB -> ₹2,450.00 (245000 paise)
      final inr = convertToInrPaise(
        originalMinor: 100000,
        currencyCode: 'THB',
        rateToInrMicros: parseExchangeRateMicros('2.45')!,
      );
      expect(inr, 245000);
      expect(formatCurrencyMinor('THB', 100000), 'THB 1000.00');
      expect(formatCurrencyMinor('JPY', 5000), 'JPY 5000');

      // Existing entry preserves its historical snapshot even when a new entry uses 2.60.
      final entry1 = ListEntry(
        id: 'e1',
        listId: 'trip-1',
        title: 'Hotel',
        date: now,
        originalMinor: 100000,
        currencyCode: 'THB',
        rateToInrMicros: 2450000,
        amountPaise: inr,
        updatedAt: now,
      );
      final entry2Inr = convertToInrPaise(
        originalMinor: 100000,
        currencyCode: 'THB',
        rateToInrMicros: parseExchangeRateMicros('2.60')!,
      );
      expect(entry1.amountPaise, 245000);
      expect(entry2Inr, 260000);
    });

    test('refund after partial settle-up recomputes exact net balances', () {
      final m1 = member('m1', 'Leo', sortOrder: 0, isMe: true);
      final m2 = member('m2', 'Arun', sortOrder: 1);
      final list = splitList();
      final e1 = ListEntry(
        id: 'e1',
        listId: list.id,
        title: 'Flight',
        date: now,
        payerMemberId: m1.id,
        originalMinor: 100000,
        amountPaise: 100000,
        updatedAt: now,
      );
      final e1Shares = computeEntryShares(
        entryId: e1.id,
        totalPaise: 100000,
        mode: SplitMode.equal,
        participants: [m1, m2],
        payerMemberId: m1.id,
      );
      final partialPay = ListPayment(
        id: 'p1',
        listId: list.id,
        fromMemberId: m2.id,
        toMemberId: m1.id,
        amountPaise: 30000,
        date: now,
        updatedAt: now,
      );
      final refund = ListEntry(
        id: 'r1',
        listId: list.id,
        title: 'Airline fee refund',
        date: now,
        kind: ListEntryKind.refund,
        refundOfEntryId: e1.id,
        payerMemberId: m1.id,
        originalMinor: 20000,
        amountPaise: 20000,
        updatedAt: now,
      );
      final rShares = computeRefundShares(
        refundEntryId: refund.id,
        refundPaise: 20000,
        originalShares: e1Shares,
        members: [m1, m2],
        payerMemberId: m1.id,
      );

      final summary = summarizeSplitList(
        list: list,
        members: [m1, m2],
        entries: [e1, refund],
        shares: [...e1Shares, ...rShares],
        payments: [partialPay],
      );
      // Net spent = ₹800 -> ₹400 each. Arun paid ₹300 -> Arun owes ₹100 (10000 paise).
      expect(summary.totalSpentPaise, 80000);
      expect(summary.myNetPaise, 10000);
      expect(summary.suggestedTransfers.single.fromMemberId, 'm2');
      expect(summary.suggestedTransfers.single.toMemberId, 'm1');
      expect(summary.suggestedTransfers.single.amountPaise, 10000);
    });

    test(
      'kitty surplus and overspend fold to 0 and keep zero-sum member balances',
      () {
        final m1 = member('m1', 'Leo', sortOrder: 0, isMe: true);
        final m2 = member('m2', 'Arun', sortOrder: 1);
        final kitty = member('k1', 'Trip Kitty', sortOrder: 2, isKitty: true);
        final list = splitList();

        // Each contributes ₹500 to kitty (kitty has ₹1,000), kitty pays ₹600 -> ₹400 surplus.
        final p1 = ListPayment(
          id: 'p1',
          listId: list.id,
          fromMemberId: m1.id,
          toMemberId: kitty.id,
          amountPaise: 50000,
          date: now,
          updatedAt: now,
        );
        final p2 = ListPayment(
          id: 'p2',
          listId: list.id,
          fromMemberId: m2.id,
          toMemberId: kitty.id,
          amountPaise: 50000,
          date: now,
          updatedAt: now,
        );
        final e1 = ListEntry(
          id: 'e1',
          listId: list.id,
          title: 'Snacks',
          date: now,
          payerMemberId: kitty.id,
          originalMinor: 60000,
          amountPaise: 60000,
          updatedAt: now,
        );
        final shares1 = computeEntryShares(
          entryId: e1.id,
          totalPaise: 60000,
          mode: SplitMode.equal,
          participants: [m1, m2],
          payerMemberId: kitty.id,
        );
        final surplusSummary = summarizeSplitList(
          list: list,
          members: [m1, m2, kitty],
          entries: [e1],
          shares: shares1,
          payments: [p1, p2],
        );
        final kittySum = surplusSummary.memberBalances.firstWhere(
          (b) => b.member.id == kitty.id,
        );
        expect(kittySum.netPaise, 0);
        expect(
          surplusSummary.memberBalances.fold<int>(0, (s, b) => s + b.netPaise),
          0,
        );

        // Overspend: kitty pays another ₹700 (deficit ₹300).
        final e2 = ListEntry(
          id: 'e2',
          listId: list.id,
          title: 'Cab',
          date: now,
          payerMemberId: kitty.id,
          originalMinor: 70000,
          amountPaise: 70000,
          updatedAt: now,
        );
        final shares2 = computeEntryShares(
          entryId: e2.id,
          totalPaise: 70000,
          mode: SplitMode.equal,
          participants: [m1, m2],
          payerMemberId: kitty.id,
        );
        final deficitSummary = summarizeSplitList(
          list: list,
          members: [m1, m2, kitty],
          entries: [e1, e2],
          shares: [...shares1, ...shares2],
          payments: [p1, p2],
        );
        expect(
          deficitSummary.memberBalances
              .firstWhere((b) => b.member.id == kitty.id)
              .netPaise,
          0,
        );
        expect(
          deficitSummary.memberBalances.fold<int>(0, (s, b) => s + b.netPaise),
          0,
        );
      },
    );

    test(
      'couple units merge balances and suppress internal couple transfers',
      () {
        final spouseA = member(
          'm1',
          'Leo',
          sortOrder: 0,
          isMe: true,
          coupleUnitId: 'leo-maya',
          upiId: 'leo@okaxis',
        );
        final spouseB = member(
          'm2',
          'Maya',
          sortOrder: 1,
          coupleUnitId: 'leo-maya',
        );
        final friend = member('m3', 'Arun', sortOrder: 2);
        final list = splitList();

        // Spouse A pays ₹1,500 split 3 ways (₹500 each): A +₹1000, B -₹500, Arun -₹500.
        // Household unit nets +₹500; Arun owes ₹500 directly to unit, zero A<->B transfer.
        final e1 = ListEntry(
          id: 'e1',
          listId: list.id,
          title: 'Villa',
          date: now,
          payerMemberId: spouseA.id,
          originalMinor: 150000,
          amountPaise: 150000,
          updatedAt: now,
        );
        final shares = computeEntryShares(
          entryId: e1.id,
          totalPaise: 150000,
          mode: SplitMode.equal,
          participants: [spouseA, spouseB, friend],
          payerMemberId: spouseA.id,
        );
        final summary = summarizeSplitList(
          list: list,
          members: [spouseA, spouseB, friend],
          entries: [e1],
          shares: shares,
          payments: const [],
        );
        expect(summary.suggestedTransfers, hasLength(1));
        final t = summary.suggestedTransfers.single;
        expect(t.fromMemberId, friend.id);
        expect(t.toMemberId, spouseA.id);
        expect(t.toLabel, 'Leo & Maya');
        expect(t.toUpiId, 'leo@okaxis');
        expect(t.amountPaise, 50000);
      },
    );

    test('join/left dates filter eligible members for new entries without mutating old entries', () {
      final m1 = member(
        'm1',
        'Leo',
        sortOrder: 0,
        isMe: true,
        joinedAt: DateTime(2026, 12, 1),
      );
      final m2 = member(
        'm2',
        'Arun',
        sortOrder: 1,
        joinedAt: DateTime(2026, 12, 3),
        leftAt: DateTime(2026, 12, 5),
      );
      expect(
        eligibleMembersForDate([
          m1,
          m2,
        ], DateTime(2026, 12, 2)).map((m) => m.id),
        ['m1'],
      );
      expect(
        eligibleMembersForDate([
          m1,
          m2,
        ], DateTime(2026, 12, 4)).map((m) => m.id),
        ['m1', 'm2'],
      );
      expect(
        eligibleMembersForDate([
          m1,
          m2,
        ], DateTime(2026, 12, 6)).map((m) => m.id),
        ['m1'],
      );
    });

    test('unassigned payer flags Payer needed without crashing settle up', () {
      final m1 = member('m1', 'Leo', sortOrder: 0, isMe: true);
      final m2 = member('m2', 'Arun', sortOrder: 1);
      final list = splitList();
      final unassigned = ListEntry(
        id: 'e-u',
        listId: list.id,
        title: 'Unknown payer',
        date: now,
        payerMemberId: null,
        originalMinor: 50000,
        amountPaise: 50000,
        updatedAt: now,
      );
      final summary = summarizeSplitList(
        list: list,
        members: [m1, m2],
        entries: [unassigned],
        shares: const [],
        payments: const [],
      );
      expect(summary.hasUnassignedPayers, isTrue);
      expect(summary.unassignedEntries, hasLength(1));
      expect(summary.isSettled, isFalse);
      expect(summary.totalSpentPaise, 0);
    });
  });
}
