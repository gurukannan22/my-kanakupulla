import 'lists.dart';

enum ListEntryKind { expense, refund }

enum SplitMode { equal, exact, percent, shares, item }

class ListMember {
  const ListMember({
    required this.id,
    required this.listId,
    required this.name,
    this.upiId,
    this.userId,
    this.isMe = false,
    this.isKitty = false,
    this.coupleUnitId,
    required this.joinedAt,
    this.leftAt,
    this.sortOrder = 0,
    this.archived = false,
  });

  /// The name for the owner of the book when no real name is known.
  static const unnamedMe = 'Me';

  final String id;
  final String listId;
  final String name;
  final String? upiId;
  final String? userId;
  final bool isMe;
  final bool isKitty;
  final String? coupleUnitId;
  final DateTime joinedAt;
  final DateTime? leftAt;
  final int sortOrder;
  final bool archived;

  /// Legacy Together migration used 'partner' when no account was known.
  String? get accountUserId => userId == 'partner' ? null : userId;

  /// The name with a mark for the owner of the book, for pickers.
  String get label => isMe && name != unnamedMe ? '$name (You)' : name;

  bool isActiveOn(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    final joined = DateTime(joinedAt.year, joinedAt.month, joinedAt.day);
    if (day.isBefore(joined)) return false;
    if (leftAt != null) {
      final left = DateTime(leftAt!.year, leftAt!.month, leftAt!.day);
      if (day.isAfter(left)) return false;
    }
    return true;
  }

  ListMember copyWith({
    String? name,
    String? upiId,
    bool clearUpiId = false,
    String? userId,
    bool clearUserId = false,
    bool? isMe,
    bool? isKitty,
    String? coupleUnitId,
    bool clearCoupleUnitId = false,
    DateTime? joinedAt,
    DateTime? leftAt,
    bool clearLeftAt = false,
    int? sortOrder,
    bool? archived,
  }) => ListMember(
    id: id,
    listId: listId,
    name: name ?? this.name,
    upiId: clearUpiId ? null : (upiId ?? this.upiId),
    userId: clearUserId ? null : (userId ?? this.userId),
    isMe: isMe ?? this.isMe,
    isKitty: isKitty ?? this.isKitty,
    coupleUnitId: clearCoupleUnitId
        ? null
        : (coupleUnitId ?? this.coupleUnitId),
    joinedAt: joinedAt ?? this.joinedAt,
    leftAt: clearLeftAt ? null : (leftAt ?? this.leftAt),
    sortOrder: sortOrder ?? this.sortOrder,
    archived: archived ?? this.archived,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'listId': listId,
    'name': name,
    if (upiId != null && upiId!.isNotEmpty) 'upiId': upiId,
    if (userId != null && userId!.isNotEmpty) 'userId': userId,
    if (isMe) 'isMe': true,
    if (isKitty) 'isKitty': true,
    if (coupleUnitId != null && coupleUnitId!.isNotEmpty)
      'coupleUnitId': coupleUnitId,
    'joinedAt': joinedAt.toIso8601String(),
    if (leftAt != null) 'leftAt': leftAt!.toIso8601String(),
    'sortOrder': sortOrder,
    if (archived) 'archived': true,
  };

  factory ListMember.fromJson(Map<String, dynamic> j) => ListMember(
    id: (j['id'] ?? '').toString(),
    listId: (j['listId'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    upiId: j['upiId'] as String?,
    userId: j['userId'] as String?,
    isMe: j['isMe'] == true,
    isKitty: j['isKitty'] == true,
    coupleUnitId: j['coupleUnitId'] as String?,
    joinedAt:
        DateTime.tryParse((j['joinedAt'] ?? '').toString()) ?? DateTime.now(),
    leftAt: DateTime.tryParse((j['leftAt'] ?? '').toString()),
    sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
    archived: j['archived'] == true,
  );
}

class ListEntry {
  const ListEntry({
    required this.id,
    required this.listId,
    required this.title,
    required this.date,
    this.category = 'Other',
    this.note = '',
    this.kind = ListEntryKind.expense,
    this.refundOfEntryId,
    this.payerMemberId,
    required this.originalMinor,
    this.currencyCode = 'INR',
    this.rateToInrMicros = 1000000,
    required this.amountPaise,
    this.splitMode = SplitMode.equal,
    this.taxPaise = 0,
    this.tipPaise = 0,
    this.discountPaise = 0,
    this.linkedTransactionId,
    this.linkedPlannerItemId,
    this.occurrenceKey,
    required this.updatedAt,
  }) : assert(originalMinor > 0),
       assert(rateToInrMicros > 0),
       assert(amountPaise > 0),
       assert(taxPaise >= 0),
       assert(tipPaise >= 0),
       assert(discountPaise >= 0);

  final String id;
  final String listId;
  final String title;
  final DateTime date;
  final String category;
  final String note;
  final ListEntryKind kind;
  final String? refundOfEntryId;
  final String? payerMemberId;
  final int originalMinor;
  final String currencyCode;
  final int rateToInrMicros;
  final int amountPaise;
  final SplitMode splitMode;
  final int taxPaise;
  final int tipPaise;
  final int discountPaise;
  final String? linkedTransactionId;
  final String? linkedPlannerItemId;
  final String? occurrenceKey;
  final DateTime updatedAt;

  bool get isRefund => kind == ListEntryKind.refund;
  bool get needsPayer => payerMemberId == null || payerMemberId!.isEmpty;

  ListEntry copyWith({
    String? title,
    DateTime? date,
    String? category,
    String? note,
    ListEntryKind? kind,
    String? refundOfEntryId,
    bool clearRefundOfEntryId = false,
    String? payerMemberId,
    bool clearPayerMemberId = false,
    int? originalMinor,
    String? currencyCode,
    int? rateToInrMicros,
    int? amountPaise,
    SplitMode? splitMode,
    int? taxPaise,
    int? tipPaise,
    int? discountPaise,
    String? linkedTransactionId,
    bool clearLinkedTransactionId = false,
    String? linkedPlannerItemId,
    String? occurrenceKey,
    DateTime? updatedAt,
  }) => ListEntry(
    id: id,
    listId: listId,
    title: title ?? this.title,
    date: date ?? this.date,
    category: category ?? this.category,
    note: note ?? this.note,
    kind: kind ?? this.kind,
    refundOfEntryId: clearRefundOfEntryId
        ? null
        : (refundOfEntryId ?? this.refundOfEntryId),
    payerMemberId: clearPayerMemberId
        ? null
        : (payerMemberId ?? this.payerMemberId),
    originalMinor: originalMinor ?? this.originalMinor,
    currencyCode: currencyCode ?? this.currencyCode,
    rateToInrMicros: rateToInrMicros ?? this.rateToInrMicros,
    amountPaise: amountPaise ?? this.amountPaise,
    splitMode: splitMode ?? this.splitMode,
    taxPaise: taxPaise ?? this.taxPaise,
    tipPaise: tipPaise ?? this.tipPaise,
    discountPaise: discountPaise ?? this.discountPaise,
    linkedTransactionId: clearLinkedTransactionId
        ? null
        : (linkedTransactionId ?? this.linkedTransactionId),
    linkedPlannerItemId: linkedPlannerItemId ?? this.linkedPlannerItemId,
    occurrenceKey: occurrenceKey ?? this.occurrenceKey,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'listId': listId,
    'title': title,
    'date': date.toIso8601String(),
    if (category.isNotEmpty) 'category': category,
    if (note.isNotEmpty) 'note': note,
    'kind': kind.name,
    if (refundOfEntryId != null) 'refundOfEntryId': refundOfEntryId,
    if (payerMemberId != null) 'payerMemberId': payerMemberId,
    'originalMinor': originalMinor,
    'currencyCode': currencyCode,
    'rateToInrMicros': rateToInrMicros,
    'amountPaise': amountPaise,
    'splitMode': splitMode.name,
    if (taxPaise != 0) 'taxPaise': taxPaise,
    if (tipPaise != 0) 'tipPaise': tipPaise,
    if (discountPaise != 0) 'discountPaise': discountPaise,
    if (linkedTransactionId != null) 'linkedTransactionId': linkedTransactionId,
    if (linkedPlannerItemId != null) 'linkedPlannerItemId': linkedPlannerItemId,
    if (occurrenceKey != null) 'occurrenceKey': occurrenceKey,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ListEntry.fromJson(Map<String, dynamic> j) => ListEntry(
    id: (j['id'] ?? '').toString(),
    listId: (j['listId'] ?? '').toString(),
    title: (j['title'] ?? '').toString(),
    date: DateTime.tryParse((j['date'] ?? '').toString()) ?? DateTime.now(),
    category: (j['category'] ?? 'Other').toString(),
    note: (j['note'] ?? '').toString(),
    kind: ListEntryKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => ListEntryKind.expense,
    ),
    refundOfEntryId: j['refundOfEntryId'] as String?,
    payerMemberId: j['payerMemberId'] as String?,
    originalMinor: (j['originalMinor'] as num?)?.toInt() ?? 1,
    currencyCode: (j['currencyCode'] ?? 'INR').toString(),
    rateToInrMicros: (j['rateToInrMicros'] as num?)?.toInt() ?? 1000000,
    amountPaise: (j['amountPaise'] as num?)?.toInt() ?? 1,
    splitMode: SplitMode.values.firstWhere(
      (m) => m.name == j['splitMode'],
      orElse: () => SplitMode.equal,
    ),
    taxPaise: (j['taxPaise'] as num?)?.toInt() ?? 0,
    tipPaise: (j['tipPaise'] as num?)?.toInt() ?? 0,
    discountPaise: (j['discountPaise'] as num?)?.toInt() ?? 0,
    linkedTransactionId: j['linkedTransactionId'] as String?,
    linkedPlannerItemId: j['linkedPlannerItemId'] as String?,
    occurrenceKey: j['occurrenceKey'] as String?,
    updatedAt:
        DateTime.tryParse((j['updatedAt'] ?? '').toString()) ?? DateTime.now(),
  );
}

class ListEntryItem {
  ListEntryItem({
    required this.id,
    required this.entryId,
    required this.name,
    required this.amountPaise,
    List<String> participantMemberIds = const [],
    this.sortOrder = 0,
  }) : assert(amountPaise >= 0),
       participantMemberIds = List.unmodifiable(participantMemberIds);

  final String id;
  final String entryId;
  final String name;
  final int amountPaise;
  final List<String> participantMemberIds;
  final int sortOrder;

  Map<String, dynamic> toJson() => {
    'id': id,
    'entryId': entryId,
    'name': name,
    'amountPaise': amountPaise,
    'participantMemberIds': participantMemberIds,
    'sortOrder': sortOrder,
  };

  factory ListEntryItem.fromJson(Map<String, dynamic> j) => ListEntryItem(
    id: (j['id'] ?? '').toString(),
    entryId: (j['entryId'] ?? '').toString(),
    name: (j['name'] ?? '').toString(),
    amountPaise: (j['amountPaise'] as num?)?.toInt() ?? 0,
    participantMemberIds: List<String>.from(
      (j['participantMemberIds'] as List?) ?? const [],
    ),
    sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
  );
}

class ListEntryShare {
  const ListEntryShare({
    required this.entryId,
    required this.memberId,
    required this.sharePaise,
    this.inputValue = 0,
    this.included = true,
  }) : assert(sharePaise >= 0);

  final String entryId;
  final String memberId;
  final int sharePaise;
  final int inputValue;
  final bool included;

  ListEntryShare copyWith({int? sharePaise, int? inputValue, bool? included}) =>
      ListEntryShare(
        entryId: entryId,
        memberId: memberId,
        sharePaise: sharePaise ?? this.sharePaise,
        inputValue: inputValue ?? this.inputValue,
        included: included ?? this.included,
      );

  Map<String, dynamic> toJson() => {
    'entryId': entryId,
    'memberId': memberId,
    'sharePaise': sharePaise,
    'inputValue': inputValue,
    if (!included) 'included': false,
  };

  factory ListEntryShare.fromJson(Map<String, dynamic> j) => ListEntryShare(
    entryId: (j['entryId'] ?? '').toString(),
    memberId: (j['memberId'] ?? '').toString(),
    sharePaise: (j['sharePaise'] as num?)?.toInt() ?? 0,
    inputValue: (j['inputValue'] as num?)?.toInt() ?? 0,
    included: j['included'] != false,
  );
}

class ListPayment {
  const ListPayment({
    required this.id,
    required this.listId,
    required this.fromMemberId,
    required this.toMemberId,
    required this.amountPaise,
    required this.date,
    this.note = '',
    this.linkedTransactionId,
    required this.updatedAt,
  }) : assert(fromMemberId != toMemberId),
       assert(amountPaise > 0);

  final String id;
  final String listId;
  final String fromMemberId;
  final String toMemberId;
  final int amountPaise;
  final DateTime date;
  final String note;
  final String? linkedTransactionId;
  final DateTime updatedAt;

  ListPayment copyWith({
    int? amountPaise,
    DateTime? date,
    String? note,
    String? linkedTransactionId,
    bool clearLinkedTransactionId = false,
    DateTime? updatedAt,
  }) => ListPayment(
    id: id,
    listId: listId,
    fromMemberId: fromMemberId,
    toMemberId: toMemberId,
    amountPaise: amountPaise ?? this.amountPaise,
    date: date ?? this.date,
    note: note ?? this.note,
    linkedTransactionId: clearLinkedTransactionId
        ? null
        : (linkedTransactionId ?? this.linkedTransactionId),
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'listId': listId,
    'fromMemberId': fromMemberId,
    'toMemberId': toMemberId,
    'amountPaise': amountPaise,
    'date': date.toIso8601String(),
    if (note.isNotEmpty) 'note': note,
    if (linkedTransactionId != null) 'linkedTransactionId': linkedTransactionId,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ListPayment.fromJson(Map<String, dynamic> j) => ListPayment(
    id: (j['id'] ?? '').toString(),
    listId: (j['listId'] ?? '').toString(),
    fromMemberId: (j['fromMemberId'] ?? '').toString(),
    toMemberId: (j['toMemberId'] ?? '').toString(),
    amountPaise: (j['amountPaise'] as num?)?.toInt() ?? 1,
    date: DateTime.tryParse((j['date'] ?? '').toString()) ?? DateTime.now(),
    note: (j['note'] ?? '').toString(),
    linkedTransactionId: j['linkedTransactionId'] as String?,
    updatedAt:
        DateTime.tryParse((j['updatedAt'] ?? '').toString()) ?? DateTime.now(),
  );
}

class MemberBalanceSummary {
  const MemberBalanceSummary({
    required this.member,
    required this.paidPaise,
    required this.sharePaise,
    required this.settledNetPaise,
    required this.rawNetPaise,
    required this.netPaise,
  });

  final ListMember member;
  final int paidPaise;
  final int sharePaise;

  /// Payments sent minus payments received (`> 0` means sent money to reduce debt).
  final int settledNetPaise;

  /// Direct balance before kitty folding.
  final int rawNetPaise;

  /// Effective balance after kitty folding (`> 0` owed, `< 0` owes, `0` for kitty).
  final int netPaise;
}

class SuggestedTransfer {
  const SuggestedTransfer({
    required this.fromMemberId,
    required this.toMemberId,
    required this.fromLabel,
    required this.toLabel,
    required this.amountPaise,
    this.toUpiId,
  });

  final String fromMemberId;
  final String toMemberId;
  final String fromLabel;
  final String toLabel;
  final int amountPaise;
  final String? toUpiId;
}

class SplitListSummary {
  const SplitListSummary({
    required this.list,
    required this.totalSpentPaise,
    required this.mySharePaise,
    required this.myNetPaise,
    required this.unassignedEntries,
    required this.memberBalances,
    required this.suggestedTransfers,
  });

  final AppList list;
  final int totalSpentPaise;
  final int mySharePaise;
  final int myNetPaise;
  final List<ListEntry> unassignedEntries;
  final List<MemberBalanceSummary> memberBalances;
  final List<SuggestedTransfer> suggestedTransfers;

  bool get hasUnassignedPayers => unassignedEntries.isNotEmpty;
  bool get isSettled =>
      !hasUnassignedPayers &&
      suggestedTransfers.isEmpty &&
      memberBalances.every((b) => b.netPaise == 0);
}

/// Orders [members] deterministically with [payerMemberId] first, then by
/// `sortOrder`, then `id`.
List<ListMember> orderParticipantsPayerFirst(
  Iterable<ListMember> members, {
  String? payerMemberId,
}) {
  final list = members.toList()
    ..sort((a, b) {
      final aPayer = payerMemberId != null && a.id == payerMemberId;
      final bPayer = payerMemberId != null && b.id == payerMemberId;
      if (aPayer != bPayer) return aPayer ? -1 : 1;
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });
  return list;
}

/// Members eligible for a new entry on [entryDate] (excludes archived and kitty
/// by default unless [includeKitty] is true).
List<ListMember> eligibleMembersForDate(
  Iterable<ListMember> members,
  DateTime entryDate, {
  bool includeKitty = false,
}) {
  final result =
      members
          .where(
            (m) =>
                !m.archived &&
                (includeKitty || !m.isKitty) &&
                m.isActiveOn(entryDate),
          )
          .toList()
        ..sort((a, b) {
          final byOrder = a.sortOrder.compareTo(b.sortOrder);
          return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
        });
  return result;
}

/// Allocates [totalPaise] across [participants] by non-negative integer
/// [weights] using largest-remainder rounding, breaking ties payer-first,
/// then `sortOrder`, then `id`.
Map<String, int> allocateByWeights({
  required int totalPaise,
  required List<ListMember> participants,
  required Map<String, int> weights,
  String? payerMemberId,
}) {
  if (totalPaise < 0) {
    throw ArgumentError('totalPaise cannot be negative: $totalPaise');
  }
  final ordered = orderParticipantsPayerFirst(
    participants,
    payerMemberId: payerMemberId,
  );
  if (ordered.isEmpty) {
    if (totalPaise == 0) return const {};
    throw ArgumentError('At least one participant is required.');
  }
  final totalBig = BigInt.from(totalPaise);
  final weightMap = <String, int>{
    for (final m in ordered) m.id: weights[m.id] ?? 0,
  };
  for (final w in weightMap.values) {
    if (w < 0) throw ArgumentError('Negative weight is not allowed: $w');
  }
  final sumWeights = weightMap.values.fold<int>(0, (s, w) => s + w);
  if (sumWeights <= 0) {
    if (totalPaise == 0) return {for (final m in ordered) m.id: 0};
    throw ArgumentError('Sum of participant weights must be positive.');
  }

  final sumBig = BigInt.from(sumWeights);
  final shares = <String, int>{};
  final remainders = <String, BigInt>{};
  var allocated = 0;

  for (final m in ordered) {
    final prod = totalBig * BigInt.from(weightMap[m.id]!);
    final floorVal = (prod ~/ sumBig).toInt();
    shares[m.id] = floorVal;
    remainders[m.id] = prod % sumBig;
    allocated += floorVal;
  }

  final left = totalPaise - allocated;
  if (left > 0) {
    final eligibleForRem = ordered.where((m) => weightMap[m.id]! > 0).toList()
      ..sort((a, b) {
        final byRem = remainders[b.id]!.compareTo(remainders[a.id]!);
        if (byRem != 0) return byRem;
        final aPayer = payerMemberId != null && a.id == payerMemberId;
        final bPayer = payerMemberId != null && b.id == payerMemberId;
        if (aPayer != bPayer) return aPayer ? -1 : 1;
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });
    for (var i = 0; i < left; i++) {
      final target = eligibleForRem[i % eligibleForRem.length];
      shares[target.id] = shares[target.id]! + 1;
    }
  }
  return shares;
}

/// Computes `ListEntryShare` rows for [entryId] across [participants] in
/// [mode]. Guaranteed `sum(sharePaise) == totalPaise`.
List<ListEntryShare> computeEntryShares({
  required String entryId,
  required int totalPaise,
  required SplitMode mode,
  required List<ListMember> participants,
  String? payerMemberId,
  Map<String, int> inputValues = const {},
  List<ListEntryItem> items = const [],
  int taxPaise = 0,
  int tipPaise = 0,
  int discountPaise = 0,
}) {
  if (participants.isEmpty) {
    throw ArgumentError('Select at least one participant.');
  }
  final ordered = orderParticipantsPayerFirst(
    participants,
    payerMemberId: payerMemberId,
  );
  switch (mode) {
    case SplitMode.equal:
      final weights = {for (final m in ordered) m.id: 1};
      final map = allocateByWeights(
        totalPaise: totalPaise,
        participants: ordered,
        weights: weights,
        payerMemberId: payerMemberId,
      );
      return [
        for (final m in ordered)
          ListEntryShare(
            entryId: entryId,
            memberId: m.id,
            sharePaise: map[m.id]!,
            inputValue: 1,
          ),
      ];

    case SplitMode.shares:
      final weights = <String, int>{
        for (final m in ordered) m.id: inputValues[m.id] ?? 0,
      };
      final map = allocateByWeights(
        totalPaise: totalPaise,
        participants: ordered,
        weights: weights,
        payerMemberId: payerMemberId,
      );
      return [
        for (final m in ordered)
          ListEntryShare(
            entryId: entryId,
            memberId: m.id,
            sharePaise: map[m.id]!,
            inputValue: weights[m.id]!,
            included: weights[m.id]! > 0,
          ),
      ];

    case SplitMode.percent:
      final bps = <String, int>{
        for (final m in ordered) m.id: inputValues[m.id] ?? 0,
      };
      final totalBps = bps.values.fold<int>(0, (s, v) => s + v);
      if (totalBps != 10000) {
        throw ArgumentError(
          'Percentages must sum to 100% (10000 bps), got $totalBps.',
        );
      }
      final map = allocateByWeights(
        totalPaise: totalPaise,
        participants: ordered,
        weights: bps,
        payerMemberId: payerMemberId,
      );
      return [
        for (final m in ordered)
          ListEntryShare(
            entryId: entryId,
            memberId: m.id,
            sharePaise: map[m.id]!,
            inputValue: bps[m.id]!,
            included: bps[m.id]! > 0,
          ),
      ];

    case SplitMode.exact:
      final exactMap = <String, int>{
        for (final m in ordered) m.id: inputValues[m.id] ?? 0,
      };
      for (final v in exactMap.values) {
        if (v < 0) throw ArgumentError('Exact shares cannot be negative.');
      }
      final sum = exactMap.values.fold<int>(0, (s, v) => s + v);
      if (sum != totalPaise) {
        throw ArgumentError(
          'Exact shares ($sum) must equal total ($totalPaise).',
        );
      }
      return [
        for (final m in ordered)
          ListEntryShare(
            entryId: entryId,
            memberId: m.id,
            sharePaise: exactMap[m.id]!,
            inputValue: exactMap[m.id]!,
            included: exactMap[m.id]! > 0,
          ),
      ];

    case SplitMode.item:
      if (items.isEmpty) {
        throw ArgumentError('Add at least one item for item-level split.');
      }
      final memberById = {for (final m in ordered) m.id: m};
      final subtotals = <String, int>{for (final m in ordered) m.id: 0};
      var itemsSum = 0;

      for (final item in items) {
        itemsSum += item.amountPaise;
        final tagged = [
          for (final id in item.participantMemberIds)
            if (memberById.containsKey(id)) memberById[id]!,
        ];
        final itemParticipants = tagged.isEmpty ? ordered : tagged;
        final itemSplit = allocateByWeights(
          totalPaise: item.amountPaise,
          participants: itemParticipants,
          weights: {for (final m in itemParticipants) m.id: 1},
          payerMemberId: payerMemberId,
        );
        for (final e in itemSplit.entries) {
          subtotals[e.key] = (subtotals[e.key] ?? 0) + e.value;
        }
      }

      final fallbackWeights = itemsSum > 0
          ? subtotals
          : {for (final m in ordered) m.id: 1};

      // When totalPaise equals itemsSum + taxPaise + tipPaise - discountPaise
      // (or when a currency/forex amount overrides totalPaise), spread
      // `totalPaise` proportionally over the item subtotals directly so even
      // net negative discounts produce exact non-negative member shares.
      final expectedFromItems = itemsSum + taxPaise + tipPaise - discountPaise;
      if (expectedFromItems < 0) {
        throw ArgumentError('Discount exceeds items total plus tax and tip.');
      }
      final allocated = allocateByWeights(
        totalPaise: totalPaise,
        participants: ordered,
        weights: fallbackWeights,
        payerMemberId: payerMemberId,
      );
      return [
        for (final m in ordered)
          ListEntryShare(
            entryId: entryId,
            memberId: m.id,
            sharePaise: allocated[m.id]!,
            inputValue: subtotals[m.id] ?? 0,
            included: allocated[m.id]! > 0 || (subtotals[m.id] ?? 0) > 0,
          ),
      ];
  }
}

/// Allocates [refundPaise] proportionally using [originalShares], breaking ties
/// payer-first.
List<ListEntryShare> computeRefundShares({
  required String refundEntryId,
  required int refundPaise,
  required List<ListEntryShare> originalShares,
  required List<ListMember> members,
  String? payerMemberId,
}) {
  final memberMap = {for (final m in members) m.id: m};
  final participants = [
    for (final s in originalShares)
      if (s.sharePaise > 0 && memberMap.containsKey(s.memberId))
        memberMap[s.memberId]!,
  ];
  if (participants.isEmpty) {
    throw ArgumentError('Original entry has no positive shares to refund.');
  }
  final weights = {
    for (final s in originalShares)
      if (s.sharePaise > 0 && memberMap.containsKey(s.memberId))
        s.memberId: s.sharePaise,
  };
  final map = allocateByWeights(
    totalPaise: refundPaise,
    participants: participants,
    weights: weights,
    payerMemberId: payerMemberId,
  );
  return [
    for (final m in participants)
      ListEntryShare(
        entryId: refundEntryId,
        memberId: m.id,
        sharePaise: map[m.id]!,
        inputValue: weights[m.id]!,
      ),
  ];
}

/// Summarizes member balances and computes greedy minimum settlement transfers
/// with integer-paisa exactness, kitty folding, and couple-unit grouping.
SplitListSummary summarizeSplitList({
  required AppList list,
  required List<ListMember> members,
  required List<ListEntry> entries,
  required List<ListEntryShare> shares,
  required List<ListPayment> payments,
}) {
  final sortedMembers = [...members]
    ..sort((a, b) {
      final byOrder = a.sortOrder.compareTo(b.sortOrder);
      return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
    });
  final memberById = {for (final m in sortedMembers) m.id: m};
  final paid = <String, int>{for (final m in sortedMembers) m.id: 0};
  final shareTotal = <String, int>{for (final m in sortedMembers) m.id: 0};
  final settledNet = <String, int>{for (final m in sortedMembers) m.id: 0};

  final sharesByEntry = <String, List<ListEntryShare>>{};
  for (final s in shares) {
    sharesByEntry.putIfAbsent(s.entryId, () => []).add(s);
  }

  var totalSpent = 0;
  var myShareTotal = 0;
  final unassigned = <ListEntry>[];

  for (final entry in entries) {
    if (entry.listId != list.id) continue;
    if (entry.needsPayer || !memberById.containsKey(entry.payerMemberId)) {
      unassigned.add(entry);
      continue;
    }
    final payerId = entry.payerMemberId!;
    final entryShares = sharesByEntry[entry.id] ?? const <ListEntryShare>[];

    if (entry.kind == ListEntryKind.expense) {
      totalSpent += entry.amountPaise;
      paid[payerId] = (paid[payerId] ?? 0) + entry.amountPaise;
      for (final s in entryShares) {
        if (!memberById.containsKey(s.memberId)) continue;
        shareTotal[s.memberId] = (shareTotal[s.memberId] ?? 0) + s.sharePaise;
        if (memberById[s.memberId]!.isMe) myShareTotal += s.sharePaise;
      }
    } else {
      totalSpent -= entry.amountPaise;
      paid[payerId] = (paid[payerId] ?? 0) - entry.amountPaise;
      for (final s in entryShares) {
        if (!memberById.containsKey(s.memberId)) continue;
        shareTotal[s.memberId] = (shareTotal[s.memberId] ?? 0) - s.sharePaise;
        if (memberById[s.memberId]!.isMe) myShareTotal -= s.sharePaise;
      }
    }
  }

  for (final p in payments) {
    if (p.listId != list.id) continue;
    if (!memberById.containsKey(p.fromMemberId) ||
        !memberById.containsKey(p.toMemberId)) {
      continue;
    }
    settledNet[p.fromMemberId] =
        (settledNet[p.fromMemberId] ?? 0) + p.amountPaise;
    settledNet[p.toMemberId] = (settledNet[p.toMemberId] ?? 0) - p.amountPaise;
  }

  final rawNet = <String, int>{
    for (final m in sortedMembers)
      m.id:
          (paid[m.id] ?? 0) - (shareTotal[m.id] ?? 0) + (settledNet[m.id] ?? 0),
  };

  // Fold kitty surplus/deficit into non-kitty members so kitty nets to 0.
  final effectiveNet = Map<String, int>.from(rawNet);
  final nonKitty = sortedMembers.where((m) => !m.isKitty).toList();
  for (final kitty in sortedMembers.where((m) => m.isKitty)) {
    final kittyBal = effectiveNet[kitty.id] ?? 0;
    if (kittyBal == 0 || nonKitty.isEmpty) continue;

    final contribs = <String, int>{
      for (final m in nonKitty)
        m.id: payments
            .where(
              (p) =>
                  p.listId == list.id &&
                  p.fromMemberId == m.id &&
                  p.toMemberId == kitty.id,
            )
            .fold<int>(0, (s, p) => s + p.amountPaise),
    };
    final hasContribs = contribs.values.any((v) => v > 0);
    final weights = hasContribs
        ? contribs
        : {for (final m in nonKitty) m.id: 1};

    final parts = allocateByWeights(
      totalPaise: kittyBal.abs(),
      participants: nonKitty,
      weights: weights,
    );
    for (final e in parts.entries) {
      effectiveNet[e.key] =
          (effectiveNet[e.key] ?? 0) + (kittyBal > 0 ? e.value : -e.value);
    }
    effectiveNet[kitty.id] = 0;
  }

  final summaries = [
    for (final m in sortedMembers)
      MemberBalanceSummary(
        member: m,
        paidPaise: paid[m.id] ?? 0,
        sharePaise: shareTotal[m.id] ?? 0,
        settledNetPaise: settledNet[m.id] ?? 0,
        rawNetPaise: rawNet[m.id] ?? 0,
        netPaise: effectiveNet[m.id] ?? 0,
      ),
  ];

  final mySummary = summaries.where((s) => s.member.isMe).firstOrNull;
  final transfers = _greedySettleUp(nonKitty, effectiveNet);

  return SplitListSummary(
    list: list,
    totalSpentPaise: totalSpent,
    mySharePaise: myShareTotal,
    myNetPaise: mySummary?.netPaise ?? 0,
    unassignedEntries: List.unmodifiable(unassigned),
    memberBalances: List.unmodifiable(summaries),
    suggestedTransfers: List.unmodifiable(transfers),
  );
}

List<SuggestedTransfer> _greedySettleUp(
  List<ListMember> nonKitty,
  Map<String, int> netByMember,
) {
  if (nonKitty.isEmpty) return const [];
  // Merge members sharing a non-empty coupleUnitId into one settlement unit.
  final units = <_SettleUnit>[];
  final byUnitKey = <String, List<ListMember>>{};
  for (final m in nonKitty) {
    final key = (m.coupleUnitId ?? '').trim().isNotEmpty
        ? 'unit:${m.coupleUnitId!.trim()}'
        : 'member:${m.id}';
    byUnitKey.putIfAbsent(key, () => []).add(m);
  }
  for (final group in byUnitKey.values) {
    final net = group.fold<int>(0, (s, m) => s + (netByMember[m.id] ?? 0));
    if (net == 0) continue;
    final rep = group.firstWhere((m) => m.isMe, orElse: () => group.first);
    final label = group.length == 1
        ? rep.name
        : group.map((m) => m.name).join(' & ');
    final withUpi = group
        .where((m) => (m.upiId ?? '').trim().isNotEmpty)
        .firstOrNull;
    units.add(
      _SettleUnit(
        representative: rep,
        label: label,
        upiId: (withUpi?.upiId ?? '').trim().isEmpty
            ? null
            : withUpi!.upiId!.trim(),
        balance: net,
      ),
    );
  }

  final creditors = units.where((u) => u.balance > 0).toList()
    ..sort((a, b) {
      final byAmt = b.balance.compareTo(a.balance);
      return byAmt != 0
          ? byAmt
          : a.representative.sortOrder.compareTo(b.representative.sortOrder);
    });
  final debtors = units.where((u) => u.balance < 0).toList()
    ..sort((a, b) {
      final byAmt = a.balance.compareTo(b.balance); // most negative first
      return byAmt != 0
          ? byAmt
          : a.representative.sortOrder.compareTo(b.representative.sortOrder);
    });

  final result = <SuggestedTransfer>[];
  var cIdx = 0;
  var dIdx = 0;
  while (cIdx < creditors.length && dIdx < debtors.length) {
    final c = creditors[cIdx];
    final d = debtors[dIdx];
    final amount = c.balance < -d.balance ? c.balance : -d.balance;
    if (amount > 0) {
      result.add(
        SuggestedTransfer(
          fromMemberId: d.representative.id,
          toMemberId: c.representative.id,
          fromLabel: d.label,
          toLabel: c.label,
          toUpiId: c.upiId,
          amountPaise: amount,
        ),
      );
    }
    c.balance -= amount;
    d.balance += amount;
    if (c.balance == 0) cIdx++;
    if (d.balance == 0) dIdx++;
  }
  return result;
}

class _SettleUnit {
  _SettleUnit({
    required this.representative,
    required this.label,
    required this.upiId,
    required this.balance,
  });

  final ListMember representative;
  final String label;
  final String? upiId;
  int balance;
}
