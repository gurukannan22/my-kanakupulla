import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/together_repository.dart';
import '../domain/couple_link.dart';
import '../domain/shared_finances.dart';

class SupabaseTogetherRepository implements TogetherRepository {
  SupabaseTogetherRepository(this._client, this._owner);

  final SupabaseClient _client;
  final String _owner;
  TogetherOverview? _cached;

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
}
