import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide ListType;

import '../application/together_repository.dart';
import '../domain/couple_link.dart';
import '../domain/list_split_engine.dart';
import '../domain/lists.dart';
import '../domain/shared_finances.dart';

class SupabaseTogetherRepository
    implements TogetherRepository, TogetherListsGateway {
  SupabaseTogetherRepository(this._client, this._owner);

  final SupabaseClient _client;
  final String _owner;
  TogetherOverview? _cached;
  final Map<String, String> _remoteIds = {};

  @override
  TogetherOverview? get cached =>
      _client.auth.currentUser?.id == _owner ? _cached : null;

  SupabaseClient get _db {
    if (_client.auth.currentUser?.id != _owner) {
      _cached = null;
      throw StateError('The signed-in account changed');
    }
    return _client;
  }

  Future<T> _guard<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on PostgrestException catch (error) {
      throw TogetherFailure(_friendlyMessage(error.message, error.code));
    } on AuthException {
      throw const TogetherFailure('Please sign in again to continue.');
    }
  }

  String _friendlyMessage(String raw, String? code) {
    final lower = raw.toLowerCase();
    if (lower.contains('balance changed')) {
      return 'Shared balance changed. Refreshing latest records.';
    }
    if (lower.contains('contribution exceeds')) {
      return 'Contribution exceeds the remaining goal target.';
    }
    if (lower.contains('too many') || lower.contains('rate')) {
      return 'Too many attempts. Please wait a few minutes and try again.';
    }
    if (lower.contains('sign in') || code == '42501') {
      return 'Please sign in again to continue.';
    }
    return 'Could not update the shared space. Refresh to check the latest records.';
  }

  @override
  Future<TogetherOverview> refresh() => _guard(() async {
    final db = _db;
    final workspace = await db
        .from('workspaces')
        .select('id,couple_link_id')
        .eq('kind', 'together')
        .maybeSingle();
    if (workspace == null) {
      final invite = await db
          .from('pairing_invites')
          .select('code,expires_at')
          .maybeSingle();
      final expiresAt = invite == null
          ? null
          : DateTime.tryParse(invite['expires_at'] as String? ?? '');
      final validInvite =
          invite != null &&
          expiresAt != null &&
          expiresAt.isAfter(DateTime.now());
      return _cached = TogetherOverview(
        memberId: _owner,
        inviteCode: validInvite ? invite['code'] as String : null,
        inviteExpiresAt: validInvite ? expiresAt : null,
      );
    }
    final workspaceId = workspace['id'] as String;
    final link = await db
        .from('couple_links')
        .select('user_a,user_b,linked_at')
        .eq('id', workspace['couple_link_id'])
        .single();
    final partnerId =
        (link['user_a'] == _owner ? link['user_b'] : link['user_a']) as String;
    final linkedAt = DateTime.tryParse(link['linked_at'] as String? ?? '');
    final partnerProfileFuture = db
        .from('profiles')
        .select('display_name')
        .eq('id', partnerId)
        .maybeSingle();
    final results = await Future.wait<List<Map<String, dynamic>>>([
      db
          .from('accounts')
          .select('id,name,kind')
          .eq('workspace_id', workspaceId)
          .eq('visibility', 'shared'),
      db.from('goals').select().eq('workspace_id', workspaceId),
      db
          .from('shared_month_totals')
          .select()
          .eq('workspace_id', workspaceId)
          .order('month_start', ascending: false),
      db.from('shared_budgets').select().eq('workspace_id', workspaceId),
      _pages(
        (offset, end) => db
            .from('transactions')
            .select(
              'id,title,occurred_on,owner_id,paid_by,owner_share_bps,postings(amount_paise)',
            )
            .eq('workspace_id', workspaceId)
            .eq('visibility', 'shared')
            .eq('kind', 'expense')
            .order('occurred_on', ascending: false)
            .order('id')
            .range(offset, end),
      ),
      _pages(
        (offset, end) => db
            .from('settlements')
            .select('id,payer_id,amount_paise')
            .eq('workspace_id', workspaceId)
            .order('id')
            .range(offset, end),
      ),
    ]);
    final partnerProfile = await partnerProfileFuture;
    final rawName = (partnerProfile?['display_name'] as String? ?? '').trim();
    String? accountId(String kind) =>
        results[0].where((row) => row['kind'] == kind).firstOrNull?['id']
            as String?;

    return _cached = TogetherOverview(
      memberId: _owner,
      workspaceId: workspaceId,
      partnerId: partnerId,
      partnerName: rawName.isEmpty ? null : rawName,
      linkedAt: linkedAt,
      walletId: accountId('asset'),
      expenseAccountId: accountId('expense'),
      goals: results[1].map(
        (row) => (
          id: row['id'] as String,
          ownerId: row['owner_id'] as String,
          title: row['title'] as String,
          savedPaise: row['saved_paise'] as int,
          targetPaise: row['target_paise'] as int,
        ),
      ),
      summaries: results[2].map(
        (row) => (
          ownerId: row['owner_id'] as String,
          month: row['month_start'] as String,
          incomePaise: row['income_paise'] as int,
          expensePaise: row['expense_paise'] as int,
        ),
      ),
      budgets: results[3].map(
        (row) => (
          id: row['id'] as String,
          title: row['title'] as String,
          limitPaise: row['limit_paise'] as int,
        ),
      ),
      expenses: results[4].map(_expenseFromRow),
      repayments: results[5].map(
        (row) => (
          payerId: row['payer_id'] as String,
          amountPaise: row['amount_paise'] as int,
        ),
      ),
    );
  });

  SharedExpense _expenseFromRow(Map<String, dynamic> row) => SharedExpense(
    title: row['title'] as String,
    date: DateTime.parse(row['occurred_on'] as String),
    amountPaise: (row['postings'] as List).fold<int>(
      0,
      (total, posting) =>
          total + (posting['amount_paise'] as int).clamp(0, 1 << 60),
    ),
    ownerId: row['owner_id'] as String,
    payerId: row['paid_by'] as String? ?? '',
    ownerShareBps: row['owner_share_bps'] as int? ?? 5000,
  );

  Future<List<Map<String, dynamic>>> _pages(
    Future<List<Map<String, dynamic>>> Function(int, int) fetch,
  ) async {
    const pageSize = 200;
    final result = <Map<String, dynamic>>[];
    while (true) {
      final page = await fetch(result.length, result.length + pageSize - 1);
      result.addAll(page);
      if (page.length < pageSize) return result;
    }
  }

  @override
  Future<void> createInvite() =>
      _guard(() async => await _db.rpc('create_pairing_invite'));

  @override
  Future<void> cancelInvite(String code) => _guard(
    () async => await _db.from('pairing_invites').delete().eq('code', code),
  );

  @override
  Future<bool> join(String code) async {
    final normalized = normalizePairingCode(code);
    if (normalized == null) return false;
    return await _guard(
          () => _db.rpc('join_couple_limited', params: {'p_code': normalized}),
        ) !=
        null;
  }

  @override
  Future<void> leave() => _guard(() async => await _db.rpc('leave_couple'));

  Future<String> _createAccount(
    String workspaceId,
    String name,
    String kind,
    String icon,
  ) async {
    final row = await _db
        .from('accounts')
        .insert({
          'workspace_id': workspaceId,
          'name': name,
          'kind': kind,
          'visibility': 'shared',
          'icon': icon,
        })
        .select()
        .single();
    return row['id'] as String;
  }

  @override
  Future<void> recordExpense(
    TogetherOverview overview, {
    required String title,
    required int amountPaise,
    required bool paidByMe,
    required int shareBps,
  }) => _guard(() async {
    final workspace = overview.workspaceId;
    if (workspace == null) {
      throw const TogetherFailure(
        'Link with a partner before recording shared expenses.',
      );
    }
    final payer = paidByMe ? _owner : overview.partnerId;
    if (payer == null) {
      throw const TogetherFailure(
        'Refresh the shared space to load your partner details.',
      );
    }
    final wallet =
        overview.walletId ??
        await _createAccount(workspace, 'Shared cash', 'asset', 'cash');
    final expense =
        overview.expenseAccountId ??
        await _createAccount(
          workspace,
          'Shared expenses',
          'expense',
          'expense',
        );
    await _db.rpc(
      'record_transaction',
      params: {
        'p_workspace_id': workspace,
        'p_title': title,
        'p_kind': 'expense',
        'p_postings': [
          {'account_id': wallet, 'amount_paise': -amountPaise},
          {'account_id': expense, 'amount_paise': amountPaise},
        ],
        'p_visibility': 'shared',
        'p_paid_by': payer,
        'p_owner_share_bps': shareBps,
        'p_status': 'verified',
      },
    );
  });

  @override
  Future<void> settle(int expectedPaise, int amountPaise) => _guard(() async {
    await _db.rpc(
      'settle_shared',
      params: {'p_expected': expectedPaise, 'p_amount': amountPaise},
    );
  });

  @override
  Future<void> publishTotals(
    String workspaceId,
    SharedMonthlyTotals totals, {
    required bool replace,
  }) => _guard(() async {
    final values = {
      'income_paise': totals.incomePaise,
      'expense_paise': totals.expensePaise,
    };
    if (replace) {
      await _db
          .from('shared_month_totals')
          .update(values)
          .eq('workspace_id', workspaceId)
          .eq('owner_id', _owner)
          .eq('month_start', totals.month);
    } else {
      await _db.from('shared_month_totals').insert({
        ...values,
        'workspace_id': workspaceId,
        'owner_id': _owner,
        'month_start': totals.month,
      });
    }
  });

  @override
  Future<void> removeTotals(String workspaceId, String month) =>
      _guard(() async {
        await _db
            .from('shared_month_totals')
            .delete()
            .eq('workspace_id', workspaceId)
            .eq('owner_id', _owner)
            .eq('month_start', month);
      });

  @override
  Future<void> addBudget(String workspaceId, String title, int limitPaise) =>
      _guard(() async {
        await _db.from('shared_budgets').insert({
          'workspace_id': workspaceId,
          'title': title,
          'limit_paise': limitPaise,
        });
      });

  @override
  Future<void> addGoal(String workspaceId, String title, int targetPaise) =>
      _guard(() async {
        await _db.from('goals').insert({
          'workspace_id': workspaceId,
          'title': title,
          'target_paise': targetPaise,
        });
      });

  @override
  Future<void> contribute(String goalId, int amountPaise) => _guard(() async {
    await _db.rpc(
      'contribute_shared_goal',
      params: {'p_goal': goalId, 'p_amount': amountPaise},
    );
  });

  // Row access hides rows this member can't change, so an update that reaches
  // none is reported instead of looking saved.
  @override
  Future<void> updateBudget(String budgetId, String title, int limitPaise) =>
      _guard(() async {
        await _db
            .from('shared_budgets')
            .update({'title': title, 'limit_paise': limitPaise})
            .eq('id', budgetId)
            .select('id')
            .single();
      });

  @override
  Future<void> removeBudget(String budgetId) => _guard(() async {
    await _db.from('shared_budgets').delete().eq('id', budgetId);
  });

  @override
  Future<void> updateGoal(String goalId, String title, int targetPaise) =>
      _guard(() async {
        await _db
            .from('goals')
            .update({'title': title, 'target_paise': targetPaise})
            .eq('id', goalId)
            .select('id')
            .single();
      });

  @override
  Future<void> removeGoal(String goalId) => _guard(() async {
    await _db.from('goals').delete().eq('id', goalId);
  });

  Future<String> _uuidFor(
    String workspaceId,
    String namespace,
    String localId,
  ) async {
    final cached = _remoteIds['$workspaceId:$namespace:$localId'];
    if (cached != null) return cached;
    final hash = await Sha256().hash(
      utf8.encode('$workspaceId:$namespace:$localId'),
    );
    final b = List<int>.from(hash.bytes.take(16));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hex(int v) => v.toRadixString(16).padLeft(2, '0');
    final s = b.map(hex).join();
    final uuid =
        '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20, 32)}';
    _remoteIds['$workspaceId:$namespace:$localId'] = uuid;
    return uuid;
  }

  @override
  Future<TogetherListsSnapshot> fetchTogetherLists(
    String workspaceId,
  ) => _guard(() async {
    final db = _db;
    final listRows = await db
        .from('lists')
        .select()
        .eq('workspace_id', workspaceId)
        .eq('visibility', 'together')
        .order('updated_at', ascending: false);
    if (listRows.isEmpty) return const TogetherListsSnapshot();

    final listUuids = <String>[];
    final listLocalByUuid = <String, String>{};
    final lists = <AppList>[];
    for (final row in listRows) {
      final uuid = row['id'] as String;
      final localId = (row['local_id'] as String?) ?? uuid;
      _remoteIds['$workspaceId:list:$localId'] = uuid;
      listUuids.add(uuid);
      listLocalByUuid[uuid] = localId;
    }
    for (final row in listRows) {
      final uuid = row['id'] as String;
      final localId = listLocalByUuid[uuid]!;
      lists.add(
        AppList(
          id: localId,
          workspaceId: 'together',
          name: row['name'] as String,
          type: ListType.values.firstWhere(
            (t) => t.name == row['type'],
            orElse: () => ListType.shopping,
          ),
          visibility: ListVisibility.together,
          currency: (row['currency'] as String?) ?? 'INR',
          status: ListStatus.values.firstWhere(
            (s) => s.name == row['status'],
            orElse: () => ListStatus.active,
          ),
          lockedAt: DateTime.tryParse((row['locked_at'] ?? '') as String)
              ?.toLocal(),
          billTotalPaise: (row['bill_total_paise'] as num?)?.toInt(),
          linkedTransactionIds: List<String>.from(
            (row['linked_transaction_ids'] as List?) ?? const [],
          ),
          migratedFrom: row['migrated_from'] as String?,
          createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
          updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
        ),
      );
    }

    final childResults = await Future.wait<List<Map<String, dynamic>>>([
      db
          .from('list_items')
          .select()
          .inFilter('list_id', listUuids)
          .order('sort_order'),
      db
          .from('list_members')
          .select()
          .inFilter('list_id', listUuids)
          .order('sort_order'),
      db
          .from('list_entries')
          .select()
          .inFilter('list_id', listUuids)
          .order('occurred_on', ascending: false),
      db
          .from('list_payments')
          .select()
          .inFilter('list_id', listUuids)
          .order('occurred_on', ascending: false),
    ]);

    final items = <ListItem>[];
    for (final row in childResults[0]) {
      final uuid = row['id'] as String;
      final localId = (row['local_id'] as String?) ?? uuid;
      _remoteIds['$workspaceId:listitem:$localId'] = uuid;
      final carriedUuid = row['carried_from_list_id'] as String?;
      items.add(
        ListItem(
          id: localId,
          listId:
              listLocalByUuid[row['list_id'] as String] ??
              row['list_id'] as String,
          name: row['name'] as String,
          quantityMilli: (row['quantity_milli'] as num).toInt(),
          unit: (row['unit'] as String?) ?? '',
          estimatedPaise: (row['estimated_paise'] as num).toInt(),
          actualPaise: (row['actual_paise'] as num?)?.toInt(),
          state: ShoppingItemState.values.firstWhere(
            (s) => s.name == row['state'],
            orElse: () => ShoppingItemState.pending,
          ),
          carriedFromListId: carriedUuid == null
              ? null
              : (listLocalByUuid[carriedUuid] ?? carriedUuid),
          sortOrder: (row['sort_order'] as num).toInt(),
          updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
        ),
      );
    }

    final memberLocalByUuid = <String, String>{};
    final members = <ListMember>[];
    for (final row in childResults[1]) {
      final uuid = row['id'] as String;
      final localId = (row['local_id'] as String?) ?? uuid;
      _remoteIds['$workspaceId:listmember:$localId'] = uuid;
      memberLocalByUuid[uuid] = localId;
      final userId = row['user_id'] as String?;
      members.add(
        ListMember(
          id: localId,
          listId:
              listLocalByUuid[row['list_id'] as String] ??
              row['list_id'] as String,
          name: row['name'] as String,
          upiId: row['upi_id'] as String?,
          userId: userId,
          isMe: userId != null ? userId == _owner : row['is_me'] == true,
          isKitty: row['is_kitty'] == true,
          coupleUnitId: row['couple_unit_id'] as String?,
          joinedAt: DateTime.parse(row['joined_at'] as String).toLocal(),
          leftAt: DateTime.tryParse((row['left_at'] ?? '') as String)
              ?.toLocal(),
          sortOrder: (row['sort_order'] as num).toInt(),
          archived: row['archived'] == true,
        ),
      );
    }

    final entryUuids = <String>[];
    final entryLocalByUuid = <String, String>{};
    final entries = <ListEntry>[];
    for (final row in childResults[2]) {
      final uuid = row['id'] as String;
      final localId = (row['local_id'] as String?) ?? uuid;
      _remoteIds['$workspaceId:listentry:$localId'] = uuid;
      entryUuids.add(uuid);
      entryLocalByUuid[uuid] = localId;
    }
    for (final row in childResults[2]) {
      final uuid = row['id'] as String;
      final localId = entryLocalByUuid[uuid]!;
      final refundUuid = row['refund_of_entry_id'] as String?;
      final payerUuid = row['payer_member_id'] as String?;
      entries.add(
        ListEntry(
          id: localId,
          listId:
              listLocalByUuid[row['list_id'] as String] ??
              row['list_id'] as String,
          title: row['title'] as String,
          date: DateTime.parse(row['occurred_on'] as String),
          category: (row['category'] as String?) ?? 'Other',
          note: (row['note'] as String?) ?? '',
          kind: ListEntryKind.values.firstWhere(
            (k) => k.name == row['kind'],
            orElse: () => ListEntryKind.expense,
          ),
          refundOfEntryId: refundUuid == null
              ? null
              : (entryLocalByUuid[refundUuid] ?? refundUuid),
          payerMemberId: payerUuid == null
              ? null
              : (memberLocalByUuid[payerUuid] ?? payerUuid),
          originalMinor: (row['original_minor'] as num).toInt(),
          currencyCode: (row['currency_code'] as String?) ?? 'INR',
          rateToInrMicros: (row['rate_to_inr_micros'] as num).toInt(),
          amountPaise: (row['amount_paise'] as num).toInt(),
          splitMode: SplitMode.values.firstWhere(
            (m) => m.name == row['split_mode'],
            orElse: () => SplitMode.equal,
          ),
          taxPaise: (row['tax_paise'] as num?)?.toInt() ?? 0,
          tipPaise: (row['tip_paise'] as num?)?.toInt() ?? 0,
          discountPaise: (row['discount_paise'] as num?)?.toInt() ?? 0,
          linkedTransactionId: row['linked_transaction_id'] as String?,
          linkedPlannerItemId: row['linked_planner_item_id'] as String?,
          occurrenceKey: row['occurrence_key'] as String?,
          updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
        ),
      );
    }

    final entryItems = <ListEntryItem>[];
    final entryShares = <ListEntryShare>[];
    if (entryUuids.isNotEmpty) {
      final itemAndShareRows = await Future.wait<List<Map<String, dynamic>>>([
        db
            .from('list_entry_items')
            .select()
            .inFilter('entry_id', entryUuids)
            .order('sort_order'),
        db.from('list_entry_shares').select().inFilter('entry_id', entryUuids),
      ]);
      for (final row in itemAndShareRows[0]) {
        final uuid = row['id'] as String;
        final localId = (row['local_id'] as String?) ?? uuid;
        _remoteIds['$workspaceId:listentryitem:$localId'] = uuid;
        final rawIds = List<String>.from(
          (row['participant_member_ids'] as List?) ?? const [],
        );
        entryItems.add(
          ListEntryItem(
            id: localId,
            entryId:
                entryLocalByUuid[row['entry_id'] as String] ??
                row['entry_id'] as String,
            name: row['name'] as String,
            amountPaise: (row['amount_paise'] as num).toInt(),
            participantMemberIds: [
              for (final id in rawIds) memberLocalByUuid[id] ?? id,
            ],
            sortOrder: (row['sort_order'] as num).toInt(),
          ),
        );
      }
      for (final row in itemAndShareRows[1]) {
        final eUuid = row['entry_id'] as String;
        final mUuid = row['member_id'] as String;
        entryShares.add(
          ListEntryShare(
            entryId: entryLocalByUuid[eUuid] ?? eUuid,
            memberId: memberLocalByUuid[mUuid] ?? mUuid,
            sharePaise: (row['share_paise'] as num).toInt(),
            inputValue: (row['input_value'] as num).toInt(),
            included: row['included'] != false,
          ),
        );
      }
    }

    final payments = <ListPayment>[];
    for (final row in childResults[3]) {
      final uuid = row['id'] as String;
      final localId = (row['local_id'] as String?) ?? uuid;
      _remoteIds['$workspaceId:listpayment:$localId'] = uuid;
      final fromUuid = row['from_member_id'] as String;
      final toUuid = row['to_member_id'] as String;
      payments.add(
        ListPayment(
          id: localId,
          listId:
              listLocalByUuid[row['list_id'] as String] ??
              row['list_id'] as String,
          fromMemberId: memberLocalByUuid[fromUuid] ?? fromUuid,
          toMemberId: memberLocalByUuid[toUuid] ?? toUuid,
          amountPaise: (row['amount_paise'] as num).toInt(),
          date: DateTime.parse(row['occurred_on'] as String),
          note: (row['note'] as String?) ?? '',
          linkedTransactionId: row['linked_transaction_id'] as String?,
          updatedAt: DateTime.parse(row['updated_at'] as String).toLocal(),
        ),
      );
    }

    return TogetherListsSnapshot(
      lists: lists,
      items: items,
      members: members,
      entries: entries,
      entryItems: entryItems,
      entryShares: entryShares,
      payments: payments,
    );
  });

  @override
  Future<void> pushTogetherLists(
    String workspaceId,
    TogetherListsSnapshot snapshot,
  ) => _guard(() async {
    final db = _db;
    final listRows = <Map<String, dynamic>>[];
    final keptListUuids = <String>[];
    for (final l in snapshot.lists) {
      final uuid = await _uuidFor(workspaceId, 'list', l.id);
      keptListUuids.add(uuid);
      listRows.add({
        'id': uuid,
        'workspace_id': workspaceId,
        'local_id': l.id,
        'name': l.name,
        'type': l.type.name,
        'visibility': 'together',
        'currency': l.currency,
        'status': l.status.name,
        'locked_at': l.lockedAt?.toUtc().toIso8601String(),
        'bill_total_paise': l.billTotalPaise,
        'linked_transaction_ids': l.linkedTransactionIds,
        'migrated_from': l.migratedFrom,
        'created_at': l.createdAt.toUtc().toIso8601String(),
        'updated_at': l.updatedAt.toUtc().toIso8601String(),
      });
    }

    final existingLists = await db
        .from('lists')
        .select('id')
        .eq('workspace_id', workspaceId)
        .eq('visibility', 'together');
    for (final row in existingLists) {
      final existingId = row['id'] as String;
      if (!keptListUuids.contains(existingId)) {
        await db.from('lists').delete().eq('id', existingId);
      }
    }
    if (listRows.isEmpty) return;
    await db.from('lists').upsert(listRows, onConflict: 'id');

    final itemRows = <Map<String, dynamic>>[
      for (final i in snapshot.items)
        {
          'id': await _uuidFor(workspaceId, 'listitem', i.id),
          'list_id': await _uuidFor(workspaceId, 'list', i.listId),
          'local_id': i.id,
          'name': i.name,
          'quantity_milli': i.quantityMilli,
          'unit': i.unit,
          'estimated_paise': i.estimatedPaise,
          'actual_paise': i.actualPaise,
          'state': i.state.name,
          'carried_from_list_id': i.carriedFromListId == null
              ? null
              : await _uuidFor(workspaceId, 'list', i.carriedFromListId!),
          'sort_order': i.sortOrder,
          'updated_at': i.updatedAt.toUtc().toIso8601String(),
        },
    ];
    final memberRows = <Map<String, dynamic>>[
      for (final m in snapshot.members)
        {
          'id': await _uuidFor(workspaceId, 'listmember', m.id),
          'list_id': await _uuidFor(workspaceId, 'list', m.listId),
          'local_id': m.id,
          'name': m.name,
          'upi_id': m.upiId,
          'user_id': m.userId ?? (m.isMe ? _owner : null),
          'is_me': m.isMe,
          'is_kitty': m.isKitty,
          'couple_unit_id': m.coupleUnitId,
          'joined_at': m.joinedAt.toUtc().toIso8601String(),
          'left_at': m.leftAt?.toUtc().toIso8601String(),
          'sort_order': m.sortOrder,
          'archived': m.archived,
        },
    ];
    final entryRows = <Map<String, dynamic>>[
      for (final e in snapshot.entries)
        {
          'id': await _uuidFor(workspaceId, 'listentry', e.id),
          'list_id': await _uuidFor(workspaceId, 'list', e.listId),
          'local_id': e.id,
          'title': e.title,
          'occurred_on': e.date.toIso8601String().split('T').first,
          'category': e.category,
          'note': e.note,
          'kind': e.kind.name,
          'refund_of_entry_id': e.refundOfEntryId == null
              ? null
              : await _uuidFor(workspaceId, 'listentry', e.refundOfEntryId!),
          'payer_member_id': e.payerMemberId == null
              ? null
              : await _uuidFor(workspaceId, 'listmember', e.payerMemberId!),
          'original_minor': e.originalMinor,
          'currency_code': e.currencyCode,
          'rate_to_inr_micros': e.rateToInrMicros,
          'amount_paise': e.amountPaise,
          'split_mode': e.splitMode.name,
          'tax_paise': e.taxPaise,
          'tip_paise': e.tipPaise,
          'discount_paise': e.discountPaise,
          'occurrence_key': e.occurrenceKey,
          'updated_at': e.updatedAt.toUtc().toIso8601String(),
        },
    ];
    final paymentRows = <Map<String, dynamic>>[
      for (final p in snapshot.payments)
        {
          'id': await _uuidFor(workspaceId, 'listpayment', p.id),
          'list_id': await _uuidFor(workspaceId, 'list', p.listId),
          'local_id': p.id,
          'from_member_id': await _uuidFor(
            workspaceId,
            'listmember',
            p.fromMemberId,
          ),
          'to_member_id': await _uuidFor(
            workspaceId,
            'listmember',
            p.toMemberId,
          ),
          'amount_paise': p.amountPaise,
          'occurred_on': p.date.toIso8601String().split('T').first,
          'note': p.note,
          'updated_at': p.updatedAt.toUtc().toIso8601String(),
        },
    ];

    if (itemRows.isNotEmpty) {
      await db.from('list_items').upsert(itemRows, onConflict: 'id');
    }
    if (memberRows.isNotEmpty) {
      await db.from('list_members').upsert(memberRows, onConflict: 'id');
    }
    if (entryRows.isNotEmpty) {
      await db.from('list_entries').upsert(entryRows, onConflict: 'id');
    }
    if (paymentRows.isNotEmpty) {
      await db.from('list_payments').upsert(paymentRows, onConflict: 'id');
    }

    // Prune deleted child rows in kept lists so deletions sync across devices.
    final keptItemIds = {for (final r in itemRows) r['id'] as String};
    final existingItems = await db
        .from('list_items')
        .select('id')
        .inFilter('list_id', keptListUuids);
    for (final r in existingItems) {
      final id = r['id'] as String;
      if (!keptItemIds.contains(id)) {
        await db.from('list_items').delete().eq('id', id);
      }
    }
    final keptPaymentIds = {for (final r in paymentRows) r['id'] as String};
    final existingPayments = await db
        .from('list_payments')
        .select('id')
        .inFilter('list_id', keptListUuids);
    for (final r in existingPayments) {
      final id = r['id'] as String;
      if (!keptPaymentIds.contains(id)) {
        await db.from('list_payments').delete().eq('id', id);
      }
    }
    final keptEntryIds = {for (final r in entryRows) r['id'] as String};
    final existingEntries = await db
        .from('list_entries')
        .select('id')
        .inFilter('list_id', keptListUuids);
    for (final r in existingEntries) {
      final id = r['id'] as String;
      if (!keptEntryIds.contains(id)) {
        await db.from('list_entries').delete().eq('id', id);
      }
    }

    final entryItemRows = <Map<String, dynamic>>[
      for (final ei in snapshot.entryItems)
        {
          'id': await _uuidFor(workspaceId, 'listentryitem', ei.id),
          'entry_id': await _uuidFor(workspaceId, 'listentry', ei.entryId),
          'local_id': ei.id,
          'name': ei.name,
          'amount_paise': ei.amountPaise,
          'participant_member_ids': [
            for (final mid in ei.participantMemberIds)
              await _uuidFor(workspaceId, 'listmember', mid),
          ],
          'sort_order': ei.sortOrder,
        },
    ];
    final entryShareRows = <Map<String, dynamic>>[
      for (final es in snapshot.entryShares)
        {
          'entry_id': await _uuidFor(workspaceId, 'listentry', es.entryId),
          'member_id': await _uuidFor(workspaceId, 'listmember', es.memberId),
          'share_paise': es.sharePaise,
          'input_value': es.inputValue,
          'included': es.included,
        },
    ];
    if (entryItemRows.isNotEmpty) {
      await db.from('list_entry_items').upsert(entryItemRows, onConflict: 'id');
    }
    if (entryShareRows.isNotEmpty) {
      await db
          .from('list_entry_shares')
          .upsert(entryShareRows, onConflict: 'entry_id,member_id');
    }
  });
}
