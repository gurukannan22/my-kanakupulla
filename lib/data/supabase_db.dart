import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_controller.dart';
import '../domain/account_credit.dart';
import '../domain/bank_details.dart';
import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/planner.dart';
import '../domain/planned_payment.dart';
import 'in_memory_ledger.dart';

/// Persists and retrieves the authenticated user's personal book in Supabase
/// Postgres (`personal_book_meta`, `accounts`, `transactions`, `postings`,
/// `goals`, `budgets`, `planner_items`, `debts`).
///
/// Uses atomic RPCs to sync and read the personal book
/// and tracks an in-memory payload digest so unchanged books trigger zero
/// Postgres reads or writes.
class SupabaseDbService {
  SupabaseDbService(this.owner, this.book, {this.client});

  final String owner;
  final AppController book;
  final SupabaseClient? client;

  String? _workspaceId;
  String? _lastSyncedDigest;

  bool get active {
    final db = client;
    return db != null && db.auth.currentUser?.id == owner;
  }

  Future<String?> _personalWorkspaceId() async {
    if (_workspaceId != null) return _workspaceId;
    final db = client;
    if (db == null || !active) return null;
    final row = await db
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

  /// Builds the canonical Postgres sync payload for testing or atomic RPC push.
  @visibleForTesting
  Future<Map<String, dynamic>> buildPayload() async {
    final accounts = book.ledger.accountsFor('me');
    final internalIds = {
      for (final account in accounts)
        if (!account.isFinancialAccount) account.id: account.kind.name,
    };
    String postingAccountId(String id) => internalIds[id] ?? id;
    final txs = book.ledger.transactionsFor('me');
    final accountRows = <Map<String, dynamic>>[
      for (final a in accounts.where((a) => a.isFinancialAccount))
        {
          'id': await _uuidFor('acct', a.id),
          'local_id': a.id,
          'name': a.name,
          'kind': a.kind.name,
          'opening_paise': a.openingPaise,
          'icon': a.icon,
          'color_value': a.colorValue,
          'card_details': a.cardDetails?.toJson(),
          'bank_details': a.bankDetails?.toJson(),
          'archived': a.archived,
        },
    ];
    final usedVirtual = <String>{
      for (final t in txs)
        for (final p in t.postings)
          if (const {
            'income',
            'expense',
            'equity',
          }.contains(postingAccountId(p.accountId)))
            postingAccountId(p.accountId),
    };
    for (final v in usedVirtual) {
      accountRows.add({
        'id': await _uuidFor('acct', v),
        'local_id': v,
        'name': v[0].toUpperCase() + v.substring(1),
        'kind': v == 'equity' ? 'equity' : v,
        'opening_paise': 0,
        'icon': v == 'equity' ? 'bank' : v,
        'archived': false,
      });
    }

    final txRows = <Map<String, dynamic>>[];
    for (final t in txs) {
      txRows.add({
        'id': await _uuidFor('tx', t.id),
        'local_id': t.id,
        'title': t.title,
        'occurred_on': t.date.toIso8601String().split('T').first,
        'kind': t.kind.name,
        'category': t.category,
        'account_label': t.accountLabel,
        'status': t.status == RecordStatus.needsReview
            ? 'needs_review'
            : t.status.name,
        'refund_of': t.refundOf == null
            ? null
            : await _uuidFor('tx', t.refundOf!),
        'labels': t.labels,
        'foreign_currency': t.foreignAmount?.currency.code,
        'foreign_minor': t.foreignAmount?.minorUnits,
        'postings': [
          for (final p in t.postings)
            {
              'account_id': await _uuidFor(
                'acct',
                postingAccountId(p.accountId),
              ),
              'amount_paise': p.amountPaise,
            },
        ],
      });
    }

    return {
      'meta': {
        'visible': book.showBalance,
        'lock_enabled': book.lockEnabled,
        'auto_sms': book.autoSms,
        'profile_name': book.profileName,
        'hidden_sections': book.hiddenSections.toList()..sort(),
        'matched_imports': book.matchedImports,
        'savings_planning': book.savingsPlanning,
      },
      'accounts': accountRows,
      'transactions': txRows,
      'goals': [
        for (final g in book.ledger.goalsFor('me'))
          {
            'id': await _uuidFor('goal', g.id),
            'local_id': g.id,
            'title': g.title,
            'paused': g.paused,
            'reached_at': g.reachedDate?.toUtc().toIso8601String(),
            'saved_paise': g.savedPaise,
            'target_paise': g.targetPaise,
            'target_date': g.targetDate?.toIso8601String().split('T').first,
            'detail': g.detail,
            'icon': g.icon,
          },
      ],
      'budgets': [
        for (final b in book.budgetsFor('me'))
          {
            'id': await _uuidFor('budget', b.id),
            'local_id': b.id,
            'title': b.title,
            'limit_paise': b.limitPaise,
            'period_months': b.periodMonths,
            'category': b.category,
            'start_date': b.oneTime ? budgetDay(b.startDate!) : null,
            'end_date': b.oneTime ? budgetDay(b.endDate!) : null,
          },
      ],
      'planner_items': [
        for (final i in book.itemsFor('me'))
          {
            'id': await _uuidFor('plan', i.id),
            'local_id': i.id,
            'type': i.type.name,
            'title': i.title,
            'amount_paise': i.amount,
            'due_date': i.date?.toIso8601String().split('T').first,
            'note': i.note,
            'account_id': i.account.isEmpty
                ? null
                : await _uuidFor('acct', i.account),
            'destination_account': i.destinationAccount,
            if (!i.payment.isDefault) 'payment_details': i.payment.toJson(),
            'interval_months': i.interval,
            'anchor_day': i.anchorDay,
            'done': i.done,
            'auto_post': i.autoPost,
            'basis_paise': i.basis,
            'attachment': i.attachment,
            'cycle_start': i.cycleStart?.toIso8601String().split('T').first,
          },
      ],
      'debts': [
        for (final d in book.debtsFor('me'))
          {
            'id': await _uuidFor('debt', d.id),
            'local_id': d.id,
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
      ],
    };
  }

  /// Retrieves the user's personal book from Supabase Postgres in a single
  /// round-trip RPC call and populates [book]. Returns true if cloud data
  /// existed and was loaded into [book].
  Future<bool> pullBook() async {
    final db = client;
    final space = await _personalWorkspaceId();
    if (db == null || space == null || !active) return false;

    final raw = await db.rpc(
      'get_personal_book',
      params: {'p_workspace_id': space},
    );
    if (!active || !restoreFromResponse(raw)) return false;
    _lastSyncedDigest = jsonEncode(await buildPayload());
    return true;
  }

  @visibleForTesting
  bool restoreFromResponse(Object? raw) {
    if (raw is! Map) return false;
    final data = Map<String, dynamic>.from(raw);
    final accountsJson = List<Map<String, dynamic>>.from(
      (data['accounts'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    final metaJson = data['meta'] is Map
        ? Map<String, dynamic>.from(data['meta'] as Map)
        : null;
    // The server creates internal category accounts before the first sync.
    // They are posting destinations, not Cash/Bank/Credit Card accounts.
    final internalIds = {
      for (final row in accountsJson)
        if (const {'income', 'expense', 'equity'}.contains(row['kind']))
          row['id'] as String: row['kind'] as String,
    };
    final realAccounts = accountsJson
        .where((row) => !internalIds.containsKey(row['id']))
        .toList();
    if (realAccounts.isEmpty &&
        metaJson == null &&
        ![
          'transactions',
          'goals',
          'budgets',
          'planner_items',
          'debts',
        ].any((key) => (data[key] as List? ?? const []).isNotEmpty)) {
      return false;
    }

    final repo = InMemoryLedger();
    for (final a in realAccounts) {
      repo.addAccount(
        LedgerAccount(
          id: a['id'] as String,
          name: a['name'] as String,
          kind: AccountKind.values.byName(a['kind'] as String),
          ownerId: 'me',
          openingPaise: (a['opening_paise'] as num?)?.toInt() ?? 0,
          icon: (a['icon'] as String?) ?? 'bank',
          colorValue: (a['color_value'] as num?)?.toInt(),
          cardDetails: CardDetails.fromJson(a['card_details']),
          bankDetails: BankDetails.fromJson(a['bank_details']),
          archived: a['archived'] == true,
        ),
      );
    }

    final txList = List<Map<String, dynamic>>.from(
      (data['transactions'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    for (final t in txList) {
      final postingsRaw = (t['postings'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (postingsRaw.length < 2) continue;
      final statusName = t['status'] == 'needs_review'
          ? RecordStatus.needsReview
          : RecordStatus.values.byName(t['status'] as String);
      repo.addTransaction(
        LedgerTransaction(
          id: t['id'] as String,
          workspaceId: 'me',
          title: t['title'] as String,
          date: DateTime.parse(t['occurred_on'] as String),
          kind: TransactionKind.values.byName(t['kind'] as String),
          refundOf: t['refund_of'] as String?,
          foreignAmount: ForeignAmount.restore(
            t['foreign_currency'],
            t['foreign_minor'],
          ),
          labels: List<String>.from(t['labels'] as List? ?? const []),
          category: (t['category'] as String?) ?? '',
          accountLabel: (t['account_label'] as String?) ?? '',
          status: statusName,
          postings: [
            for (final p in postingsRaw)
              Posting(
                internalIds[p['account_id']] ?? p['account_id'] as String,
                (p['amount_paise'] as num).toInt(),
              ),
          ],
        ),
      );
    }

    for (final g in (data['goals'] as List? ?? const [])) {
      final gm = Map<String, dynamic>.from(g as Map);
      repo.addGoal(
        Goal(
          id: gm['id'] as String,
          workspaceId: 'me',
          title: gm['title'] as String,
          savedPaise: (gm['saved_paise'] as num).toInt(),
          targetPaise: (gm['target_paise'] as num).toInt(),
          paused: gm['paused'] == true,
          reachedDate: DateTime.tryParse((gm['reached_at'] ?? '') as String)
              ?.toLocal(),
          targetDate: DateTime.tryParse((gm['target_date'] ?? '') as String),
          detail: (gm['detail'] as String?) ?? '',
          icon: (gm['icon'] as String?) ?? 'flag',
        ),
      );
    }

    final restored = AppController(
      repo: repo,
      profileName: book.profileName,
      local: true,
    );
    final hidden = metaJson?['hidden_sections'] is List
        ? Set<String>.from(metaJson!['hidden_sections'] as List)
        : <String>{};
    final matched = metaJson?['matched_imports'] is Map
        ? Map<String, String>.from(metaJson!['matched_imports'] as Map)
        : <String, String>{};

    restored.hydrateFromDb(
      savingsPlanning: metaJson?['savings_planning'],
      visible: metaJson?['visible'] != false,
      lock: book.lockEnabled,
      smsEnabled: metaJson?['auto_sms'] == true,
      hidden: hidden,
      loadedBudgets: [
        for (final b in (data['budgets'] as List? ?? const []))
          Budget(
            id: (b as Map)['id'] as String,
            workspaceId: 'me',
            title: b['title'] as String,
            limitPaise: (b['limit_paise'] as num).toInt(),
            periodMonths: (b['period_months'] as num).toInt(),
            category: b['category'] as String?,
            startDate: parseBudgetRange(b['start_date'], b['end_date']).$1,
            endDate: parseBudgetRange(b['start_date'], b['end_date']).$2,
          ),
      ],
      loadedItems: [
        for (final i in (data['planner_items'] as List? ?? const []))
          PlannerItem(
            id: (i as Map)['id'] as String,
            workspace: 'me',
            type: PlanType.values.byName(i['type'] as String),
            title: i['title'] as String,
            amount: (i['amount_paise'] as num).toInt(),
            date: DateTime.tryParse((i['due_date'] ?? '') as String),
            note: (i['note'] as String?) ?? '',
            account: (i['account_id'] as String?) ?? '',
            destinationAccount: (i['destination_account'] as String?) ?? '',
            payment: PlannedPayment.fromJson(i['payment_details']),
            interval: (i['interval_months'] as num).toInt(),
            anchorDay: (i['anchor_day'] as num).toInt(),
            done: i['done'] == true,
            autoPost: i['auto_post'] == true,
            basis: (i['basis_paise'] as num).toInt(),
            attachment: i['attachment'] as String?,
            recordId: i['record_id'] as String?,
            cycleStart: DateTime.tryParse((i['cycle_start'] ?? '') as String),
          ),
      ],
      loadedDebts: [
        for (final d in (data['debts'] as List? ?? const []))
          Debt(
            id: (d as Map)['id'] as String,
            workspaceId: 'me',
            kind: DebtKind.values.byName(d['kind'] as String),
            person: d['person'] as String,
            amountPaise: (d['amount_paise'] as num).toInt(),
            repaidPaise: (d['repaid_paise'] as num).toInt(),
            date: DateTime.parse(d['occurred_on'] as String),
            dueDate: DateTime.tryParse((d['due_date'] ?? '') as String),
            closedDate: DateTime.tryParse((d['closed_on'] ?? '') as String),
            note: (d['note'] as String?) ?? '',
            accountId: d['account_id'] as String?,
            status: DebtStatus.values.byName(d['status'] as String),
          ),
      ],
      loadedMatched: matched,
      loadedHistory: const [],
    );

    book.restorePersonal(restored);
    restored.dispose();
    return true;
  }

  /// Persists the personal book to Supabase Postgres in a single atomic RPC
  /// call. Skips Postgres completely when the payload digest is unchanged.
  Future<bool> pushBook() async {
    final db = client;
    final space = await _personalWorkspaceId();
    if (db == null || space == null || !active) return false;

    final payload = await buildPayload();
    final digest = jsonEncode(payload);
    if (digest == _lastSyncedDigest) return false;

    final params = {'p_workspace_id': space, 'p_payload': payload};
    try {
      await db.rpc('sync_personal_book_with_plans', params: params);
    } on PostgrestException catch (error) {
      if (error.code != 'PGRST202' ||
          (payload['planner_items'] as List).any(
            (item) => (item as Map).containsKey('payment_details'),
          )) {
        rethrow;
      }
      await _pushOlderBook(db, params, payload);
    }
    _lastSyncedDigest = digest;
    return true;
  }

  Future<void> _pushOlderBook(
    SupabaseClient db,
    Map<String, dynamic> params,
    Map<String, dynamic> payload,
  ) async {
    try {
      await db.rpc('sync_personal_book_with_savings', params: params);
    } on PostgrestException catch (error) {
      // Older servers can still sync books with no savings metadata.
      // A book with goal links must not appear successfully backed up there.
      final savings = (payload['meta'] as Map)['savings_planning'] as Map;
      if (error.code != 'PGRST202' || savings.isNotEmpty) rethrow;
      await db.rpc('sync_personal_book', params: params);
    }
  }
}
