import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart' hide ListType;

import '../application/app_controller.dart';
import '../application/cloud_backup.dart';
import '../domain/account_credit.dart';
import '../domain/bank_details.dart';
import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/ledger.dart';
import '../domain/list_split_engine.dart';
import '../domain/lists.dart';
import '../domain/money.dart';
import '../domain/planner.dart';
import '../domain/planned_payment.dart';
import 'cloud_wire.dart';
import 'cloud_wire.dart' as wire show readState;
import 'exact_book.dart';
import 'in_memory_ledger.dart';
import 'platform_device_services.dart' show DeviceDetails;
import 'supabase_auth.dart' show sessionIdIn, sessionStartIn;

/// Persists and retrieves the authenticated user's personal book in Supabase
/// Postgres (`personal_book_meta`, `accounts`, `transactions`, `postings`,
/// `goals`, `budgets`, `planner_items`, `debts`).
///
/// Uses atomic RPCs to sync and read the personal book.
class SupabaseDbService implements CloudCopy {
  SupabaseDbService(
    this.owner,
    this.book, {
    this.client,
    this.device = const (name: 'Phone', system: '', app: '', phone: null),
  });

  final String owner;
  final AppController book;
  final SupabaseClient? client;
  final DeviceDetails device;

  String? _workspaceId;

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

  /// The server never changes the kind or date of a saved debt, or the type of
  /// a saved plan. They are part of the row's ID, so an edit replaces the row.
  Future<String> _debtRow(Debt d) =>
      _uuidFor('debt', '${d.id}:${d.kind.name}:${_day(d.date)}');
  Future<String> _planRow(PlannerItem i) =>
      _uuidFor('plan', '${i.id}:${i.type.name}');

  static String _day(DateTime date) => date.toIso8601String().split('T').first;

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

    final debtRows = {
      for (final d in book.debtsFor('me')) d.id: await _debtRow(d),
    };
    final planRows = {
      for (final i in book.itemsFor('me')) i.id: await _planRow(i),
    };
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
        'paid_by_me': t.split?.paidByMe,
        'owner_share_bps': t.split?.myShareBps,
        'owner_share_paise': t.split?.mySharePaise,
        'settles_list_payment_id': t.settlesListPaymentId == null
            ? null
            : await _uuidFor('listpayment', t.settlesListPaymentId!),
        'settles_debt_id': debtRows[t.settlesDebtId],
        'linked_list_id': t.linkedListId == null
            ? null
            : await _uuidFor('list', t.linkedListId!),
        'linked_list_entry_id': t.linkedListEntryId == null
            ? null
            : await _uuidFor('listentry', t.linkedListEntryId!),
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

    final meLists = book.listsFor('me');
    final listMembersRows = <Map<String, dynamic>>[];
    final listEntryRows = <Map<String, dynamic>>[];
    final listEntryItemRows = <Map<String, dynamic>>[];
    final listEntryShareRows = <Map<String, dynamic>>[];
    final listPaymentRows = <Map<String, dynamic>>[];

    for (final l in meLists) {
      final listUuid = await _uuidFor('list', l.id);
      for (final m in book.membersForList(l.id)) {
        listMembersRows.add({
          'id': await _uuidFor('listmember', m.id),
          'local_id': m.id,
          'list_id': listUuid,
          'name': m.name,
          'upi_id': m.upiId,
          'user_id': m.userId,
          'is_me': m.isMe,
          'is_kitty': m.isKitty,
          'couple_unit_id': m.coupleUnitId,
          'joined_at': m.joinedAt.toUtc().toIso8601String(),
          'left_at': m.leftAt?.toUtc().toIso8601String(),
          'sort_order': m.sortOrder,
          'archived': m.archived,
        });
      }
      for (final e in book.entriesForList(l.id)) {
        final entryUuid = await _uuidFor('listentry', e.id);
        listEntryRows.add({
          'id': entryUuid,
          'local_id': e.id,
          'list_id': listUuid,
          'title': e.title,
          'occurred_on': e.date.toIso8601String().split('T').first,
          'category': e.category,
          'note': e.note,
          'kind': e.kind.name,
          'refund_of_entry_id': e.refundOfEntryId == null
              ? null
              : await _uuidFor('listentry', e.refundOfEntryId!),
          'payer_member_id': e.payerMemberId == null
              ? null
              : await _uuidFor('listmember', e.payerMemberId!),
          'original_minor': e.originalMinor,
          'currency_code': e.currencyCode,
          'rate_to_inr_micros': e.rateToInrMicros,
          'amount_paise': e.amountPaise,
          'split_mode': e.splitMode.name,
          'tax_paise': e.taxPaise,
          'tip_paise': e.tipPaise,
          'discount_paise': e.discountPaise,
          'linked_transaction_id': e.linkedTransactionId == null
              ? null
              : await _uuidFor('tx', e.linkedTransactionId!),
          'linked_planner_item_id': planRows[e.linkedPlannerItemId],
          'occurrence_key': e.occurrenceKey,
          'updated_at': e.updatedAt.toUtc().toIso8601String(),
        });
        for (final ei in book.entryItemsForEntry(e.id)) {
          listEntryItemRows.add({
            'id': await _uuidFor('listentryitem', ei.id),
            'local_id': ei.id,
            'entry_id': entryUuid,
            'name': ei.name,
            'amount_paise': ei.amountPaise,
            'participant_member_ids': [
              for (final mid in ei.participantMemberIds)
                await _uuidFor('listmember', mid),
            ],
            'sort_order': ei.sortOrder,
          });
        }
        for (final es in book.sharesForEntry(e.id)) {
          listEntryShareRows.add({
            'entry_id': entryUuid,
            'member_id': await _uuidFor('listmember', es.memberId),
            'share_paise': es.sharePaise,
            'input_value': es.inputValue,
            'included': es.included,
          });
        }
      }
      for (final p in book.paymentsForList(l.id)) {
        listPaymentRows.add({
          'id': await _uuidFor('listpayment', p.id),
          'local_id': p.id,
          'list_id': listUuid,
          'from_member_id': await _uuidFor('listmember', p.fromMemberId),
          'to_member_id': await _uuidFor('listmember', p.toMemberId),
          'amount_paise': p.amountPaise,
          'occurred_on': p.date.toIso8601String().split('T').first,
          'note': p.note,
          'linked_transaction_id': p.linkedTransactionId == null
              ? null
              : await _uuidFor('tx', p.linkedTransactionId!),
          'updated_at': p.updatedAt.toUtc().toIso8601String(),
        });
      }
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
        'debt_repayments_migrated_v1': book.debtRepaymentsMigratedV1,
        'debt_migration_notice': book.debtRepaymentMigrationNotice == null
            ? null
            : {
                'converted': book.debtRepaymentMigrationNotice!.converted,
                'needsReview': book.debtRepaymentMigrationNotice!.needsReview,
                'dismissed': book.debtRepaymentMigrationNotice!.dismissed,
              },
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
            'id': planRows[i.id],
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
            'id': debtRows[d.id],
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
      'lists': [
        for (final l in meLists)
          {
            'id': await _uuidFor('list', l.id),
            'local_id': l.id,
            'name': l.name,
            'type': l.type.name,
            'visibility': l.visibility.name,
            'currency': l.currency,
            'status': l.status.name,
            'locked_at': l.lockedAt?.toUtc().toIso8601String(),
            'bill_total_paise': l.billTotalPaise,
            'linked_transaction_ids': l.linkedTransactionIds,
            'migrated_from': l.migratedFrom,
            'created_at': l.createdAt.toUtc().toIso8601String(),
            'updated_at': l.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'list_items': [
        for (final l in meLists)
          for (final li in book.itemsForList(l.id))
            {
              'id': await _uuidFor('listitem', li.id),
              'local_id': li.id,
              'list_id': await _uuidFor('list', li.listId),
              'name': li.name,
              'quantity_milli': li.quantityMilli,
              'unit': li.unit,
              'estimated_paise': li.estimatedPaise,
              'actual_paise': li.actualPaise,
              'state': li.state.name,
              'carried_from_list_id': li.carriedFromListId == null
                  ? null
                  : await _uuidFor('list', li.carriedFromListId!),
              'sort_order': li.sortOrder,
              'updated_at': li.updatedAt.toUtc().toIso8601String(),
            },
      ],
      'list_members': listMembersRows,
      'list_entries': listEntryRows,
      'list_entry_items': listEntryItemRows,
      'list_entry_shares': listEntryShareRows,
      'list_payments': listPaymentRows,
    };
  }

  /// The signed-in owner's workspace. Throws when it cannot be reached, so a
  /// lost session is never mistaken for an empty cloud.
  Future<({SupabaseClient db, String space})> _connect() async {
    final db = client;
    final space = await _personalWorkspaceId();
    if (db == null || space == null || !active) {
      throw StateError('Cloud copy is not available');
    }
    return (db: db, space: space);
  }

  /// The access token names the sign-in it belongs to. That ID stays the same
  /// until this phone signs out.
  @override
  ThisDevice? get thisDevice {
    final session = active ? client!.auth.currentSession : null;
    final id = sessionIdIn(session);
    return id == null
        ? null
        : (
            id: id,
            name: device.name,
            system: device.system,
            app: device.app,
            phone: device.phone,
            signedInAt: sessionStartIn(session),
          );
  }

  /// The database sends an empty message on the owner's private channel after
  /// each upload (`book_change_signal.sql`). It carries no records, only the
  /// hint to look. Joining again also looks, for what was missed meanwhile.
  @override
  void Function() listen(void Function() changed) {
    final db = client;
    if (db == null || !active) return () {};
    final channel = db.channel(
      'book:$owner',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel.onBroadcast(event: 'changed', callback: (_) => changed()).subscribe(
      (status, _) {
        if (status == RealtimeSubscribeStatus.subscribed) changed();
      },
    );
    return () => db.removeChannel(channel).ignore();
  }

  @override
  Future<CloudState?> readState() async {
    final (:db, :space) = await _connect();
    final row = await db
        .from('personal_book_meta')
        .select(stateColumns)
        .eq('workspace_id', space)
        .maybeSingle();
    if (!active) throw StateError('Cloud copy is not available');
    return row == null ? null : wire.readState(row);
  }

  @override
  Future<({CloudState state, Object copy})?> fetch() async {
    final (:db, :space) = await _connect();
    final raw = await db.rpc(
      'get_personal_book',
      params: {'p_workspace_id': space},
    );
    if (!active) throw StateError('Cloud copy is not available');
    if (raw is! Map) throw const FormatException('Unexpected cloud copy');
    return hasCloudBook(raw) ? (state: stateIn(raw), copy: raw) : null;
  }

  @override
  String phoneBook() => exactBook(book);

  @override
  bool same(String a, String b) => sameExactBook(a, b);

  @override
  Future<CloudMerge> merge(Object copy, String? base) async {
    final cloud = _read(copy);
    if (cloud == null) throw const FormatException('Unexpected cloud copy');
    var theirs = exactBook(cloud);
    cloud.dispose();
    final mine = phoneBook();
    if (!hasExactCopy(copy)) {
      theirs = withPhoneIds(theirs, await buildPayload());
    }
    return mergeExactBooks(
      mine: mine,
      theirs: theirs,
      base: base,
      profileName: book.profileName,
    );
  }

  @override
  void apply(String text) => showExactBook(book, text);

  @override
  void restore(Object copy) {
    if (!restoreFromResponse(copy)) {
      throw const FormatException('Unexpected cloud copy');
    }
  }

  @override
  CloudUpload prepare() {
    final text = phoneBook();
    // Started now, so the rows and the exact copy describe the same book.
    final snapshot = _snapshot(text)..ignore();
    return CloudUpload(text, (state) async => _push(await snapshot, state));
  }

  /// The server creates internal category accounts before the first sync, so
  /// those alone do not count as a saved book.
  static bool hasCloudBook(Map<dynamic, dynamic> data) =>
      data['meta'] is Map ||
      (data['accounts'] as List? ?? const []).any(
        (a) =>
            !const {'income', 'expense', 'equity'}.contains((a as Map)['kind']),
      ) ||
      [
        'transactions',
        'goals',
        'budgets',
        'planner_items',
        'debts',
        'lists',
      ].any((key) => (data[key] as List? ?? const []).isNotEmpty);

  @visibleForTesting
  bool restoreFromResponse(Object? raw) {
    final restored = _read(raw);
    if (restored == null) return false;
    showBook(book, restored);
    return true;
  }

  /// The book held by a cloud response, or null when it holds none.
  AppController? _read(Object? raw) {
    if (raw is! Map) return null;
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
    if (!hasCloudBook(data)) return null;

    final exact = readExactCopy(metaJson, book.profileName);
    if (exact != null) return exact;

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
      final sharePaise = (t['owner_share_paise'] as num?)?.toInt();
      final paidByMe = t['paid_by_me'];
      repo.addTransaction(
        LedgerTransaction(
          id: t['id'] as String,
          workspaceId: 'me',
          title: t['title'] as String,
          date: DateTime.parse(t['occurred_on'] as String),
          // A server without Lists keeps a repayment as a transfer.
          kind:
              t['settles_list_payment_id'] == null &&
                  t['settles_debt_id'] == null
              ? TransactionKind.values.byName(t['kind'] as String)
              : TransactionKind.repayment,
          refundOf: t['refund_of'] as String?,
          split: paidByMe == null
              ? null
              : Split(
                  paidByMe: paidByMe == true,
                  myShareBps: (t['owner_share_bps'] as num?)?.toInt() ?? 5000,
                  mySharePaise: sharePaise != null && sharePaise >= 0
                      ? sharePaise
                      : null,
                ),
          settlesListPaymentId: t['settles_list_payment_id'] as String?,
          settlesDebtId: t['settles_debt_id'] as String?,
          linkedListId: t['linked_list_id'] as String?,
          linkedListEntryId: t['linked_list_entry_id'] as String?,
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

    final rawNotice = metaJson?['debt_migration_notice'];
    ({int converted, int needsReview, bool dismissed})? debtNotice;
    if (rawNotice is Map) {
      final converted = (rawNotice['converted'] as num?)?.toInt() ?? 0;
      final needsReview = (rawNotice['needsReview'] as num?)?.toInt() ?? 0;
      if (converted > 0 || needsReview > 0) {
        debtNotice = (
          converted: converted,
          needsReview: needsReview,
          dismissed: rawNotice['dismissed'] == true,
        );
      }
    }

    restored.hydrateFromDb(
      savingsPlanning: metaJson?['savings_planning'],
      visible: metaJson?['visible'] != false,
      lock: book.lockEnabled,
      smsEnabled: metaJson?['auto_sms'] == true,
      hidden: hidden,
      debtMigratedV1: metaJson?['debt_repayments_migrated_v1'] == true,
      debtNotice: debtNotice,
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
      loadedLists: [
        for (final l in (data['lists'] as List? ?? const []))
          AppList(
            id: (l as Map)['id'] as String,
            workspaceId: 'me',
            name: l['name'] as String,
            type: ListType.values.byName(l['type'] as String),
            visibility: ListVisibility.values.byName(
              (l['visibility'] as String?) ?? 'private',
            ),
            currency: (l['currency'] as String?) ?? 'INR',
            status: ListStatus.values.byName(
              (l['status'] as String?) ?? 'active',
            ),
            lockedAt: DateTime.tryParse((l['locked_at'] ?? '') as String),
            billTotalPaise: (l['bill_total_paise'] as num?)?.toInt(),
            linkedTransactionIds: List<String>.from(
              l['linked_transaction_ids'] as List? ?? const [],
            ),
            migratedFrom: l['migrated_from'] as String?,
            createdAt:
                DateTime.tryParse((l['created_at'] ?? '') as String) ??
                DateTime.now(),
            updatedAt:
                DateTime.tryParse((l['updated_at'] ?? '') as String) ??
                DateTime.now(),
          ),
      ],
      loadedListItems: [
        for (final li in (data['list_items'] as List? ?? const []))
          ListItem(
            id: (li as Map)['id'] as String,
            listId: li['list_id'] as String,
            name: li['name'] as String,
            quantityMilli: (li['quantity_milli'] as num?)?.toInt() ?? 1000,
            unit: (li['unit'] as String?) ?? '',
            estimatedPaise: (li['estimated_paise'] as num?)?.toInt() ?? 0,
            actualPaise: (li['actual_paise'] as num?)?.toInt(),
            state: ShoppingItemState.values.byName(
              (li['state'] as String?) ?? 'pending',
            ),
            carriedFromListId: li['carried_from_list_id'] as String?,
            sortOrder: (li['sort_order'] as num?)?.toInt() ?? 0,
            updatedAt:
                DateTime.tryParse((li['updated_at'] ?? '') as String) ??
                DateTime.now(),
          ),
      ],
      loadedListMembers: [
        for (final m in (data['list_members'] as List? ?? const []))
          ListMember(
            id: (m as Map)['id'] as String,
            listId: m['list_id'] as String,
            name: m['name'] as String,
            upiId: m['upi_id'] as String?,
            userId: m['user_id'] as String?,
            isMe: m['is_me'] == true,
            isKitty: m['is_kitty'] == true,
            coupleUnitId: m['couple_unit_id'] as String?,
            joinedAt:
                DateTime.tryParse((m['joined_at'] ?? '') as String) ??
                DateTime.now(),
            leftAt: DateTime.tryParse((m['left_at'] ?? '') as String),
            sortOrder: (m['sort_order'] as num?)?.toInt() ?? 0,
            archived: m['archived'] == true,
          ),
      ],
      loadedListEntries: [
        for (final e in (data['list_entries'] as List? ?? const []))
          ListEntry(
            id: (e as Map)['id'] as String,
            listId: e['list_id'] as String,
            title: e['title'] as String,
            date: DateTime.parse(e['occurred_on'] as String),
            category: (e['category'] as String?) ?? 'Other',
            note: (e['note'] as String?) ?? '',
            kind: ListEntryKind.values.byName(
              (e['kind'] as String?) ?? 'expense',
            ),
            refundOfEntryId: e['refund_of_entry_id'] as String?,
            payerMemberId: e['payer_member_id'] as String?,
            originalMinor: (e['original_minor'] as num?)?.toInt() ?? 1,
            currencyCode: (e['currency_code'] as String?) ?? 'INR',
            rateToInrMicros:
                (e['rate_to_inr_micros'] as num?)?.toInt() ?? 1000000,
            amountPaise: (e['amount_paise'] as num?)?.toInt() ?? 1,
            splitMode: SplitMode.values.byName(
              (e['split_mode'] as String?) ?? 'equal',
            ),
            taxPaise: (e['tax_paise'] as num?)?.toInt() ?? 0,
            tipPaise: (e['tip_paise'] as num?)?.toInt() ?? 0,
            discountPaise: (e['discount_paise'] as num?)?.toInt() ?? 0,
            linkedTransactionId: e['linked_transaction_id'] as String?,
            linkedPlannerItemId: e['linked_planner_item_id'] as String?,
            occurrenceKey: e['occurrence_key'] as String?,
            updatedAt:
                DateTime.tryParse((e['updated_at'] ?? '') as String) ??
                DateTime.now(),
          ),
      ],
      loadedListEntryItems: [
        for (final ei in (data['list_entry_items'] as List? ?? const []))
          ListEntryItem(
            id: (ei as Map)['id'] as String,
            entryId: ei['entry_id'] as String,
            name: ei['name'] as String,
            amountPaise: (ei['amount_paise'] as num?)?.toInt() ?? 0,
            participantMemberIds: List<String>.from(
              ei['participant_member_ids'] as List? ?? const [],
            ),
            sortOrder: (ei['sort_order'] as num?)?.toInt() ?? 0,
          ),
      ],
      loadedListEntryShares: [
        for (final es in (data['list_entry_shares'] as List? ?? const []))
          ListEntryShare(
            entryId: (es as Map)['entry_id'] as String,
            memberId: es['member_id'] as String,
            sharePaise: (es['share_paise'] as num?)?.toInt() ?? 0,
            inputValue: (es['input_value'] as num?)?.toInt() ?? 0,
            included: es['included'] != false,
          ),
      ],
      loadedListPayments: [
        for (final p in (data['list_payments'] as List? ?? const []))
          ListPayment(
            id: (p as Map)['id'] as String,
            listId: p['list_id'] as String,
            fromMemberId: p['from_member_id'] as String,
            toMemberId: p['to_member_id'] as String,
            amountPaise: (p['amount_paise'] as num).toInt(),
            date: DateTime.parse(p['occurred_on'] as String),
            note: (p['note'] as String?) ?? '',
            linkedTransactionId: p['linked_transaction_id'] as String?,
            updatedAt:
                DateTime.tryParse((p['updated_at'] ?? '') as String) ??
                DateTime.now(),
          ),
      ],
    );

    restored.keepFromDevice(book, keepLists: !data.containsKey('lists'));
    restored.migrateLegacyShoppingPlans();
    restored.migrateLegacyDebtRepayments();
    return restored;
  }

  /// Everything an upload stores: the plain rows and the exact copy.
  Future<Map<String, dynamic>> _snapshot(String exact) async {
    final savings = withExactCopy({
      'savings_planning': book.savingsPlanning,
    }, exact)['savings_planning'];
    final payload = await buildPayload();
    return {
      ...payload,
      'meta': {...payload['meta'] as Map, 'savings_planning': savings},
    };
  }

  /// The upload as the tables accept it, for servers with and without Lists.
  @visibleForTesting
  Future<Map<String, dynamic>> buildUpload({bool lists = true}) async {
    final rows = acceptedRows(await _snapshot(phoneBook()));
    return lists ? rows : rowsWithoutLists(rows);
  }

  /// Writes the whole book in a single atomic RPC call.
  Future<void> _push(Map<String, dynamic> snapshot, CloudState state) async {
    final (:db, :space) = await _connect();
    final rows = acceptedRows(withState(snapshot, state));
    final older = rowsWithoutLists(rows);
    // Newest first. Each one stores the exact copy, so a server that is
    // missing a newer function still keeps every record.
    final steps = [
      ('sync_personal_book_with_lists_v2', rows),
      ('sync_personal_book_with_plans', older),
      ('sync_personal_book_with_savings', older),
    ];
    for (final (index, (function, payload)) in steps.indexed) {
      try {
        await db.rpc(
          function,
          params: {'p_workspace_id': space, 'p_payload': payload},
        );
        return;
      } on PostgrestException catch (error) {
        if (error.code != 'PGRST202' || index == steps.length - 1) rethrow;
      }
    }
  }
}
