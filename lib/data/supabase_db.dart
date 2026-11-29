import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_state.dart';
import '../domain/ledger.dart';

/// Persists the authenticated user's personal book into normalized
/// Supabase Postgres tables (`accounts`, `transactions`, `postings`,
/// `goals`, `budgets`, `planner_items`, `debts`).
class SupabaseDbService {
  SupabaseDbService(this.owner, this.book);
  final String owner;
  final AppController book;
  String? _workspaceId;

  SupabaseClient get _db => Supabase.instance.client;
  bool get active => _db.auth.currentUser?.id == owner;

  Future<String?> _personalWorkspaceId() async {
    if (_workspaceId != null) return _workspaceId;
    if (!active) return null;
    final row = await _db
        .from('workspaces')
        .select('id')
        .eq('kind', 'personal')
        .eq('owner_id', owner)
        .maybeSingle();
    _workspaceId = row?['id'] as String?;
    return _workspaceId;
  }

  /// Deterministically maps any local ID to a valid RFC-4122 UUID string.
  Future<String> _uuidFor(String namespace, String localId) async {
    final hash = await Sha256().hash(utf8.encode('$owner:$namespace:$localId'));
    final b = List<int>.from(hash.bytes.take(16));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    String hex(int v) => v.toRadixString(16).padLeft(2, '0');
    final s = b.map(hex).join();
    return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20, 32)}';
  }

  Future<void> pushBook() async {
    final space = await _personalWorkspaceId();
    if (space == null || !active) return;

    final accounts = book.repo.accountsFor('me');
    final accountRows = <Map<String, dynamic>>[
      for (final a in accounts)
        {
          'id': await _uuidFor('acct', a.id),
          'workspace_id': space,
          'name': a.name,
          'kind': a.kind.name,
          'visibility': 'private',
          'opening_paise': a.openingPaise,
          'icon': a.icon,
          'color_value': a.colorValue,
        },
    ];
    final txs = book.repo.transactionsFor('me');
    final usedVirtual = <String>{
      for (final t in txs)
        for (final p in t.postings)
          if (const {'income', 'expense', 'equity'}.contains(p.accountId))
            p.accountId,
    };
    for (final v in usedVirtual) {
      accountRows.add({
        'id': await _uuidFor('acct', v),
        'workspace_id': space,
        'name': v[0].toUpperCase() + v.substring(1),
        'kind': v == 'equity' ? 'equity' : v,
        'visibility': 'private',
        'opening_paise': 0,
        'icon': v == 'equity' ? 'bank' : v,
      });
    }
    if (accountRows.isNotEmpty) {
      await _db.from('accounts').upsert(accountRows);
    }

    if (txs.isNotEmpty) {
      await _db.from('transactions').upsert([
        for (final t in txs)
          {
            'id': await _uuidFor('tx', t.id),
            'workspace_id': space,
            'title': t.title,
            'occurred_on': t.date.toIso8601String().split('T').first,
            'kind': t.kind.name,
            'category': t.category,
            'account_label': t.accountLabel,
            'status': t.status == RecordStatus.needsReview
                ? 'needs_review'
                : t.status.name,
            'visibility': 'private',
            'refund_of': t.refundOf == null
                ? null
                : await _uuidFor('tx', t.refundOf!),
            'labels': t.labels,
          },
      ]);
      for (final t in txs) {
        final txUuid = await _uuidFor('tx', t.id);
        final existing = await _db
            .from('postings')
            .select('id')
            .eq('transaction_id', txUuid)
            .limit(1);
        if ((existing as List).isEmpty) {
          await _db.from('postings').insert([
            for (final p in t.postings)
              {
                'transaction_id': txUuid,
                'account_id': await _uuidFor('acct', p.accountId),
                'amount_paise': p.amountPaise,
              },
          ]);
        }
      }
    }

    final goals = book.repo.goalsFor('me');
    if (goals.isNotEmpty) {
      await _db.from('goals').upsert([
        for (final g in goals)
          {
            'id': await _uuidFor('goal', g.id),
            'workspace_id': space,
            'title': g.title,
            'saved_paise': g.savedPaise,
            'target_paise': g.targetPaise,
            'target_date': g.targetDate?.toIso8601String().split('T').first,
            'detail': g.detail,
            'icon': g.icon,
          },
      ]);
    }

    final budgets = book.budgetsFor('me');
    if (budgets.isNotEmpty) {
      await _db.from('budgets').upsert([
        for (final b in budgets)
          {
            'id': await _uuidFor('budget', b.id),
            'workspace_id': space,
            'title': b.title,
            'limit_paise': b.limitPaise,
            'period_months': b.periodMonths,
            'category': b.category,
          },
      ]);
    }

    final items = book.itemsFor('me');
    if (items.isNotEmpty) {
      await _db.from('planner_items').upsert([
        for (final i in items)
          {
            'id': await _uuidFor('plan', i.id),
            'workspace_id': space,
            'type': i.type.name,
            'title': i.title,
            'amount_paise': i.amount,
            'due_date': i.date?.toIso8601String().split('T').first,
            'note': i.note,
            'account_id': i.account.isEmpty
                ? null
                : await _uuidFor('acct', i.account),
            'interval_months': i.interval,
            'anchor_day': i.anchorDay,
            'done': i.done,
            'auto_post': i.autoPost,
            'basis_paise': i.basis,
            'attachment': i.attachment,
            'cycle_start': i.cycleStart?.toIso8601String().split('T').first,
          },
      ]);
    }

    final debts = book.debtsFor('me');
    if (debts.isNotEmpty) {
      await _db.from('debts').upsert([
        for (final d in debts)
          {
            'id': await _uuidFor('debt', d.id),
            'workspace_id': space,
            'kind': d.kind.name,
            'person': d.person,
            'amount_paise': d.amountPaise,
            'repaid_paise': d.repaidPaise,
            'occurred_on': d.date.toIso8601String().split('T').first,
            'due_date': d.dueDate?.toIso8601String().split('T').first,
            'closed_on': d.closedDate?.toIso8601String().split('T').first,
            'note': d.note,
            'account_id': d.accountId == null
                ? null
                : await _uuidFor('acct', d.accountId!),
            'status': d.status.name,
          },
      ]);
    }
  }
}
