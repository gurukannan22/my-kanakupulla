part of 'app_controller.dart';

mixin _ListsWorkflow on _BookState {
  List<AppList> listsFor(String space) {
    final result = _lists.where((l) => l.workspaceId == space).toList()
      ..sort((a, b) {
        if (a.isArchived != b.isArchived) return a.isArchived ? 1 : -1;
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        return byUpdated != 0 ? byUpdated : b.createdAt.compareTo(a.createdAt);
      });
    return List.unmodifiable(result);
  }

  /// All visible lists: personal lists, plus Together lists when linked
  /// (or already stored in this book).
  List<AppList> get allLists {
    final result =
        _lists
            .where(
              (l) =>
                  l.workspaceId == 'me' ||
                  (l.workspaceId == 'together' && linked),
            )
            .toList()
          ..sort((a, b) {
            if (a.isArchived != b.isArchived) return a.isArchived ? 1 : -1;
            final byUpdated = b.updatedAt.compareTo(a.updatedAt);
            return byUpdated != 0
                ? byUpdated
                : b.createdAt.compareTo(a.createdAt);
          });
    return List.unmodifiable(result);
  }

  List<AppList> get allStoredLists => List.unmodifiable(_lists);

  List<ListItem> get allListItems => List.unmodifiable(_listItems);

  List<ListMember> get allListMembers => List.unmodifiable(_listMembers);

  List<ListEntry> get allListEntries => List.unmodifiable(_listEntries);

  List<ListEntryItem> get allListEntryItems =>
      List.unmodifiable(_listEntryItems);

  List<ListEntryShare> get allListEntryShares =>
      List.unmodifiable(_listEntryShares);

  List<ListPayment> get allListPayments => List.unmodifiable(_listPayments);

  AppList? listById(String id) => _lists.where((l) => l.id == id).firstOrNull;

  List<ListItem> itemsForList(String listId) {
    final result = _listItems.where((i) => i.listId == listId).toList()
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.updatedAt.compareTo(b.updatedAt);
      });
    return List.unmodifiable(result);
  }

  /// People from the owner's earlier split lists and debts, newest first, with
  /// the UPI ID when that name identifies a single payment address.
  List<({String name, String? upiId})> get knownPeople =>
      knownPeopleFor(together: false);

  List<({String name, String? upiId})> knownPeopleFor({
    required bool together,
  }) {
    final found = <String, ({String name, String? upiId})>{};
    final addresses = <String, Set<String>>{};
    void add(String raw, {String? upiId, bool shareable = false}) {
      final name = raw.trim();
      if (name.isEmpty) return;
      final key = name.toLowerCase();
      final seen = found[key];
      final trimmed = upiId?.trim();
      final address = trimmed == null || trimmed.isEmpty ? null : trimmed;
      if (address != null) {
        (addresses[key] ??= {}).add(address.toLowerCase());
      }
      found[key] = (
        name: seen?.name ?? name,
        upiId: seen?.upiId ?? (!together || shareable ? address : null),
      );
    }

    for (final m in _listMembers.reversed) {
      if (!m.isMe && !m.isKitty) {
        add(
          m.name,
          upiId: m.upiId,
          shareable: listById(m.listId)?.isTogether == true,
        );
      }
    }
    for (final d in debts) {
      add(d.person);
    }
    return [
      for (final e in found.entries)
        (
          name: e.value.name,
          upiId: (addresses[e.key]?.length ?? 0) > 1 ? null : e.value.upiId,
        ),
    ];
  }

  List<ListMember> membersForList(String listId) {
    final result = _listMembers.where((m) => m.listId == listId).toList()
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.id.compareTo(b.id);
      });
    return List.unmodifiable(result);
  }

  List<ListEntry> entriesForList(String listId) {
    final result = _listEntries.where((e) => e.listId == listId).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        return byUpdated != 0 ? byUpdated : b.id.compareTo(a.id);
      });
    return List.unmodifiable(result);
  }

  List<ListEntryItem> entryItemsForEntry(String entryId) {
    final result = _listEntryItems.where((i) => i.entryId == entryId).toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return List.unmodifiable(result);
  }

  List<ListEntryShare> sharesForEntry(String entryId) =>
      List.unmodifiable(_listEntryShares.where((s) => s.entryId == entryId));

  List<ListPayment> paymentsForList(String listId) {
    final result = _listPayments.where((p) => p.listId == listId).toList()
      ..sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        if (byDate != 0) return byDate;
        final byUpdated = b.updatedAt.compareTo(a.updatedAt);
        return byUpdated != 0 ? byUpdated : b.id.compareTo(a.id);
      });
    return List.unmodifiable(result);
  }

  SplitListSummary? splitSummary(String listId) {
    final list = listById(listId);
    if (list == null || !list.isSplit) return null;
    final members = membersForList(listId);
    final entries = entriesForList(listId);
    final entryIds = {for (final e in entries) e.id};
    final shares = [
      for (final s in _listEntryShares)
        if (entryIds.contains(s.entryId)) s,
    ];
    final payments = paymentsForList(listId);
    return summarizeSplitList(
      list: list,
      members: members,
      entries: entries,
      shares: shares,
      payments: payments,
    );
  }

  ListPdfReport? splitReportForPdf(String listId, {DateTime? generatedAt}) {
    final list = listById(listId);
    if (list == null || !list.isSplit) return null;
    final members = membersForList(listId);
    final entries = entriesForList(listId);
    final entryIds = {for (final e in entries) e.id};
    final entryItems = [
      for (final item in _listEntryItems)
        if (entryIds.contains(item.entryId)) item,
    ];
    final shares = [
      for (final s in _listEntryShares)
        if (entryIds.contains(s.entryId)) s,
    ];
    final payments = paymentsForList(listId);
    return buildSplitListPdfReport(
      list: list,
      members: members,
      entries: entries,
      entryItems: entryItems,
      shares: shares,
      payments: payments,
      generatedAt: generatedAt,
    );
  }

  int get netOwedToMeFromLists {
    var net = 0;
    for (final list in allLists) {
      if (!list.isSplit || list.isArchived) continue;
      net += splitSummary(list.id)?.myNetPaise ?? 0;
    }
    return net;
  }

  int get togetherSplitNetPaise {
    if (!linked) return 0;
    var net = 0;
    for (final list in listsFor('together')) {
      if (!list.isSplit || list.isArchived) continue;
      net += splitSummary(list.id)?.myNetPaise ?? 0;
    }
    return net;
  }

  ({int spentPaise, bool incomplete, String? unlinkedListName})
  togetherBudgetSpendingIn(
    DateTime month, {
    required String memberId,
    required String? partnerId,
    DateTime? today,
  }) => togetherBudgetSpending(
    month: month,
    today: today ?? DateTime.now(),
    memberId: memberId,
    partnerId: partnerId,
    lists: listsFor('together'),
    members: _listMembers,
    entries: _listEntries,
    shares: _listEntryShares,
  );

  TogetherListsSnapshot get togetherListsSnapshot {
    final tLists = listsFor('together');
    final listIds = {for (final l in tLists) l.id};
    final entries = [
      for (final e in _listEntries)
        if (listIds.contains(e.listId)) e,
    ];
    final entryIds = {for (final e in entries) e.id};
    return TogetherListsSnapshot(
      lists: tLists,
      items: [
        for (final i in _listItems)
          if (listIds.contains(i.listId)) i,
      ],
      members: [
        for (final m in _listMembers)
          if (listIds.contains(m.listId)) m,
      ],
      entries: entries,
      entryItems: [
        for (final ei in _listEntryItems)
          if (entryIds.contains(ei.entryId)) ei,
      ],
      entryShares: [
        for (final es in _listEntryShares)
          if (entryIds.contains(es.entryId)) es,
      ],
      payments: [
        for (final p in _listPayments)
          if (listIds.contains(p.listId)) p,
      ],
    );
  }

  /// Shows the lists fetched from the shared space. Which of the owner's own
  /// records they belong to is known on this phone only, so that is kept.
  void replaceTogetherLists(TogetherListsSnapshot snapshot) {
    final entryLinks = {
      for (final e in _listEntries)
        e.id: (e.linkedTransactionId, e.linkedPlannerItemId),
    };
    final paymentLinks = {
      for (final p in _listPayments) p.id: p.linkedTransactionId,
    };
    final removedListIds = {
      for (final l in _lists)
        if (l.workspaceId == 'together') l.id,
    };
    final removedEntryIds = {
      for (final e in _listEntries)
        if (removedListIds.contains(e.listId)) e.id,
    };
    _lists.removeWhere((l) => l.workspaceId == 'together');
    _listItems.removeWhere((i) => removedListIds.contains(i.listId));
    _listMembers.removeWhere((m) => removedListIds.contains(m.listId));
    _listEntries.removeWhere((e) => removedListIds.contains(e.listId));
    _listEntryItems.removeWhere((ei) => removedEntryIds.contains(ei.entryId));
    _listEntryShares.removeWhere((es) => removedEntryIds.contains(es.entryId));
    _listPayments.removeWhere((p) => removedListIds.contains(p.listId));

    _lists.addAll(
      snapshot.lists.map((l) => l.copyWith(workspaceId: 'together')),
    );
    _listItems.addAll(snapshot.items);
    _listMembers.addAll(snapshot.members);
    _listEntries.addAll(
      snapshot.entries.map((e) {
        final (record, plan) = entryLinks[e.id] ?? (null, null);
        return e.copyWith(
          linkedTransactionId: e.linkedTransactionId ?? record,
          linkedPlannerItemId: e.linkedPlannerItemId ?? plan,
        );
      }),
    );
    _listEntryItems.addAll(snapshot.entryItems);
    _listEntryShares.addAll(snapshot.entryShares);
    _listPayments.addAll(
      snapshot.payments.map(
        (p) => p.copyWith(
          linkedTransactionId: p.linkedTransactionId ?? paymentLinks[p.id],
        ),
      ),
    );
    _sharedLists = togetherListsSnapshot;
    _listEditsSent = _listEdits;
    _notifyDurable();
  }

  /// Connects the Together lists to the shared space [space], or to none.
  /// Changes meant for another space are never sent to this one.
  void openTogetherSpace(String? space, {TogetherOverview? overview}) {
    final previous = _listHousehold;
    final spaceChanged = _listSpace != space;
    if (spaceChanged) {
      _listHousehold = null;
      _listSpace = space;
      _sharedLists = togetherListsSnapshot;
      _listEditsSent = _listEdits;
    }
    if (overview != null && space != null && overview.workspaceId == space) {
      _listHousehold = _listHouseholdFrom(
        overview.memberId,
        overview.partnerId,
        overview.partnerName,
      );
    }
    setOnlineTogetherLinked(linked: space != null);
    if (spaceChanged || previous != _listHousehold) _notifyDurable();
  }

  /// Whether changes to Together lists still wait to be sent.
  bool get hasUnsentTogetherLists =>
      _listEditsSent < _listEdits && _listSpace != null;

  /// What the phone's own database keeps about sharing: the space the lists
  /// belong to, who belongs to that space, and the last shared version when
  /// changes are pending. Never part of a cloud copy or a backup file.
  Map<String, dynamic>? get togetherListsState => _listSpace == null
      ? null
      : {
          'space': _listSpace,
          if (_listHousehold case final household?) ...{
            'memberId': household.memberId,
            'partnerId': household.partnerId,
            'partnerName': household.partnerName,
          },
          if (hasUnsentTogetherLists) 'shared': _sharedLists.toJson(),
        };

  void _loadTogetherLists(Object? raw) {
    _listEdits = _listEditsSent = 0;
    _listSpace = null;
    _listHousehold = null;
    _onlineTogetherLinked = false;
    _sharedLists = togetherListsSnapshot;
    if (raw is! Map || raw['space'] is! String) return;
    _listSpace = raw['space'] as String;
    _listHousehold = _listHouseholdFrom(
      raw['memberId'],
      raw['partnerId'],
      raw['partnerName'],
    );
    _onlineTogetherLinked = _listHousehold != null;
    if (raw['shared'] case final Map shared) {
      try {
        _sharedLists = TogetherListsSnapshot.fromJson(
          Map<String, dynamic>.from(shared),
        );
        _listEdits = 1;
      } catch (_) {
        // Without it nothing is known to be unsent.
      }
    }
  }

  ({String memberId, String partnerId, String? partnerName})? _listHouseholdFrom(
    Object? memberId,
    Object? partnerId,
    Object? partnerName,
  ) {
    if (memberId is! String ||
        memberId.isEmpty ||
        partnerId is! String ||
        partnerId.isEmpty ||
        partnerId == 'partner' ||
        memberId == partnerId) {
      return null;
    }
    final name = partnerName is String ? partnerName.trim() : '';
    return (
      memberId: memberId,
      partnerId: partnerId,
      partnerName: name.isEmpty ? null : name,
    );
  }

  /// Goes up with every change to a Together list on this phone.
  int get togetherListEdits => _listEdits;

  /// Sends changes to the Together lists that are still only on this phone.
  /// Throws when they cannot be sent; they then go with the next change.
  Future<void> sendTogetherLists() =>
      _sendingLists ??= _sendLists().whenComplete(() => _sendingLists = null);

  Future<void> _sendLists() async {
    while (_listEditsSent < _listEdits) {
      final send = onSyncTogetherLists;
      if (send == null || !_onlineTogetherLinked) return;
      final edits = _listEdits, now = togetherListsSnapshot;
      await send(now, _sharedLists);
      _sharedLists = now;
      _listEditsSent = edits;
      _notifyDurable();
    }
  }

  void _notifyListChange(String workspaceId) {
    _notifyDurable();
    if (workspaceId != 'together') return;
    _listEdits++;
    // Kept on the phone until it can be sent.
    unawaited(sendTogetherLists().catchError((_) {}));
  }

  Set<String> get linkedPersonalTransactionIds => {
    for (final l in _lists) ...l.linkedTransactionIds,
    for (final e in _listEntries)
      if (e.linkedTransactionId != null) e.linkedTransactionId!,
    for (final p in _listPayments)
      if (p.linkedTransactionId != null) p.linkedTransactionId!,
  };

  /// Unfound items from the most recent Shopping list in [visibility] that
  /// has unfound items not yet carried forward into an active list.
  ({AppList source, List<ListItem> items})? shoppingCarryCandidate({
    ListVisibility visibility = ListVisibility.private,
  }) {
    final space = visibility == ListVisibility.together ? 'together' : 'me';
    if (space == 'together' && !linked) return null;
    final candidates = listsFor(space).where((l) => l.isShopping).toList();
    for (final source in candidates) {
      final unfound = shoppingUnfoundItems(itemsForList(source.id));
      if (unfound.isEmpty) continue;
      final alreadyCarried = _listItems.any(
        (item) =>
            item.carriedFromListId == source.id &&
            listById(item.listId)?.isArchived == false,
      );
      if (!alreadyCarried) return (source: source, items: unfound);
    }
    return null;
  }

  AppList createShoppingList({
    required String name,
    ListVisibility visibility = ListVisibility.private,
    Iterable<ListItem> carryItems = const [],
    String? carriedFromListId,
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('List name cannot be empty.');
    }
    if (visibility == ListVisibility.together && !linked) {
      throw StateError('Link with a partner before creating a Together list.');
    }
    final now = DateTime.now();
    final id = 'list-${now.microsecondsSinceEpoch}';
    final space = visibility == ListVisibility.together ? 'together' : 'me';
    final created = AppList(
      id: id,
      workspaceId: space,
      name: trimmed,
      type: ListType.shopping,
      visibility: visibility,
      createdAt: now,
      updatedAt: now,
    );
    _lists.add(created);
    final carryList = carryItems.toList();
    for (var i = 0; i < carryList.length; i++) {
      final item = carryList[i];
      _listItems.add(
        ListItem(
          id: 'item-${now.microsecondsSinceEpoch}-$i',
          listId: id,
          name: item.name,
          quantityMilli: item.quantityMilli,
          unit: item.unit,
          estimatedPaise: item.estimatedPaise,
          state: ShoppingItemState.pending,
          carriedFromListId: carriedFromListId ?? item.listId,
          sortOrder: i,
          updatedAt: now,
        ),
      );
    }
    _notifyListChange(space);
    return created;
  }

  AppList createSplitList({
    required String name,
    ListVisibility visibility = ListVisibility.private,
    String currency = 'INR',
    String myName = 'Me',
    List<({String name, String? upiId})> initialMembers = const [],
  }) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('List name cannot be empty.');
    }
    if (visibility == ListVisibility.together && !linked) {
      throw StateError('Link with a partner before creating a Together list.');
    }
    final now = DateTime.now();
    final stamp = now.microsecondsSinceEpoch;
    final id = 'list-$stamp';
    final space = visibility == ListVisibility.together ? 'together' : 'me';
    final household = space == 'together' ? _listHousehold : null;
    final partnerName = space == 'together'
        ? newTogetherSplitPartnerName
        : null;
    final normalizedCurrency = currency.trim().isEmpty
        ? 'INR'
        : currency.trim().toUpperCase();
    final created = AppList(
      id: id,
      workspaceId: space,
      name: trimmed,
      type: ListType.split,
      visibility: visibility,
      currency: normalizedCurrency,
      createdAt: now,
      updatedAt: now,
    );
    _lists.add(created);
    _listMembers.add(
      ListMember(
        id: 'member-$stamp-me',
        listId: id,
        name: myName.trim().isEmpty ? 'Me' : myName.trim(),
        userId: household?.memberId,
        isMe: true,
        sortOrder: 0,
        joinedAt: now,
      ),
    );
    var order = 1;
    if (household != null && partnerName != null) {
      _listMembers.add(
        ListMember(
          id: 'member-$stamp-partner',
          listId: id,
          name: partnerName,
          userId: household.partnerId,
          sortOrder: order++,
          joinedAt: now,
        ),
      );
    }
    for (final friend in initialMembers) {
      final friendName = friend.name.trim();
      if (friendName.isEmpty ||
          (partnerName != null && _samePartnerName(friendName, partnerName))) {
        continue;
      }
      _listMembers.add(
        ListMember(
          id: 'member-$stamp-$order',
          listId: id,
          name: friendName,
          upiId: friend.upiId?.trim().isEmpty == true
              ? null
              : friend.upiId?.trim(),
          sortOrder: order,
          joinedAt: now,
        ),
      );
      order++;
    }
    _notifyListChange(space);
    return created;
  }

  void saveAppList(AppList list) {
    if (list.workspaceId == 'together' && !linked) return;
    _lists.removeWhere((existing) => existing.id == list.id);
    _lists.add(list);
    _notifyListChange(list.workspaceId);
  }

  bool setSplitListLocked(String listId, bool locked) {
    final current = listById(listId);
    if (current == null ||
        !current.isSplit ||
        (current.isTogether && !linked)) {
      return false;
    }
    if (locked && splitSummary(listId)?.hasUnassignedPayers == true) {
      return false;
    }
    final now = DateTime.now();
    saveAppList(
      current.copyWith(
        lockedAt: locked ? now : null,
        clearLockedAt: !locked,
        updatedAt: now,
      ),
    );
    return true;
  }

  bool markSplitListSettled(String listId, bool settled) {
    final current = listById(listId);
    if (current == null ||
        !current.isSplit ||
        (current.isTogether && !linked)) {
      return false;
    }
    if (settled && splitSummary(listId)?.hasUnassignedPayers == true) {
      return false;
    }
    saveAppList(
      current.copyWith(
        status: settled ? ListStatus.settled : ListStatus.active,
        updatedAt: DateTime.now(),
      ),
    );
    return true;
  }

  void archiveAppList(String listId, {bool archived = true}) {
    final current = listById(listId);
    if (current == null || (current.isTogether && !linked)) return;
    saveAppList(
      current.copyWith(
        status: archived
            ? ListStatus.archived
            : (current.hasLinkedPurchase ||
                      (current.isSplit &&
                          (splitSummary(listId)?.isSettled ?? false))
                  ? ListStatus.settled
                  : ListStatus.active),
        updatedAt: DateTime.now(),
      ),
    );
  }

  void deleteAppList(String listId) {
    final current = listById(listId);
    if (current == null || (current.isTogether && !linked)) return;
    final entryIds = {
      for (final e in _listEntries)
        if (e.listId == listId) e.id,
    };
    _lists.removeWhere((l) => l.id == listId);
    _listItems.removeWhere((i) => i.listId == listId);
    _listMembers.removeWhere((m) => m.listId == listId);
    _listEntries.removeWhere((e) => e.listId == listId);
    _listEntryItems.removeWhere((ei) => entryIds.contains(ei.entryId));
    _listEntryShares.removeWhere((es) => entryIds.contains(es.entryId));
    _listPayments.removeWhere((p) => p.listId == listId);
    _notifyListChange(current.workspaceId);
  }

  ListMember? addSplitMember({
    required String listId,
    required String name,
    String? upiId,
    String? userId,
    bool isMe = false,
    bool isKitty = false,
    String? coupleUnitId,
    DateTime? joinedAt,
    DateTime? leftAt,
  }) {
    final list = listById(listId);
    final trimmed = name.trim();
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        (list.isTogether && !linked) ||
        trimmed.isEmpty) {
      return null;
    }
    if (isMe && _listMembers.any((m) => m.listId == listId && m.isMe)) {
      return null;
    }
    if ((isMe && isKitty) ||
        _hasListAccount(listId, userId) ||
        existingSplitPartnerName(listId, trimmed) != null) {
      return null;
    }
    final now = DateTime.now();
    final existing = membersForList(listId);
    final nextOrder = existing.isEmpty
        ? 0
        : existing.map((m) => m.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final member = ListMember(
      id: 'member-${now.microsecondsSinceEpoch}-$nextOrder',
      listId: listId,
      name: trimmed,
      upiId: upiId?.trim().isEmpty == true ? null : upiId?.trim(),
      userId: userId,
      isMe: isMe,
      isKitty: isKitty,
      coupleUnitId: coupleUnitId?.trim().isEmpty == true
          ? null
          : coupleUnitId?.trim(),
      joinedAt: joinedAt ?? now,
      leftAt: leftAt,
      sortOrder: nextOrder,
    );
    _listMembers.add(member);
    _touchList(list, now);
    _notifyListChange(list.workspaceId);
    return member;
  }

  bool updateSplitMember(ListMember updated) {
    final list = listById(updated.listId);
    final idx = _listMembers.indexWhere(
      (m) => m.id == updated.id && m.listId == updated.listId,
    );
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        idx < 0 ||
        (list.isTogether && !linked) ||
        updated.name.trim().isEmpty ||
        _hasListAccount(
          updated.listId,
          updated.accountUserId,
          except: updated.id,
        )) {
      return false;
    }
    _listMembers[idx] = updated.copyWith(name: updated.name.trim());
    _touchList(list, DateTime.now());
    _notifyListChange(list.workspaceId);
    return true;
  }

  bool _hasListAccount(String listId, String? userId, {String? except}) =>
      userId != null &&
      _listMembers.any(
        (member) =>
            member.listId == listId &&
            member.id != except &&
            member.accountUserId == userId,
      );

  String? get newTogetherSplitPartnerName {
    final household = _listHousehold;
    return household == null ? null : household.partnerName ?? 'Partner';
  }

  bool _samePartnerName(String candidate, String partnerName) {
    final spaces = RegExp(r'\s+');
    return candidate.replaceAll(spaces, '').toLowerCase() ==
        partnerName.replaceAll(spaces, '').toLowerCase();
  }

  String? existingSplitPartnerName(String listId, String name) {
    final household = _listHousehold;
    if (household == null || listById(listId)?.isTogether != true) return null;
    for (final member in _listMembers) {
      if (member.listId == listId &&
          member.accountUserId == household.partnerId &&
          (_samePartnerName(name, member.name) ||
              _samePartnerName(name, household.partnerName ?? 'Partner'))) {
        return member.name;
      }
    }
    return null;
  }

  ({String id, String name})? partnerLinkForMember(ListMember member) {
    final list = listById(member.listId);
    final household = _listHousehold;
    if (list == null ||
        !list.isTogether ||
        !list.isSplit ||
        list.isLocked ||
        household == null ||
        member.isMe ||
        member.isKitty ||
        member.accountUserId != null ||
        _hasListAccount(list.id, household.partnerId)) {
      return null;
    }
    return (
      id: household.partnerId,
      name: household.partnerName ?? 'your partner',
    );
  }

  bool linkSplitMemberToPartner(String listId, String memberId, String userId) {
    final member = _listMembers
        .where((m) => m.listId == listId && m.id == memberId)
        .firstOrNull;
    if (member == null || partnerLinkForMember(member)?.id != userId) return false;
    return updateSplitMember(member.copyWith(userId: userId));
  }

  bool archiveSplitMember(
    String listId,
    String memberId, {
    bool archived = true,
  }) {
    final member = _listMembers
        .where((m) => m.id == memberId && m.listId == listId)
        .firstOrNull;
    if (member == null || member.isMe) return false;
    return updateSplitMember(member.copyWith(archived: archived));
  }

  ListEntry? addSplitEntry({
    required String listId,
    required String title,
    required DateTime date,
    String category = 'Other',
    String note = '',
    ListEntryKind kind = ListEntryKind.expense,
    String? refundOfEntryId,
    String? payerMemberId,
    required int originalMinor,
    String currencyCode = 'INR',
    int rateToInrMicros = 1000000,
    int? overrideAmountPaise,
    SplitMode mode = SplitMode.equal,
    required List<ListMember> participants,
    Map<String, int> inputValues = const {},
    List<({String name, int amountPaise, List<String> participantMemberIds})>
        items =
        const [],
    int taxPaise = 0,
    int tipPaise = 0,
    int discountPaise = 0,
    String? linkedTransactionId,
    String? linkedPlannerItemId,
    String? occurrenceKey,
    String? deterministicId,
  }) {
    final list = listById(listId);
    final trimmed = title.trim();
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        (list.isTogether && !linked) ||
        trimmed.isEmpty ||
        originalMinor <= 0 ||
        rateToInrMicros <= 0 ||
        taxPaise < 0 ||
        tipPaise < 0 ||
        discountPaise < 0) {
      return null;
    }
    if (linkedTransactionId != null &&
        linkedPersonalTransactionIds.contains(linkedTransactionId)) {
      return null;
    }
    if (deterministicId != null &&
        _listEntries.any((e) => e.id == deterministicId)) {
      return null;
    }
    if (linkedPlannerItemId != null &&
        occurrenceKey != null &&
        _listEntries.any(
          (e) =>
              e.listId == listId &&
              e.linkedPlannerItemId == linkedPlannerItemId &&
              e.occurrenceKey == occurrenceKey,
        )) {
      return null;
    }

    final listMembers = membersForList(listId);
    final validMemberIds = {for (final m in listMembers) m.id};
    if (payerMemberId != null && !validMemberIds.contains(payerMemberId)) {
      return null;
    }

    final cleanCurrency = currencyCode.trim().isEmpty
        ? 'INR'
        : currencyCode.trim().toUpperCase();
    final linkedTx = linkedTransactionId == null
        ? null
        : _repo
              .transactionsFor('me')
              .where((t) => t.id == linkedTransactionId)
              .firstOrNull;
    if (linkedTransactionId != null && linkedTx == null) return null;

    final convertedPaise =
        overrideAmountPaise ??
        (linkedTx != null &&
                payerMemberId != null &&
                listMembers
                        .where((m) => m.id == payerMemberId)
                        .firstOrNull
                        ?.isMe ==
                    true
            ? linkedTx.amountPaise
            : convertToInrPaise(
                currencyCode: cleanCurrency,
                originalMinor: originalMinor,
                rateToInrMicros: rateToInrMicros,
              ));
    if (convertedPaise <= 0) return null;

    final now = DateTime.now();
    final entryId = deterministicId ?? 'lentry-${now.microsecondsSinceEpoch}';
    final entryItems = <ListEntryItem>[
      for (var i = 0; i < items.length; i++)
        ListEntryItem(
          id: '$entryId-item-$i',
          entryId: entryId,
          name: items[i].name.trim().isEmpty
              ? 'Item ${i + 1}'
              : items[i].name.trim(),
          amountPaise: items[i].amountPaise,
          participantMemberIds: items[i].participantMemberIds,
          sortOrder: i,
        ),
    ];

    late final List<ListEntryShare> computedShares;
    if (kind == ListEntryKind.refund && refundOfEntryId != null) {
      final originalShares = sharesForEntry(refundOfEntryId);
      computedShares = computeRefundShares(
        refundEntryId: entryId,
        refundPaise: convertedPaise,
        originalShares: originalShares,
        members: listMembers,
        payerMemberId: payerMemberId,
      );
    } else {
      computedShares = computeEntryShares(
        entryId: entryId,
        totalPaise: convertedPaise,
        mode: mode,
        participants: participants,
        payerMemberId: payerMemberId,
        inputValues: inputValues,
        items: entryItems,
        taxPaise: taxPaise,
        tipPaise: tipPaise,
        discountPaise: discountPaise,
      );
    }

    final entry = ListEntry(
      id: entryId,
      listId: listId,
      title: trimmed,
      date: date,
      category: category.trim().isEmpty ? 'Other' : category.trim(),
      note: note.trim(),
      kind: kind,
      refundOfEntryId: refundOfEntryId,
      payerMemberId: payerMemberId,
      originalMinor: originalMinor,
      currencyCode: cleanCurrency,
      rateToInrMicros: cleanCurrency == 'INR' ? 1000000 : rateToInrMicros,
      amountPaise: convertedPaise,
      splitMode: mode,
      taxPaise: taxPaise,
      tipPaise: tipPaise,
      discountPaise: discountPaise,
      linkedTransactionId: linkedTransactionId,
      linkedPlannerItemId: linkedPlannerItemId,
      occurrenceKey: occurrenceKey,
      updatedAt: now,
    );

    _listEntries.add(entry);
    _listEntryItems.addAll(entryItems);
    _listEntryShares.addAll(computedShares);
    if (linkedTx != null) {
      _syncPersonalTransactionShareFromEntry(
        tx: linkedTx,
        entry: entry,
        members: listMembers,
        shares: computedShares,
      );
    }
    _touchList(list.copyWith(status: ListStatus.active), now);
    _notifyListChange(list.workspaceId);
    return entry;
  }

  bool updateSplitEntry({
    required String listId,
    required String entryId,
    required String title,
    required DateTime date,
    String category = 'Other',
    String note = '',
    ListEntryKind kind = ListEntryKind.expense,
    String? refundOfEntryId,
    String? payerMemberId,
    required int originalMinor,
    String currencyCode = 'INR',
    int rateToInrMicros = 1000000,
    int? overrideAmountPaise,
    SplitMode mode = SplitMode.equal,
    required List<ListMember> participants,
    Map<String, int> inputValues = const {},
    List<({String name, int amountPaise, List<String> participantMemberIds})>
        items =
        const [],
    int taxPaise = 0,
    int tipPaise = 0,
    int discountPaise = 0,
  }) {
    final list = listById(listId);
    final idx = _listEntries.indexWhere(
      (e) => e.id == entryId && e.listId == listId,
    );
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        idx < 0 ||
        (list.isTogether && !linked) ||
        title.trim().isEmpty ||
        originalMinor <= 0 ||
        rateToInrMicros <= 0) {
      return false;
    }
    final old = _listEntries[idx];
    final listMembers = membersForList(listId);
    if (payerMemberId != null &&
        !listMembers.any((m) => m.id == payerMemberId)) {
      return false;
    }
    final cleanCurrency = currencyCode.trim().isEmpty
        ? 'INR'
        : currencyCode.trim().toUpperCase();
    final linkedTx = old.linkedTransactionId == null
        ? null
        : _repo
              .transactionsFor('me')
              .where((t) => t.id == old.linkedTransactionId)
              .firstOrNull;
    final convertedPaise =
        overrideAmountPaise ??
        (linkedTx != null &&
                payerMemberId != null &&
                listMembers
                        .where((m) => m.id == payerMemberId)
                        .firstOrNull
                        ?.isMe ==
                    true
            ? linkedTx.amountPaise
            : convertToInrPaise(
                currencyCode: cleanCurrency,
                originalMinor: originalMinor,
                rateToInrMicros: rateToInrMicros,
              ));
    if (convertedPaise <= 0) return false;

    final now = DateTime.now();
    final entryItems = <ListEntryItem>[
      for (var i = 0; i < items.length; i++)
        ListEntryItem(
          id: '$entryId-item-$i',
          entryId: entryId,
          name: items[i].name.trim().isEmpty
              ? 'Item ${i + 1}'
              : items[i].name.trim(),
          amountPaise: items[i].amountPaise,
          participantMemberIds: items[i].participantMemberIds,
          sortOrder: i,
        ),
    ];

    final computedShares =
        kind == ListEntryKind.refund && refundOfEntryId != null
        ? computeRefundShares(
            refundEntryId: entryId,
            refundPaise: convertedPaise,
            originalShares: sharesForEntry(refundOfEntryId),
            members: listMembers,
            payerMemberId: payerMemberId,
          )
        : computeEntryShares(
            entryId: entryId,
            totalPaise: convertedPaise,
            mode: mode,
            participants: participants,
            payerMemberId: payerMemberId,
            inputValues: inputValues,
            items: entryItems,
            taxPaise: taxPaise,
            tipPaise: tipPaise,
            discountPaise: discountPaise,
          );

    final updated = old.copyWith(
      title: title.trim(),
      date: date,
      category: category.trim().isEmpty ? 'Other' : category.trim(),
      note: note.trim(),
      kind: kind,
      refundOfEntryId: refundOfEntryId,
      clearRefundOfEntryId: refundOfEntryId == null,
      payerMemberId: payerMemberId,
      clearPayerMemberId: payerMemberId == null,
      originalMinor: originalMinor,
      currencyCode: cleanCurrency,
      rateToInrMicros: cleanCurrency == 'INR' ? 1000000 : rateToInrMicros,
      amountPaise: convertedPaise,
      splitMode: mode,
      taxPaise: taxPaise,
      tipPaise: tipPaise,
      discountPaise: discountPaise,
      updatedAt: now,
    );
    _listEntries[idx] = updated;
    _listEntryItems.removeWhere((i) => i.entryId == entryId);
    _listEntryItems.addAll(entryItems);
    _listEntryShares.removeWhere((s) => s.entryId == entryId);
    _listEntryShares.addAll(computedShares);
    _splitRefundsAgain(entryId, listMembers);
    if (linkedTx != null) {
      _syncPersonalTransactionShareFromEntry(
        tx: linkedTx,
        entry: updated,
        members: listMembers,
        shares: computedShares,
      );
    }
    _touchList(list.copyWith(status: ListStatus.active), now);
    _notifyListChange(list.workspaceId);
    return true;
  }

  bool deleteSplitEntry(String listId, String entryId) {
    final list = listById(listId);
    final idx = _listEntries.indexWhere(
      (e) => e.id == entryId && e.listId == listId,
    );
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        idx < 0 ||
        (list.isTogether && !linked)) {
      return false;
    }
    final removed = _listEntries.removeAt(idx);
    _listEntryItems.removeWhere((i) => i.entryId == entryId);
    _listEntryShares.removeWhere((s) => s.entryId == entryId);
    if (removed.linkedTransactionId != null) {
      _clearPersonalTxEntryLink(removed.linkedTransactionId!, entryId);
    }
    _touchList(list, DateTime.now());
    _notifyListChange(list.workspaceId);
    return true;
  }

  ListPayment? recordSplitPayment({
    required String listId,
    required String fromMemberId,
    required String toMemberId,
    required int amountPaise,
    required DateTime date,
    String note = '',
    String? accountId,
    String category = 'Split settlement',
    LedgerTransaction? matchTransaction,
  }) {
    final list = listById(listId);
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        (list.isTogether && !linked) ||
        fromMemberId == toMemberId ||
        amountPaise <= 0) {
      return null;
    }
    final members = membersForList(listId);
    final fromMember = members.where((m) => m.id == fromMemberId).firstOrNull;
    final toMember = members.where((m) => m.id == toMemberId).firstOrNull;
    if (fromMember == null || toMember == null) return null;

    if (matchTransaction != null &&
        (matchTransaction.workspaceId != 'me' ||
            linkedPersonalTransactionIds.contains(matchTransaction.id) ||
            !_repo.transactionsFor('me').contains(matchTransaction))) {
      return null;
    }

    final now = DateTime.now();
    final paymentId = 'lpay-${now.microsecondsSinceEpoch}';
    String? linkedTxId = matchTransaction?.id;
    LedgerTransaction? createdTx;

    if (matchTransaction != null) {
      if (toMember.isMe && matchTransaction.kind == TransactionKind.income) {
        final assetPosting = matchTransaction.postings
            .where((p) => p.accountId != 'income' && p.accountId != 'equity')
            .firstOrNull;
        if (assetPosting != null && assetPosting.amountPaise > 0) {
          final updatedTx = matchTransaction.revised(
            kind: TransactionKind.repayment,
            category: 'Repayment',
            status: RecordStatus.verified,
            settlesListPaymentId: paymentId,
            linkedListId: listId,
            postings: [
              Posting(assetPosting.accountId, matchTransaction.amountPaise),
              Posting('equity', -matchTransaction.amountPaise),
            ],
          );
          _repo.removeTransaction('me', matchTransaction.id);
          _repo.addTransaction(updatedTx);
        }
      } else if (toMember.isMe &&
          matchTransaction.kind == TransactionKind.repayment) {
        final updatedTx = matchTransaction.revised(
          settlesListPaymentId: paymentId,
          linkedListId: listId,
          status: RecordStatus.verified,
        );
        _repo.removeTransaction('me', matchTransaction.id);
        _repo.addTransaction(updatedTx);
      }
    } else if (accountId != null && (toMember.isMe || fromMember.isMe)) {
      final acct = paymentAccountsFor(
        'me',
        paying: fromMember.isMe,
      ).where((a) => a.id == accountId).firstOrNull;
      if (acct == null) return null;
      final txId = 'split-pay-${now.microsecondsSinceEpoch}';
      linkedTxId = txId;
      if (toMember.isMe) {
        createdTx = LedgerTransaction(
          id: txId,
          workspaceId: 'me',
          title: 'Repaid by ${fromMember.name} · ${list.name}',
          date: date,
          kind: TransactionKind.repayment,
          category: 'Repayment',
          accountLabel: acct.name,
          status: RecordStatus.verified,
          settlesListPaymentId: paymentId,
          linkedListId: listId,
          postings: [
            Posting(acct.id, amountPaise),
            Posting('equity', -amountPaise),
          ],
        );
      } else {
        createdTx = LedgerTransaction(
          id: txId,
          workspaceId: 'me',
          title: 'Paid ${toMember.name} · ${list.name}',
          date: date,
          kind: TransactionKind.expense,
          category: category.trim().isEmpty
              ? 'Split settlement'
              : category.trim(),
          accountLabel: acct.name,
          status: RecordStatus.verified,
          linkedListId: listId,
          postings: [
            Posting(acct.id, -amountPaise),
            Posting('expense', amountPaise),
          ],
        );
      }
    }

    final payment = ListPayment(
      id: paymentId,
      listId: listId,
      fromMemberId: fromMemberId,
      toMemberId: toMemberId,
      amountPaise: amountPaise,
      date: date,
      note: note.trim(),
      linkedTransactionId: linkedTxId,
      updatedAt: now,
    );
    _listPayments.add(payment);
    final summary = splitSummary(listId);
    final nextStatus =
        summary != null && summary.isSettled && list.status == ListStatus.active
        ? ListStatus.settled
        : list.status;
    _touchList(list.copyWith(status: nextStatus), now);
    if (createdTx != null) {
      addTransaction(createdTx, categoryChosen: true);
    }
    _notifyListChange(list.workspaceId);
    return payment;
  }

  /// The record a payment made itself, as opposed to one it was matched to.
  LedgerTransaction? ownRecordOfPayment(ListPayment payment) {
    final id = payment.linkedTransactionId;
    if (id == null || !id.startsWith('split-pay-')) return null;
    return _repo.transactionsFor('me').where((t) => t.id == id).firstOrNull;
  }

  /// Changes a recorded payment. The record it made follows it: a new amount,
  /// date or account is written there too, and choosing no account removes it.
  /// A payment matched to an existing record keeps that record as it is, so
  /// its two members can't change.
  bool updateSplitPayment({
    required String listId,
    required String paymentId,
    required String fromMemberId,
    required String toMemberId,
    required int amountPaise,
    required DateTime date,
    String note = '',
    String? accountId,
  }) {
    final list = listById(listId);
    final old = _listPayments
        .where((p) => p.id == paymentId && p.listId == listId)
        .firstOrNull;
    if (list == null ||
        old == null ||
        !list.isSplit ||
        list.isLocked ||
        (list.isTogether && !linked) ||
        fromMemberId == toMemberId ||
        amountPaise <= 0) {
      return false;
    }
    final members = membersForList(listId);
    final from = members.where((m) => m.id == fromMemberId).firstOrNull;
    final to = members.where((m) => m.id == toMemberId).firstOrNull;
    if (from == null || to == null) return false;
    final sameMembers =
        old.fromMemberId == fromMemberId && old.toMemberId == toMemberId;

    final record = ownRecordOfPayment(old);
    final matched = record == null && old.linkedTransactionId != null;
    if (matched && !sameMembers) return false;

    final now = DateTime.now();
    var linkedId = old.linkedTransactionId;
    LedgerTransaction? created;
    if (!matched) {
      final wanted = accountId != null && (from.isMe || to.isMe);
      LedgerTransaction? next;
      if (wanted) {
        final account =
            paymentAccountsFor(
              'me',
              paying: from.isMe,
            ).where((a) => a.id == accountId).firstOrNull ??
            // An account closed since then can stay on its own record.
            (record != null &&
                    sameMembers &&
                    record.postings.any((p) => p.accountId == accountId)
                ? _repo
                      .accountsFor('me')
                      .where((a) => a.id == accountId)
                      .firstOrNull
                : null);
        if (account == null) return false;
        final incoming = to.isMe;
        final signed = incoming ? amountPaise : -amountPaise;
        final kind = incoming
            ? TransactionKind.repayment
            : TransactionKind.expense;
        final title = incoming
            ? 'Repaid by ${from.name} · ${list.name}'
            : 'Paid ${to.name} · ${list.name}';
        final category = incoming ? 'Repayment' : 'Split settlement';
        final postings = [
          Posting(account.id, signed),
          Posting(incoming ? 'equity' : 'expense', -signed),
        ];
        next = record == null
            ? LedgerTransaction(
                id: 'split-pay-${now.microsecondsSinceEpoch}',
                workspaceId: 'me',
                title: title,
                date: date,
                kind: kind,
                category: category,
                accountLabel: account.name,
                status: RecordStatus.verified,
                settlesListPaymentId: incoming ? paymentId : null,
                linkedListId: listId,
                postings: postings,
              )
            : record.revised(
                title: sameMembers ? null : title,
                category: sameMembers ? null : category,
                accountLabel: account.name,
                date: date,
                kind: kind,
                settlesListPaymentId: incoming ? paymentId : null,
                linkedListId: listId,
                postings: postings,
              );
      }
      // Throws when the record can't change, before the payment does.
      if (record != null) {
        revise(record, next);
      } else {
        created = next;
      }
      linkedId = next?.id;
    }

    final index = _listPayments.indexWhere((p) => p.id == paymentId);
    _listPayments[index] = ListPayment(
      id: paymentId,
      listId: listId,
      fromMemberId: fromMemberId,
      toMemberId: toMemberId,
      amountPaise: amountPaise,
      date: date,
      note: note.trim(),
      linkedTransactionId: linkedId,
      updatedAt: now,
    );
    final current = listById(listId)!;
    final settled = splitSummary(listId)?.isSettled ?? false;
    _touchList(
      current.copyWith(
        status: switch (current.status) {
          ListStatus.active when settled => ListStatus.settled,
          ListStatus.settled when !settled => ListStatus.active,
          final status => status,
        },
      ),
      now,
    );
    if (created != null) addTransaction(created, categoryChosen: true);
    _notifyListChange(list.workspaceId);
    return true;
  }

  bool deleteSplitPayment(String listId, String paymentId) {
    final list = listById(listId);
    final idx = _listPayments.indexWhere(
      (p) => p.id == paymentId && p.listId == listId,
    );
    if (list == null ||
        !list.isSplit ||
        list.isLocked ||
        idx < 0 ||
        (list.isTogether && !linked)) {
      return false;
    }
    final removed = _listPayments.removeAt(idx);
    if (removed.linkedTransactionId != null) {
      final tx = _repo
          .transactionsFor('me')
          .where((t) => t.id == removed.linkedTransactionId)
          .firstOrNull;
      if (tx != null && tx.settlesListPaymentId == paymentId) {
        _repo.removeTransaction('me', tx.id);
        _repo.addTransaction(
          tx.revised(clearRepaymentLinks: true, clearListLinks: true),
        );
      }
    }
    _touchList(
      list.copyWith(
        status: list.status == ListStatus.settled
            ? ListStatus.active
            : list.status,
      ),
      DateTime.now(),
    );
    _notifyListChange(list.workspaceId);
    return true;
  }

  /// Active Split list receivables where another member owes `Me`, matched by
  /// [amountPaise] or payer name in [title].
  List<
    ({AppList list, ListMember fromMember, ListMember toMe, int suggestedPaise})
  >
  openSplitRepaymentCandidates(int amountPaise, {String? title}) {
    if (amountPaise <= 0) return const [];
    final lowerTitle = (title ?? '').trim().toLowerCase();
    final matches =
        <
          ({
            AppList list,
            ListMember fromMember,
            ListMember toMe,
            int suggestedPaise,
            int score,
          })
        >[];
    for (final list in allLists) {
      if (!list.isSplit || list.isArchived || list.isLocked) continue;
      final summary = splitSummary(list.id);
      if (summary == null) continue;
      final members = membersForList(list.id);
      final meMember = members.where((m) => m.isMe).firstOrNull;
      if (meMember == null) continue;
      for (final transfer in summary.suggestedTransfers) {
        if (transfer.toMemberId != meMember.id) continue;
        final fromMember = members
            .where((m) => m.id == transfer.fromMemberId)
            .firstOrNull;
        if (fromMember == null) continue;
        final exactAmt = transfer.amountPaise == amountPaise;
        final nameMatch =
            lowerTitle.isNotEmpty &&
            fromMember.name.trim().isNotEmpty &&
            lowerTitle.contains(fromMember.name.trim().toLowerCase()) &&
            transfer.amountPaise >= amountPaise;
        if (exactAmt || nameMatch) {
          matches.add((
            list: list,
            fromMember: fromMember,
            toMe: meMember,
            suggestedPaise: transfer.amountPaise,
            score: (exactAmt ? 2 : 0) + (nameMatch ? 1 : 0),
          ));
        }
      }
    }
    matches.sort((a, b) => b.score.compareTo(a.score));
    return [
      for (final m in matches)
        (
          list: m.list,
          fromMember: m.fromMember,
          toMe: m.toMe,
          suggestedPaise: m.suggestedPaise,
        ),
    ];
  }

  void _syncPersonalTransactionShareFromEntry({
    required LedgerTransaction tx,
    required ListEntry entry,
    required List<ListMember> members,
    required List<ListEntryShare> shares,
  }) {
    final me = members.where((m) => m.isMe).firstOrNull;
    if (me == null ||
        entry.payerMemberId != me.id ||
        tx.kind != TransactionKind.expense ||
        tx.workspaceId != 'me') {
      return;
    }
    final myShare =
        shares.where((s) => s.memberId == me.id).firstOrNull?.sharePaise ?? 0;
    final total = tx.amountPaise;
    final bps = total <= 0
        ? 0
        : ((myShare * 10000 + total ~/ 2) ~/ total).clamp(0, 10000);
    final updated = tx.revised(
      split: Split(paidByMe: true, myShareBps: bps, mySharePaise: myShare),
      linkedListId: entry.listId,
      linkedListEntryId: entry.id,
    );
    _repo.removeTransaction('me', tx.id);
    _repo.addTransaction(updated);
  }

  /// The split expense the owner paid with [tx].
  ListEntry? _splitEntryPaidWith(LedgerTransaction tx) {
    if (tx.workspaceId != 'me' || tx.kind != TransactionKind.expense) {
      return null;
    }
    return _listEntries
        .where(
          (e) =>
              e.linkedTransactionId == tx.id &&
              _listMembers.any((m) => m.id == e.payerMemberId && m.isMe),
        )
        .firstOrNull;
  }

  /// Gives [entry] the new amount of the record that paid it. Everyone keeps
  /// the same part of the expense.
  void _resizeSplitEntry(ListEntry entry, LedgerTransaction tx) {
    final index = _listEntries.indexWhere((e) => e.id == entry.id);
    final members = membersForList(entry.listId);
    final before = sharesForEntry(entry.id);
    final weights = {
      for (final s in before)
        if (s.included)
          s.memberId: switch (entry.splitMode) {
            SplitMode.equal => 1,
            SplitMode.percent || SplitMode.shares => s.inputValue,
            SplitMode.exact || SplitMode.item => s.sharePaise,
          },
    }..removeWhere((_, weight) => weight <= 0);
    final sharing = members.where((m) => weights.containsKey(m.id)).toList();
    if (index < 0 || sharing.isEmpty) return;
    final parts = allocateByWeights(
      totalPaise: tx.amountPaise,
      participants: orderParticipantsPayerFirst(
        sharing,
        payerMemberId: entry.payerMemberId,
      ),
      weights: weights,
      payerMemberId: entry.payerMemberId,
    );
    final shares = [
      for (final s in before)
        ListEntryShare(
          entryId: s.entryId,
          memberId: s.memberId,
          sharePaise: parts[s.memberId] ?? 0,
          inputValue: entry.splitMode == SplitMode.exact
              ? parts[s.memberId] ?? 0
              : s.inputValue,
          included: s.included,
        ),
    ];
    final now = DateTime.now();
    final updated = _listEntries[index] = entry.copyWith(
      amountPaise: tx.amountPaise,
      originalMinor: entry.currencyCode == 'INR' ? tx.amountPaise : null,
      updatedAt: now,
    );
    _listEntryShares
      ..removeWhere((s) => s.entryId == entry.id)
      ..addAll(shares);
    _syncPersonalTransactionShareFromEntry(
      tx: tx,
      entry: updated,
      members: members,
      shares: shares,
    );
    _splitRefundsAgain(entry.id, members);
    final list = listById(entry.listId);
    if (list == null) return;
    _touchList(list, now);
    _notifyListChange(list.workspaceId);
  }

  /// The settlement that is the same money as [tx].
  ListPayment? _splitPaymentRecordedBy(LedgerTransaction tx) =>
      tx.workspaceId != 'me'
      ? null
      : _listPayments
            .where(
              (p) =>
                  p.linkedTransactionId == tx.id &&
                  p.amountPaise == tx.amountPaise,
            )
            .firstOrNull;

  void _resizeSplitPayment(ListPayment payment, LedgerTransaction tx) {
    final index = _listPayments.indexWhere((p) => p.id == payment.id);
    final now = DateTime.now();
    _listPayments[index] = payment.copyWith(
      amountPaise: tx.amountPaise,
      updatedAt: now,
    );
    final list = listById(payment.listId);
    if (list == null) return;
    final settled = splitSummary(list.id)?.isSettled ?? false;
    _touchList(
      list.copyWith(
        status: list.isArchived
            ? list.status
            : settled
            ? ListStatus.settled
            : ListStatus.active,
      ),
      now,
    );
    _notifyListChange(list.workspaceId);
  }

  /// Refunds go back to people in the proportions of their expense.
  void _splitRefundsAgain(String entryId, List<ListMember> members) {
    final original = sharesForEntry(entryId);
    if (!original.any((s) => s.sharePaise > 0)) return;
    for (final refund in _listEntries.where(
      (e) => e.isRefund && e.refundOfEntryId == entryId,
    )) {
      final shares = computeRefundShares(
        refundEntryId: refund.id,
        refundPaise: refund.amountPaise,
        originalShares: original,
        members: members,
        payerMemberId: refund.payerMemberId,
      );
      _listEntryShares
        ..removeWhere((s) => s.entryId == refund.id)
        ..addAll(shares);
    }
  }

  void _clearPersonalTxEntryLink(String txId, String entryId) {
    final tx = _repo
        .transactionsFor('me')
        .where((t) => t.id == txId && t.linkedListEntryId == entryId)
        .firstOrNull;
    if (tx == null) return;
    _repo.removeTransaction('me', tx.id);
    _repo.addTransaction(tx.revised(clearSplit: true, clearListLinks: true));
  }

  ListItem? addShoppingItem({
    required String listId,
    required String name,
    int quantityMilli = 1000,
    String unit = '',
    int estimatedPaise = 0,
  }) {
    final list = listById(listId);
    final trimmed = name.trim();
    if (list == null ||
        !list.isShopping ||
        (list.isTogether && !linked) ||
        trimmed.isEmpty ||
        quantityMilli <= 0 ||
        estimatedPaise < 0) {
      return null;
    }
    final now = DateTime.now();
    final existing = itemsForList(listId);
    final nextOrder = existing.isEmpty
        ? 0
        : existing.map((i) => i.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
    final item = ListItem(
      id: 'item-${now.microsecondsSinceEpoch}',
      listId: listId,
      name: trimmed,
      quantityMilli: quantityMilli,
      unit: unit.trim(),
      estimatedPaise: estimatedPaise,
      state: ShoppingItemState.pending,
      sortOrder: nextOrder,
      updatedAt: now,
    );
    _listItems.add(item);
    _touchList(list, now);
    _notifyListChange(list.workspaceId);
    return item;
  }

  void saveListItem(ListItem item) {
    final list = listById(item.listId);
    if (list == null || (list.isTogether && !linked)) return;
    _listItems.removeWhere((existing) => existing.id == item.id);
    _listItems.add(item);
    _touchList(list, item.updatedAt);
    _notifyListChange(list.workspaceId);
  }

  void saveListMember(ListMember member) {
    final list = listById(member.listId);
    if (list == null || (list.isTogether && !linked)) return;
    _listMembers.removeWhere((existing) => existing.id == member.id);
    _listMembers.add(member);
    _notifyListChange(list.workspaceId);
  }

  void saveListEntryRaw(
    ListEntry entry, {
    List<ListEntryItem> items = const [],
    List<ListEntryShare> shares = const [],
  }) {
    final list = listById(entry.listId);
    if (list == null || (list.isTogether && !linked)) return;
    _listEntries.removeWhere((existing) => existing.id == entry.id);
    _listEntries.add(entry);
    _listEntryItems.removeWhere((i) => i.entryId == entry.id);
    _listEntryItems.addAll(items);
    _listEntryShares.removeWhere((s) => s.entryId == entry.id);
    _listEntryShares.addAll(shares);
    _notifyListChange(list.workspaceId);
  }

  void saveListPaymentRaw(ListPayment payment) {
    final list = listById(payment.listId);
    if (list == null || (list.isTogether && !linked)) return;
    _listPayments.removeWhere((existing) => existing.id == payment.id);
    _listPayments.add(payment);
    _notifyListChange(list.workspaceId);
  }

  void setShoppingItemState(
    String listId,
    String itemId,
    ShoppingItemState nextState,
  ) {
    final list = listById(listId);
    final idx = _listItems.indexWhere(
      (i) => i.id == itemId && i.listId == listId,
    );
    if (list == null || idx < 0 || (list.isTogether && !linked)) return;
    final now = DateTime.now();
    _listItems[idx] = _listItems[idx].copyWith(
      state: nextState,
      updatedAt: now,
    );
    _touchList(list, now);
    _notifyListChange(list.workspaceId);
  }

  void removeListItem(String listId, String itemId) {
    final list = listById(listId);
    if (list == null || (list.isTogether && !linked)) return;
    final before = _listItems.length;
    _listItems.removeWhere((i) => i.id == itemId && i.listId == listId);
    if (_listItems.length == before) return;
    _touchList(list, DateTime.now());
    _notifyListChange(list.workspaceId);
  }

  void updateShoppingBillTotal(String listId, int? billTotalPaise) {
    final list = listById(listId);
    if (list == null ||
        !list.isShopping ||
        (list.isTogether && !linked) ||
        (billTotalPaise != null && billTotalPaise < 0)) {
      return;
    }
    _touchList(
      list.copyWith(
        billTotalPaise: billTotalPaise,
        clearBillTotal: billTotalPaise == null,
      ),
      DateTime.now(),
    );
    _notifyListChange(list.workspaceId);
  }

  bool saveShoppingAsSingleExpense({
    required String listId,
    required String accountId,
    required int amountPaise,
    required String category,
    required DateTime date,
    String? title,
  }) {
    final list = listById(listId);
    if (list == null ||
        !list.isShopping ||
        list.hasLinkedPurchase ||
        amountPaise <= 0 ||
        (list.isTogether && !linked)) {
      return false;
    }
    final space = list.workspaceId;
    final account = paymentAccountsFor(
      space,
      paying: true,
    ).where((a) => a.id == accountId).firstOrNull;
    if (account == null) return false;
    final now = DateTime.now();
    final tx = LedgerTransaction(
      id: 'shop-${now.microsecondsSinceEpoch}',
      workspaceId: space,
      title: (title ?? '').trim().isEmpty ? list.name : title!.trim(),
      date: date,
      kind: TransactionKind.expense,
      category: category.trim().isEmpty ? 'Groceries' : category.trim(),
      accountLabel: account.name,
      status: RecordStatus.verified,
      visibility: space == 'together' ? Visibility.shared : Visibility.private,
      split: space == 'together' ? const Split(paidByMe: true) : null,
      linkedListId: listId,
      postings: [
        Posting(account.id, -amountPaise),
        Posting('expense', amountPaise),
      ],
    );
    _touchList(
      list.copyWith(
        billTotalPaise: amountPaise,
        linkedTransactionIds: [tx.id],
        status: ListStatus.settled,
      ),
      now,
    );
    addTransaction(tx, categoryChosen: true);
    return true;
  }

  bool saveShoppingAsSplitPurchase({
    required String listId,
    required String firstAccountId,
    required int firstPaise,
    required String secondAccountId,
    required int secondPaise,
    required String category,
    required DateTime date,
    String? title,
  }) {
    final list = listById(listId);
    if (list == null ||
        !list.isShopping ||
        list.hasLinkedPurchase ||
        firstPaise <= 0 ||
        secondPaise <= 0 ||
        firstAccountId == secondAccountId ||
        (list.isTogether && !linked)) {
      return false;
    }
    final space = list.workspaceId;
    final accounts = paymentAccountsFor(space, paying: true);
    final first = accounts.where((a) => a.id == firstAccountId).firstOrNull;
    final second = accounts.where((a) => a.id == secondAccountId).firstOrNull;
    if (first == null || second == null) return false;
    final now = DateTime.now();
    final stamp = now.microsecondsSinceEpoch;
    final label = (title ?? '').trim().isEmpty ? list.name : title!.trim();
    final cleanCategory = category.trim().isEmpty
        ? 'Groceries'
        : category.trim();
    final visibility = space == 'together'
        ? Visibility.shared
        : Visibility.private;
    final split = space == 'together' ? const Split(paidByMe: true) : null;

    final tx1 = LedgerTransaction(
      id: 'shop-$stamp-1',
      workspaceId: space,
      title: '$label (1/2)',
      date: date,
      kind: TransactionKind.expense,
      category: cleanCategory,
      accountLabel: first.name,
      status: RecordStatus.verified,
      visibility: visibility,
      split: split,
      linkedListId: listId,
      postings: [
        Posting(first.id, -firstPaise),
        Posting('expense', firstPaise),
      ],
    );
    final tx2 = LedgerTransaction(
      id: 'shop-$stamp-2',
      workspaceId: space,
      title: '$label (2/2)',
      date: date,
      kind: TransactionKind.expense,
      category: cleanCategory,
      accountLabel: second.name,
      status: RecordStatus.verified,
      visibility: visibility,
      split: split,
      linkedListId: listId,
      postings: [
        Posting(second.id, -secondPaise),
        Posting('expense', secondPaise),
      ],
    );
    _touchList(
      list.copyWith(
        billTotalPaise: firstPaise + secondPaise,
        linkedTransactionIds: [tx1.id, tx2.id],
        status: ListStatus.settled,
      ),
      now,
    );
    addTransaction(tx1, categoryChosen: true);
    addTransaction(tx2, categoryChosen: true);
    return true;
  }

  /// Creates a new active Shopping list containing all `notFound` items from
  /// [sourceListId], reset to `pending`. Returns null when none are unfound.
  AppList? rollOverShoppingUnfound({
    required String sourceListId,
    String? newListName,
  }) {
    final source = listById(sourceListId);
    if (source == null ||
        !source.isShopping ||
        (source.isTogether && !linked)) {
      return null;
    }
    final unfound = shoppingUnfoundItems(itemsForList(sourceListId));
    if (unfound.isEmpty) return null;
    final now = DateTime.now();
    final targetId = 'list-${now.microsecondsSinceEpoch}';
    final cleanName = (newListName ?? '').trim().isEmpty
        ? '${source.name} (leftover)'
        : newListName!.trim();
    final nextList = AppList(
      id: targetId,
      workspaceId: source.workspaceId,
      name: cleanName,
      type: ListType.shopping,
      visibility: source.visibility,
      currency: source.currency,
      createdAt: now,
      updatedAt: now,
    );
    final carried = rollOverUnfoundItems(
      unfound: unfound,
      targetListId: targetId,
      sourceListId: source.id,
      now: now,
    );
    _lists.add(nextList);
    _listItems.addAll(carried);
    _notifyListChange(source.workspaceId);
    return nextList;
  }

  void _touchList(AppList list, DateTime now) {
    final idx = _lists.indexWhere((l) => l.id == list.id);
    final updated = list.copyWith(updatedAt: now);
    if (idx < 0) {
      _lists.add(updated);
    } else {
      _lists[idx] = updated;
    }
  }

  void _unlinkDeletedTransactionFromLists(String transactionId) {
    final now = DateTime.now();
    for (var i = 0; i < _lists.length; i++) {
      final list = _lists[i];
      if (!list.linkedTransactionIds.contains(transactionId)) continue;
      final remaining = list.linkedTransactionIds
          .where((id) => id != transactionId)
          .toList();
      _lists[i] = list.copyWith(
        linkedTransactionIds: remaining,
        status: remaining.isEmpty && list.status == ListStatus.settled
            ? ListStatus.active
            : list.status,
        updatedAt: now,
      );
    }
    for (var i = 0; i < _listEntries.length; i++) {
      final entry = _listEntries[i];
      if (entry.linkedTransactionId != transactionId) continue;
      _listEntries[i] = entry.copyWith(
        clearLinkedTransactionId: true,
        updatedAt: now,
      );
    }
    for (var i = 0; i < _listPayments.length; i++) {
      final payment = _listPayments[i];
      if (payment.linkedTransactionId != transactionId) continue;
      _listPayments[i] = payment.copyWith(
        clearLinkedTransactionId: true,
        updatedAt: now,
      );
    }
  }

  /// Migration 1: moves any legacy `PlanType.shopping` planner items into
  /// a Shopping `AppList` per workspace, idempotently via `migratedFrom`.
  bool migrateLegacyShoppingPlans() {
    var changed = false;
    final now = DateTime.now();
    for (final space in const ['me', 'together']) {
      final legacy = _items
          .where((i) => i.workspace == space && i.type == PlanType.shopping)
          .toList();
      if (legacy.isEmpty) continue;
      final migrationKey = 'plan_shopping:$space';
      final existing = _lists
          .where((l) => l.migratedFrom == migrationKey)
          .firstOrNull;
      final targetListId = existing?.id ?? 'migrated-shopping-$space';
      if (existing == null) {
        _lists.add(
          AppList(
            id: targetListId,
            workspaceId: space,
            name: 'Shopping list',
            type: ListType.shopping,
            visibility: space == 'together'
                ? ListVisibility.together
                : ListVisibility.private,
            migratedFrom: migrationKey,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }
      var order = itemsForList(targetListId).length;
      for (final item in legacy) {
        final itemId = 'migrated-item-${item.id}';
        if (!_listItems.any((x) => x.id == itemId)) {
          _listItems.add(
            ListItem(
              id: itemId,
              listId: targetListId,
              name: item.title.trim().isEmpty ? 'Item' : item.title.trim(),
              quantityMilli: 1000,
              unit: item.note.trim(),
              estimatedPaise: item.amount < 0 ? 0 : item.amount,
              state: item.done
                  ? ShoppingItemState.picked
                  : ShoppingItemState.pending,
              sortOrder: order++,
              updatedAt: now,
            ),
          );
        }
      }
      _items.removeWhere(
        (i) => i.workspace == space && i.type == PlanType.shopping,
      );
      changed = true;
    }
    return changed;
  }

  /// Migration 2 (idempotent with 0-paisa hard parity gate): migrates legacy
  /// Together `SharedExpense` and `SharedRepayment` records into monthly
  /// Together Split lists (`'together_split:YYYY-MM'`). Aborts and rolls back
  /// if migrated balance sum differs from [expectedLegacyBalancePaise] by even
  /// 1 paisa.
  ({
    bool migrated,
    int migratedBalancePaise,
    int legacyBalancePaise,
    List<AppList> lists,
    String? error,
  })
  migrateLegacyTogetherSplits({
    required String myUserId,
    required String myName,
    required String partnerUserId,
    required String partnerName,
    required List<SharedExpense> expenses,
    required List<SharedRepayment> repayments,
    required int expectedLegacyBalancePaise,
  }) {
    if (!linked) {
      return (
        migrated: false,
        migratedBalancePaise: 0,
        legacyBalancePaise: expectedLegacyBalancePaise,
        lists: const [],
        error: 'Link with a partner before migrating Together splits.',
      );
    }
    if (expenses.isEmpty && repayments.isEmpty) {
      return (
        migrated: true,
        migratedBalancePaise: 0,
        legacyBalancePaise: 0,
        lists: listsFor('together').where((l) => l.isSplit).toList(),
        error: null,
      );
    }

    final snapLists = List<AppList>.from(_lists);
    final snapMembers = List<ListMember>.from(_listMembers);
    final snapEntries = List<ListEntry>.from(_listEntries);
    final snapShares = List<ListEntryShare>.from(_listEntryShares);
    final snapPayments = List<ListPayment>.from(_listPayments);

    void rollback() {
      _lists
        ..clear()
        ..addAll(snapLists);
      _listMembers
        ..clear()
        ..addAll(snapMembers);
      _listEntries
        ..clear()
        ..addAll(snapEntries);
      _listEntryShares
        ..clear()
        ..addAll(snapShares);
      _listPayments
        ..clear()
        ..addAll(snapPayments);
    }

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final byMonth = <String, List<SharedExpense>>{};
    for (final exp in expenses) {
      final ym =
          '${exp.date.year.toString().padLeft(4, '0')}-${exp.date.month.toString().padLeft(2, '0')}';
      byMonth.putIfAbsent(ym, () => []).add(exp);
    }
    if (byMonth.isEmpty && repayments.isNotEmpty) {
      byMonth['legacy'] = const [];
    }
    final sortedKeys = byMonth.keys.toList()..sort();
    final now = DateTime.now();
    final migratedLists = <AppList>[];
    final cleanMyName = myName.trim().isEmpty ? 'Me' : myName.trim();
    final cleanPartnerName = partnerName.trim().isEmpty
        ? 'Partner'
        : partnerName.trim();

    for (final ym in sortedKeys) {
      final migrationKey = 'together_split:$ym';
      var list = _lists
          .where(
            (l) =>
                l.workspaceId == 'together' && l.migratedFrom == migrationKey,
          )
          .firstOrNull;
      final String title;
      if (ym == 'legacy') {
        title = 'Together · Settled';
      } else {
        final parts = ym.split('-');
        final y = int.parse(parts[0]);
        final m = int.parse(parts[1]);
        title = 'Together · ${months[m - 1]} $y';
      }
      if (list == null) {
        list = AppList(
          id: 'together-split-$ym',
          workspaceId: 'together',
          name: title,
          type: ListType.split,
          visibility: ListVisibility.together,
          migratedFrom: migrationKey,
          createdAt: now,
          updatedAt: now,
        );
        _lists.add(list);
      }
      migratedLists.add(list);

      var meMember = _listMembers
          .where((m) => m.listId == list!.id && m.isMe)
          .firstOrNull;
      if (meMember == null) {
        meMember = ListMember(
          id: 'together-member-$ym-me',
          listId: list.id,
          name: cleanMyName,
          userId: myUserId,
          isMe: true,
          sortOrder: 0,
          joinedAt: now,
        );
        _listMembers.add(meMember);
      }
      var partnerMember = _listMembers
          .where((m) => m.listId == list!.id && !m.isMe && !m.isKitty)
          .firstOrNull;
      if (partnerMember == null) {
        partnerMember = ListMember(
          id: 'together-member-$ym-partner',
          listId: list.id,
          name: cleanPartnerName,
          userId: partnerUserId,
          isMe: false,
          sortOrder: 1,
          joinedAt: now,
        );
        _listMembers.add(partnerMember);
      }

      final monthExpenses = [...byMonth[ym]!]
        ..sort((a, b) {
          final byDate = a.date.compareTo(b.date);
          if (byDate != 0) return byDate;
          final byTitle = a.title.compareTo(b.title);
          if (byTitle != 0) return byTitle;
          return a.amountPaise.compareTo(b.amountPaise);
        });
      for (var i = 0; i < monthExpenses.length; i++) {
        final exp = monthExpenses[i];
        final entryId = 'tlegacy-$ym-$i';
        if (_listEntries.any((e) => e.id == entryId)) continue;
        final ownerShare =
            (exp.amountPaise * exp.ownerShareBps + 5000) ~/ 10000;
        final myShare = exp.ownerId == myUserId
            ? ownerShare
            : exp.amountPaise - ownerShare;
        final partnerShare = exp.amountPaise - myShare;
        final payerId = exp.payerId == myUserId
            ? meMember.id
            : partnerMember.id;
        final entry = ListEntry(
          id: entryId,
          listId: list.id,
          title: exp.title.trim().isEmpty ? 'Shared expense' : exp.title.trim(),
          date: exp.date,
          category: 'Shared',
          payerMemberId: payerId,
          originalMinor: exp.amountPaise,
          currencyCode: 'INR',
          rateToInrMicros: 1000000,
          amountPaise: exp.amountPaise,
          splitMode: SplitMode.exact,
          updatedAt: now,
        );
        _listEntries.add(entry);
        _listEntryShares.addAll([
          ListEntryShare(
            entryId: entryId,
            memberId: meMember.id,
            sharePaise: myShare,
            inputValue: myShare,
          ),
          ListEntryShare(
            entryId: entryId,
            memberId: partnerMember.id,
            sharePaise: partnerShare,
            inputValue: partnerShare,
          ),
        ]);
      }
    }

    for (var rIdx = 0; rIdx < repayments.length; rIdx++) {
      final rep = repayments[rIdx];
      final payId = 'tlegacy-pay-$rIdx';
      if (_listPayments.any((p) => p.id == payId) || rep.amountPaise <= 0) {
        continue;
      }
      final payerIsMe = rep.payerId == myUserId;
      AppList target = migratedLists.last;
      for (final candidate in migratedLists) {
        final s = splitSummary(candidate.id);
        if (s == null) continue;
        final payerNet = payerIsMe ? s.myNetPaise : -s.myNetPaise;
        if (payerNet < 0) {
          target = candidate;
          break;
        }
      }
      final members = membersForList(target.id);
      final meMember = members.where((m) => m.isMe).first;
      final partnerMember = members.where((m) => !m.isMe).first;
      _listPayments.add(
        ListPayment(
          id: payId,
          listId: target.id,
          fromMemberId: payerIsMe ? meMember.id : partnerMember.id,
          toMemberId: payerIsMe ? partnerMember.id : meMember.id,
          amountPaise: rep.amountPaise,
          date: now,
          note: 'Legacy settlement',
          updatedAt: now,
        ),
      );
    }

    final allMigratedTogether = _lists
        .where(
          (l) =>
              l.workspaceId == 'together' &&
              (l.migratedFrom?.startsWith('together_split:') ?? false),
        )
        .toList();
    var migratedBalance = 0;
    for (final l in allMigratedTogether) {
      migratedBalance += splitSummary(l.id)?.myNetPaise ?? 0;
    }

    if (migratedBalance != expectedLegacyBalancePaise) {
      rollback();
      return (
        migrated: false,
        migratedBalancePaise: migratedBalance,
        legacyBalancePaise: expectedLegacyBalancePaise,
        lists: const [],
        error:
            'Together split balance mismatch (${money(migratedBalance)} vs ${money(expectedLegacyBalancePaise)}). Keeping legacy split view.',
      );
    }

    _notifyListChange('together');
    return (
      migrated: true,
      migratedBalancePaise: migratedBalance,
      legacyBalancePaise: expectedLegacyBalancePaise,
      lists: allMigratedTogether,
      error: null,
    );
  }
}
