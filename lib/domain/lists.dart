/// Shared base model for Shopping and Split lists, plus Shopping math.
///
/// All money amounts are integer paise and all quantities are milli-units
/// (`1000 == 1.000`) so domain calculations stay deterministic without floats.
enum ListType { shopping, split }

enum ListVisibility { private, together }

enum ListStatus { active, settled, archived }

enum ShoppingItemState { pending, picked, notFound }

class AppList {
  AppList({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.type,
    this.visibility = ListVisibility.private,
    this.currency = 'INR',
    this.status = ListStatus.active,
    this.lockedAt,
    this.billTotalPaise,
    List<String> linkedTransactionIds = const [],
    this.migratedFrom,
    required this.createdAt,
    required this.updatedAt,
  }) : assert(billTotalPaise == null || billTotalPaise >= 0),
       linkedTransactionIds = List.unmodifiable(linkedTransactionIds);

  final String id;
  final String workspaceId;
  final String name;
  final ListType type;
  final ListVisibility visibility;
  final String currency;
  final ListStatus status;
  final DateTime? lockedAt;
  final int? billTotalPaise;
  final List<String> linkedTransactionIds;
  final String? migratedFrom;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isShopping => type == ListType.shopping;
  bool get isSplit => type == ListType.split;
  bool get isTogether => visibility == ListVisibility.together;
  bool get isLocked => lockedAt != null;
  bool get isArchived => status == ListStatus.archived;
  bool get isSettled => status == ListStatus.settled;
  bool get hasLinkedPurchase => linkedTransactionIds.isNotEmpty;

  AppList copyWith({
    String? workspaceId,
    String? name,
    ListType? type,
    ListVisibility? visibility,
    String? currency,
    ListStatus? status,
    DateTime? lockedAt,
    bool clearLockedAt = false,
    int? billTotalPaise,
    bool clearBillTotal = false,
    List<String>? linkedTransactionIds,
    String? migratedFrom,
    DateTime? updatedAt,
  }) => AppList(
    id: id,
    workspaceId: workspaceId ?? this.workspaceId,
    name: name ?? this.name,
    type: type ?? this.type,
    visibility: visibility ?? this.visibility,
    currency: currency ?? this.currency,
    status: status ?? this.status,
    lockedAt: clearLockedAt ? null : (lockedAt ?? this.lockedAt),
    billTotalPaise: clearBillTotal
        ? null
        : (billTotalPaise ?? this.billTotalPaise),
    linkedTransactionIds: linkedTransactionIds ?? this.linkedTransactionIds,
    migratedFrom: migratedFrom ?? this.migratedFrom,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'workspace': workspaceId,
    'name': name,
    'type': type.name,
    'visibility': visibility.name,
    'currency': currency,
    'status': status.name,
    if (lockedAt != null) 'lockedAt': lockedAt!.toIso8601String(),
    if (billTotalPaise != null) 'billTotalPaise': billTotalPaise,
    if (linkedTransactionIds.isNotEmpty)
      'linkedTransactionIds': linkedTransactionIds,
    if (migratedFrom != null) 'migratedFrom': migratedFrom,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory AppList.fromJson(Map<String, dynamic> j) {
    final created =
        DateTime.tryParse((j['createdAt'] ?? '').toString()) ?? DateTime.now();
    final updated =
        DateTime.tryParse((j['updatedAt'] ?? '').toString()) ?? created;
    final visibility = ListVisibility.values.firstWhere(
      (v) => v.name == j['visibility'],
      orElse: () => j['workspace'] == 'together'
          ? ListVisibility.together
          : ListVisibility.private,
    );
    final billRaw = (j['billTotalPaise'] as num?)?.toInt();
    return AppList(
      id: (j['id'] ?? '').toString(),
      workspaceId:
          (j['workspace'] ??
                  (visibility == ListVisibility.together ? 'together' : 'me'))
              .toString(),
      name: (j['name'] ?? '').toString(),
      type: ListType.values.firstWhere(
        (t) => t.name == j['type'],
        orElse: () => ListType.shopping,
      ),
      visibility: visibility,
      currency: (j['currency'] ?? 'INR').toString(),
      status: ListStatus.values.firstWhere(
        (s) => s.name == j['status'],
        orElse: () => ListStatus.active,
      ),
      lockedAt: DateTime.tryParse((j['lockedAt'] ?? '').toString()),
      billTotalPaise: billRaw != null && billRaw >= 0 ? billRaw : null,
      linkedTransactionIds: List<String>.from(
        (j['linkedTransactionIds'] as List?) ?? const [],
      ),
      migratedFrom: j['migratedFrom'] as String?,
      createdAt: created,
      updatedAt: updated,
    );
  }
}

class ListItem {
  const ListItem({
    required this.id,
    required this.listId,
    required this.name,
    this.quantityMilli = 1000,
    this.unit = '',
    this.estimatedPaise = 0,
    this.actualPaise,
    this.state = ShoppingItemState.pending,
    this.carriedFromListId,
    this.sortOrder = 0,
    required this.updatedAt,
  }) : assert(quantityMilli > 0),
       assert(estimatedPaise >= 0),
       assert(actualPaise == null || actualPaise >= 0);

  final String id;
  final String listId;
  final String name;

  /// Quantity in milli-units (`1000 == 1`, `500 == 0.5`, `1500 == 1.5`).
  final int quantityMilli;
  final String unit;
  final int estimatedPaise;
  final int? actualPaise;
  final ShoppingItemState state;
  final String? carriedFromListId;
  final int sortOrder;
  final DateTime updatedAt;

  bool get isPicked => state == ShoppingItemState.picked;
  bool get isNotFound => state == ShoppingItemState.notFound;
  bool get isPending => state == ShoppingItemState.pending;
  int get effectiveEstimatedPaise => actualPaise ?? estimatedPaise;

  String get quantityDisplay => formatQuantityMilli(quantityMilli);

  String get quantityWithUnit {
    final trimmedUnit = unit.trim();
    return trimmedUnit.isEmpty
        ? quantityDisplay
        : '$quantityDisplay $trimmedUnit';
  }

  static int? parseQuantityMilli(String input) {
    final text = input.trim();
    if (text.isEmpty) return 1000;
    final match = RegExp(r'^(\d{1,6})(?:\.(\d{1,3}))?$').firstMatch(text);
    if (match == null) return null;
    final whole = int.parse(match.group(1)!);
    final frac = int.parse((match.group(2) ?? '').padRight(3, '0'));
    final milli = whole * 1000 + frac;
    return milli > 0 ? milli : null;
  }

  static String formatQuantityMilli(int milli) {
    final whole = milli ~/ 1000;
    final frac = milli % 1000;
    if (frac == 0) return '$whole';
    final trimmed = frac
        .toString()
        .padLeft(3, '0')
        .replaceFirst(RegExp(r'0+$'), '');
    return '$whole.$trimmed';
  }

  ListItem copyWith({
    String? listId,
    String? name,
    int? quantityMilli,
    String? unit,
    int? estimatedPaise,
    int? actualPaise,
    bool clearActualPaise = false,
    ShoppingItemState? state,
    String? carriedFromListId,
    int? sortOrder,
    DateTime? updatedAt,
  }) => ListItem(
    id: id,
    listId: listId ?? this.listId,
    name: name ?? this.name,
    quantityMilli: quantityMilli ?? this.quantityMilli,
    unit: unit ?? this.unit,
    estimatedPaise: estimatedPaise ?? this.estimatedPaise,
    actualPaise: clearActualPaise ? null : (actualPaise ?? this.actualPaise),
    state: state ?? this.state,
    carriedFromListId: carriedFromListId ?? this.carriedFromListId,
    sortOrder: sortOrder ?? this.sortOrder,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'listId': listId,
    'name': name,
    'quantityMilli': quantityMilli,
    if (unit.isNotEmpty) 'unit': unit,
    if (estimatedPaise != 0) 'estimatedPaise': estimatedPaise,
    if (actualPaise != null) 'actualPaise': actualPaise,
    'state': state.name,
    if (carriedFromListId != null) 'carriedFromListId': carriedFromListId,
    'sortOrder': sortOrder,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ListItem.fromJson(Map<String, dynamic> j) {
    final qtyRaw = (j['quantityMilli'] as num?)?.toInt() ?? 1000;
    final estRaw = (j['estimatedPaise'] as num?)?.toInt() ?? 0;
    final actualRaw = (j['actualPaise'] as num?)?.toInt();
    return ListItem(
      id: (j['id'] ?? '').toString(),
      listId: (j['listId'] ?? '').toString(),
      name: (j['name'] ?? '').toString(),
      quantityMilli: qtyRaw > 0 ? qtyRaw : 1000,
      unit: (j['unit'] ?? '').toString(),
      estimatedPaise: estRaw >= 0 ? estRaw : 0,
      actualPaise: actualRaw != null && actualRaw >= 0 ? actualRaw : null,
      state: ShoppingItemState.values.firstWhere(
        (s) => s.name == j['state'],
        orElse: () => ShoppingItemState.pending,
      ),
      carriedFromListId: j['carriedFromListId'] as String?,
      sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
      updatedAt:
          DateTime.tryParse((j['updatedAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

/// Sum of estimated/actual paise for picked items only.
int shoppingEstimatedPickedTotal(Iterable<ListItem> items) => items
    .where((item) => item.isPicked)
    .fold<int>(0, (sum, item) => sum + item.effectiveEstimatedPaise);

/// Sum of estimated/actual paise for planned (pending + picked) items,
/// excluding items marked not found.
int shoppingEstimatedPlannedTotal(Iterable<ListItem> items) => items
    .where((item) => !item.isNotFound)
    .fold<int>(0, (sum, item) => sum + item.effectiveEstimatedPaise);

/// Difference between the actual bill total and picked items' estimates.
/// Positive means the bill exceeded the estimate; negative means under.
int shoppingBillGapPaise(int billTotalPaise, Iterable<ListItem> items) =>
    billTotalPaise - shoppingEstimatedPickedTotal(items);

/// Items marked as not found in sorted display order.
List<ListItem> shoppingUnfoundItems(Iterable<ListItem> items) {
  final list = items.where((i) => i.isNotFound).toList()
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return list;
}

/// Validates and splits a shopping bill across two payment methods.
({int firstPaise, int secondPaise}) splitShoppingBill({
  required int totalPaise,
  required int firstMethodPaise,
}) {
  if (totalPaise <= 0 ||
      firstMethodPaise <= 0 ||
      firstMethodPaise >= totalPaise) {
    throw ArgumentError(
      'Both payment parts must be positive and sum to the bill total.',
    );
  }
  return (
    firstPaise: firstMethodPaise,
    secondPaise: totalPaise - firstMethodPaise,
  );
}

/// Clones unfound items as pending items for [targetListId], preserving
/// quantity, unit, and MRP estimate.
List<ListItem> rollOverUnfoundItems({
  required Iterable<ListItem> unfound,
  required String targetListId,
  required String sourceListId,
  required DateTime now,
  int startOrder = 0,
  String Function(int index)? idBuilder,
}) {
  final sorted = unfound.where((i) => i.isNotFound).toList()
    ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  final stamp = now.microsecondsSinceEpoch;
  return [
    for (var i = 0; i < sorted.length; i++)
      ListItem(
        id: idBuilder != null ? idBuilder(i) : 'item-$stamp-$i',
        listId: targetListId,
        name: sorted[i].name,
        quantityMilli: sorted[i].quantityMilli,
        unit: sorted[i].unit,
        estimatedPaise: sorted[i].estimatedPaise,
        state: ShoppingItemState.pending,
        carriedFromListId: sourceListId,
        sortOrder: startOrder + i,
        updatedAt: now,
      ),
  ];
}
