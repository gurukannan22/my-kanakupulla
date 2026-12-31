import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:isolate';
import 'dart:math' show Random;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../application/app_controller.dart';
import '../domain/account_credit.dart';
import '../domain/bank_details.dart';
import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/ledger.dart';
import '../domain/list_split_engine.dart';
import '../domain/lists.dart';
import '../domain/money.dart';
import '../domain/payment_capture.dart';
import '../domain/payment_capture_rules.dart';
import '../domain/planner.dart';
import '../domain/planned_payment.dart';
import '../domain/record_tags.dart';
import '../domain/spent_for.dart';
import 'in_memory_ledger.dart';
import 'tracked_tables.dart';

/// Normalized on-device SQLite database for a user's personal book.
///
/// All durable data is stored in SQLite and cached in memory via
/// [AppController]. Reads are consolidated into a single transaction snapshot on
/// startup, and writes track per-slice snapshots so unchanged tables are skipped.
class LocalDatabase {
  LocalDatabase._(this._db);
  final Database _db;

  /// Per-table encoded snapshots from the last load or commit so unchanged
  /// slices require zero SQLite deletes/inserts.
  final Map<String, String> _sliceSnapshots = {};

  /// The records in SQLite, by ID, so a save writes only those that changed.
  /// Null until they are known to match, and then all of them are written.
  Map<String, LedgerTransaction>? _savedRecords;

  /// The history rows in SQLite, oldest first. Null like [_savedRecords].
  List<String>? _savedHistory;

  @visibleForTesting
  LocalDatabase.withDatabase(this._db);

  static Future<String> _pathFor(String owner) async => p.join(
    await getDatabasesPath(),
    'kanakupulla_${owner.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.db',
  );

  /// The book kept without an account, or null when this phone has none.
  static Future<LocalDatabase?> openWithoutAccount() async =>
      await databaseExists(await _pathFor('offline')) ? open('offline') : null;

  static Future<LocalDatabase> open(String owner) async {
    final dbPath = await _pathFor(owner);
    final db = await openDatabase(
      dbPath,
      version: 14,
      onUpgrade: (db, oldVersion, _) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE accounts ADD COLUMN card_details TEXT');
        }
        if (oldVersion < 3) {
          await db.execute(
            'ALTER TABLE accounts ADD COLUMN archived INTEGER NOT NULL DEFAULT 0',
          );
        }
        if (oldVersion < 4) {
          await db.execute(
            'ALTER TABLE transactions ADD COLUMN foreign_currency TEXT',
          );
          await db.execute(
            'ALTER TABLE transactions ADD COLUMN foreign_minor INTEGER',
          );
          await db.execute(
            "ALTER TABLE planner_items ADD COLUMN destination_account TEXT NOT NULL DEFAULT ''",
          );
        }
        if (oldVersion < 5) {
          await db.execute(
            'CREATE INDEX IF NOT EXISTS postings_tx_idx ON postings(transaction_id)',
          );
          await db.execute(
            'CREATE INDEX IF NOT EXISTS transactions_date_idx ON transactions(date)',
          );
        }
        if (oldVersion < 6) {
          await db.execute(
            'ALTER TABLE goals ADD COLUMN paused INTEGER NOT NULL DEFAULT 0',
          );
          await db.execute('ALTER TABLE goals ADD COLUMN reached_at TEXT');
        }
        if (oldVersion < 7) {
          await db.execute('ALTER TABLE budgets ADD COLUMN start_date TEXT');
          await db.execute('ALTER TABLE budgets ADD COLUMN end_date TEXT');
        }
        if (oldVersion < 8) {
          await db.execute('ALTER TABLE accounts ADD COLUMN bank_details TEXT');
        }
        if (oldVersion < 9) {
          await db.execute(
            'ALTER TABLE planner_items ADD COLUMN payment_details TEXT',
          );
        }
        if (oldVersion < 10) await _createCaptureTables(db);
        if (oldVersion < 11) await _createListTablesV11(db);
        if (oldVersion < 12) await _upgradeToV12(db);
        if (oldVersion < 13) await _createSyncTables(db);
        if (oldVersion < 14) {
          await createTrackedTables(db);
          await moveTrackedPlans(db, _plannerItem);
        }
      },
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await db.execute(
          'CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE accounts ('
          'id TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL, '
          'opening_paise INTEGER NOT NULL, icon TEXT NOT NULL, color_value INTEGER, '
          'card_details TEXT, bank_details TEXT, archived INTEGER NOT NULL DEFAULT 0)',
        );
        await db.execute(
          'CREATE TABLE transactions ('
          'id TEXT PRIMARY KEY, title TEXT NOT NULL, date TEXT NOT NULL, '
          'kind TEXT NOT NULL, refund_of TEXT, labels TEXT NOT NULL, '
          'category TEXT NOT NULL, account_label TEXT NOT NULL, status TEXT NOT NULL, '
          'foreign_currency TEXT, foreign_minor INTEGER, '
          'paid_by_me INTEGER, my_share_bps INTEGER, my_share_paise INTEGER, '
          'settles_list_payment_id TEXT, settles_debt_id TEXT, '
          'linked_list_id TEXT, linked_list_entry_id TEXT)',
        );
        await db.execute(
          'CREATE TABLE postings ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'transaction_id TEXT NOT NULL REFERENCES transactions(id) ON DELETE CASCADE, '
          'account_id TEXT NOT NULL, amount_paise INTEGER NOT NULL)',
        );
        await db.execute(
          'CREATE INDEX postings_tx_idx ON postings(transaction_id)',
        );
        await db.execute(
          'CREATE INDEX transactions_date_idx ON transactions(date)',
        );
        await db.execute(
          'CREATE TABLE goals ('
          'id TEXT PRIMARY KEY, title TEXT NOT NULL, saved_paise INTEGER NOT NULL, '
          'target_paise INTEGER NOT NULL, target_date TEXT, '
          'detail TEXT NOT NULL, icon TEXT NOT NULL, paused INTEGER NOT NULL DEFAULT 0, reached_at TEXT)',
        );
        await db.execute(
          'CREATE TABLE budgets ('
          'id TEXT PRIMARY KEY, title TEXT NOT NULL, limit_paise INTEGER NOT NULL, '
          'period_months INTEGER NOT NULL, category TEXT, '
          'start_date TEXT, end_date TEXT)',
        );
        await db.execute(
          'CREATE TABLE planner_items ('
          'id TEXT PRIMARY KEY, type TEXT NOT NULL, title TEXT NOT NULL, '
          'amount INTEGER NOT NULL, date TEXT, note TEXT NOT NULL, '
          'account TEXT NOT NULL, interval INTEGER NOT NULL, '
          'anchor_day INTEGER NOT NULL, done INTEGER NOT NULL, '
          'auto_post INTEGER NOT NULL, basis INTEGER NOT NULL, '
          'attachment TEXT, record_id TEXT, cycle_start TEXT, '
          "destination_account TEXT NOT NULL DEFAULT '', payment_details TEXT)",
        );
        await db.execute(
          'CREATE TABLE debts ('
          'id TEXT PRIMARY KEY, kind TEXT NOT NULL, person TEXT NOT NULL, '
          'amount_paise INTEGER NOT NULL, repaid_paise INTEGER NOT NULL, '
          'date TEXT NOT NULL, due_date TEXT, closed_date TEXT, '
          'note TEXT NOT NULL, account_id TEXT, status TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE matched_imports ('
          'key TEXT PRIMARY KEY, transaction_id TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE audit_history ('
          'id INTEGER PRIMARY KEY AUTOINCREMENT, payload TEXT NOT NULL)',
        );
        await _createCaptureTables(db);
        await _createListTablesV11(db);
        await _createListTablesV12(db);
        await _createSyncTables(db);
        await createTrackedTables(db);
      },
    );
    return LocalDatabase._(db);
  }

  Future<bool> hasData() async {
    final rows = await _db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM accounts) + (SELECT COUNT(*) FROM app_meta) AS c',
    );
    return (Sqflite.firstIntValue(rows) ?? 0) > 0;
  }

  /// Reads the entire book in a single SQLite transaction snapshot so startup
  /// performs one atomic read pass without duplicate `hasData()` queries.
  Future<({AppController app, bool wasEmpty})> loadBookWithStatus(
    String name,
  ) async {
    late final List<Map<String, Object?>> metaRows;
    late final List<Map<String, Object?>> accountRows;
    late final List<Map<String, Object?>> postingRows;
    late final List<Map<String, Object?>> txRows;
    late final List<Map<String, Object?>> goalRows;
    late final List<Map<String, Object?>> budgetRows;
    late final List<Map<String, Object?>> itemRows;
    late final List<Map<String, Object?>> trackedRows;
    late final List<Map<String, Object?>> debtRows;
    late final List<Map<String, Object?>> matchedRows;
    late final List<Map<String, Object?>> auditRows;
    late final List<Map<String, Object?>> captureRows;
    late final List<Map<String, Object?>> ruleRows;
    late final List<Map<String, Object?>> listRows;
    late final List<Map<String, Object?>> listItemRows;
    late final List<Map<String, Object?>> listMemberRows;
    late final List<Map<String, Object?>> listEntryRows;
    late final List<Map<String, Object?>> listEntryItemRows;
    late final List<Map<String, Object?>> listEntryShareRows;
    late final List<Map<String, Object?>> listPaymentRows;

    await _db.transaction((txn) async {
      metaRows = await txn.query('app_meta');
      accountRows = await txn.query('accounts');
      if (metaRows.isEmpty && accountRows.isEmpty) {
        postingRows = const [];
        txRows = const [];
        goalRows = const [];
        budgetRows = const [];
        itemRows = const [];
        trackedRows = const [];
        debtRows = const [];
        matchedRows = const [];
        auditRows = const [];
        captureRows = const [];
        ruleRows = const [];
        listRows = const [];
        listItemRows = const [];
        listMemberRows = const [];
        listEntryRows = const [];
        listEntryItemRows = const [];
        listEntryShareRows = const [];
        listPaymentRows = const [];
        return;
      }
      postingRows = await txn.query('postings');
      txRows = await txn.query('transactions');
      goalRows = await txn.query('goals');
      budgetRows = await txn.query('budgets');
      itemRows = await txn.query('planner_items');
      trackedRows = [
        ...await txn.query(subscriptionsTable),
        ...await txn.query(refillsTable),
      ];
      debtRows = await txn.query('debts');
      matchedRows = await txn.query('matched_imports');
      auditRows = await txn.query('audit_history', orderBy: 'id ASC');
      captureRows = await txn.query('payment_captures');
      ruleRows = await txn.query('payee_rules');
      listRows = await txn.query('lists');
      listItemRows = await txn.query('list_items');
      listMemberRows = await txn.query('list_members');
      listEntryRows = await txn.query('list_entries');
      listEntryItemRows = await txn.query('list_entry_items');
      listEntryShareRows = await txn.query('list_entry_shares');
      listPaymentRows = await txn.query('list_payments');
    });

    final repo = InMemoryLedger();
    if (metaRows.isEmpty && accountRows.isEmpty) {
      repo.addAccount(
        const LedgerAccount(
          id: 'cash',
          name: 'Cash',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'cash',
        ),
      );
      final app = AppController(repo: repo, profileName: name, local: true);
      app.debtRepaymentsMigratedV1 = true;
      return (app: app, wasEmpty: true);
    }

    final meta = {
      for (final r in metaRows) r['key'] as String: r['value'] as String,
    };
    final savedName = (meta['profile_name'] ?? '').trim();
    final effectiveName =
        (name.trim().isNotEmpty && name.trim() != 'there') || savedName.isEmpty
        ? name
        : savedName;

    final app = AppController(
      repo: repo,
      profileName: effectiveName,
      local: true,
    );

    final hidden = meta['hidden'] != null
        ? Set<String>.from(jsonDecode(meta['hidden']!) as List)
        : <String>{};
    final spentForMeta = _decodeSavingsPlanning(meta['spent_for']);
    final spentForMap = spentForMeta is Map ? spentForMeta : const {};
    Map<String, String> stringMap(Object? raw) => {
      if (raw is Map)
        for (final e in raw.entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
    };
    final payees = stringMap(_decodeSavingsPlanning(meta['payees']));
    final txSpentFor = stringMap(spentForMap['entries']);
    final itemSpentFor = stringMap(spentForMap['items']);
    final budgetScope = stringMap(spentForMap['budgets']);
    final rawSpentForChoices = spentForMap['choices'];
    final offRecords = switch (_decodeSavingsPlanning(meta['off_records'])) {
      final List ids => ids.toSet(),
      _ => const <Object?>{},
    };
    final debtInterest = switch (_decodeSavingsPlanning(
      meta['debt_interest'],
    )) {
      final Map terms => terms,
      _ => const <String, Object?>{},
    };
    app.loadSpentForChoices([
      if (rawSpentForChoices is List)
        for (final c in rawSpentForChoices)
          if (c is String) c,
    ]);

    for (final a in accountRows) {
      repo.addAccount(
        LedgerAccount(
          id: a['id'] as String,
          name: a['name'] as String,
          kind: AccountKind.values.byName(a['kind'] as String),
          ownerId: 'me',
          openingPaise: (a['opening_paise'] as num).toInt(),
          icon: a['icon'] as String,
          archived: a['archived'] == 1,
          colorValue: (a['color_value'] as num?)?.toInt(),
          cardDetails: a['card_details'] is String
              ? CardDetails.fromJson(jsonDecode(a['card_details'] as String))
              : null,
          bankDetails: a['bank_details'] is String
              ? BankDetails.fromJson(jsonDecode(a['bank_details'] as String))
              : null,
        ),
      );
    }

    final postingsByTx = <String, List<Posting>>{};
    for (final pRow in postingRows) {
      final txId = pRow['transaction_id'] as String;
      (postingsByTx[txId] ??= []).add(
        Posting(
          pRow['account_id'] as String,
          (pRow['amount_paise'] as num).toInt(),
        ),
      );
    }

    var unreadable = false;
    for (final t in txRows) {
      final id = t['id'] as String;
      final postings = postingsByTx[id];
      if (postings == null || postings.length < 2) {
        unreadable = true;
        continue;
      }
      final paidByMe = t['paid_by_me'] as int?;
      final split = paidByMe == null
          ? null
          : Split(
              paidByMe: paidByMe == 1,
              myShareBps: ((t['my_share_bps'] as num?)?.toInt() ?? 5000).clamp(
                0,
                10000,
              ),
              mySharePaise: (t['my_share_paise'] as num?)?.toInt(),
            );
      repo.addTransaction(
        LedgerTransaction(
          id: id,
          workspaceId: 'me',
          title: t['title'] as String,
          date: DateTime.parse(t['date'] as String),
          kind: TransactionKind.values.byName(t['kind'] as String),
          refundOf: t['refund_of'] as String?,
          split: split,
          settlesListPaymentId: t['settles_list_payment_id'] as String?,
          settlesDebtId: t['settles_debt_id'] as String?,
          linkedListId: t['linked_list_id'] as String?,
          linkedListEntryId: t['linked_list_entry_id'] as String?,
          spentFor: normalizeSpentFor(txSpentFor[id]),
          payee: payees[id],
          offRecords: offRecords.contains(id),
          foreignAmount: ForeignAmount.restore(
            t['foreign_currency'],
            t['foreign_minor'],
          ),
          labels: List<String>.from(jsonDecode(t['labels'] as String) as List),
          category: t['category'] as String,
          accountLabel: t['account_label'] as String,
          status: RecordStatus.values.byName(t['status'] as String),
          postings: postings,
        ),
      );
    }

    for (final g in goalRows) {
      repo.addGoal(
        Goal(
          id: g['id'] as String,
          workspaceId: 'me',
          title: g['title'] as String,
          savedPaise: (g['saved_paise'] as num).toInt(),
          targetPaise: (g['target_paise'] as num).toInt(),
          paused: g['paused'] == 1,
          reachedDate: DateTime.tryParse((g['reached_at'] ?? '') as String)
              ?.toLocal(),
          targetDate: DateTime.tryParse((g['target_date'] ?? '') as String),
          detail: g['detail'] as String,
          icon: g['icon'] as String,
        ),
      );
    }

    final tagRows = _decodeSavingsPlanning(meta['tags']);
    app.tags = RecordTags([
      if (tagRows is List)
        for (final t in tagRows) ?RecordTag.fromJson(t),
    ]);
    app.loadDeviceBalanceChecks(_decodeSavingsPlanning(meta['balance_checks']));
    app.hydrateFromDb(
      togetherLists: _decodeSavingsPlanning(meta['together_lists']),
      goldLoanData: _decodeSavingsPlanning(meta['gold_loans']),
      savingsPlanning: _decodeSavingsPlanning(meta['savings_planning']),
      visible: meta['visible'] != 'false',
      theme: meta['theme'],
      lock: meta['lock'] == 'true',
      smsEnabled: meta['autoSms'] == 'true',
      captureAutoSave: int.tryParse(meta['capture_auto_save'] ?? ''),
      hidden: hidden,
      order: meta['home_order'] != null
          ? List<String>.from(jsonDecode(meta['home_order']!) as List)
          : const [],
      debtMigratedV1: meta['debt_repayments_migrated_v1'] == 'true',
      debtNotice: _decodeDebtNotice(meta['debt_migration_notice']),
      loadedBudgets: [
        for (final b in budgetRows)
          Budget(
            id: b['id'] as String,
            workspaceId: 'me',
            title: b['title'] as String,
            limitPaise: (b['limit_paise'] as num).toInt(),
            periodMonths: (b['period_months'] as num).toInt(),
            category: b['category'] as String?,
            startDate: parseBudgetRange(b['start_date'], b['end_date']).$1,
            endDate: parseBudgetRange(b['start_date'], b['end_date']).$2,
            everyone: budgetScope[b['id'] as String] != 'me',
          ),
      ],
      loadedItems: [
        for (final item in _plansInOrder(itemRows, trackedRows))
          switch (normalizeSpentFor(itemSpentFor[item.id])) {
            final value? => PlannerItem.fromJson({
              ...item.toJson(),
              'spentFor': value,
            }),
            null => item,
          },
      ],
      loadedDebts: [
        for (final d in debtRows)
          Debt(
            id: d['id'] as String,
            workspaceId: 'me',
            kind: DebtKind.values.byName(d['kind'] as String),
            person: d['person'] as String,
            amountPaise: (d['amount_paise'] as num).toInt(),
            repaidPaise: (d['repaid_paise'] as num).toInt(),
            date: DateTime.parse(d['date'] as String),
            dueDate: DateTime.tryParse((d['due_date'] ?? '') as String),
            closedDate: DateTime.tryParse((d['closed_date'] ?? '') as String),
            note: d['note'] as String,
            accountId: d['account_id'] as String?,
            status: DebtStatus.values.byName(d['status'] as String),
            interest: switch (debtInterest[d['id']]) {
              final Map saved => DebtInterest.fromJson(saved['interest']),
              _ => null,
            },
            payments: switch (debtInterest[d['id']]) {
              final Map saved => DebtPayment.listFrom(saved['payments']),
              _ => const [],
            },
          ),
      ],
      loadedMatched: {
        for (final m in matchedRows)
          m['key'] as String: m['transaction_id'] as String,
      },
      loadedHistory: [
        for (final h in auditRows)
          Map<String, dynamic>.from(jsonDecode(h['payload'] as String) as Map),
      ],
      loadedLists: [
        for (final l in listRows)
          AppList(
            id: l['id'] as String,
            workspaceId: l['workspace'] as String,
            name: l['name'] as String,
            type: ListType.values.byName(l['type'] as String),
            visibility: ListVisibility.values.byName(l['visibility'] as String),
            currency: l['currency'] as String,
            status: ListStatus.values.byName(l['status'] as String),
            lockedAt: DateTime.tryParse((l['locked_at'] ?? '') as String),
            billTotalPaise: (l['bill_total_paise'] as num?)?.toInt(),
            linkedTransactionIds: List<String>.from(
              jsonDecode((l['linked_transaction_ids'] ?? '[]') as String)
                  as List,
            ),
            migratedFrom: l['migrated_from'] as String?,
            createdAt: DateTime.parse(l['created_at'] as String),
            updatedAt: DateTime.parse(l['updated_at'] as String),
          ),
      ],
      loadedListItems: [
        for (final li in listItemRows)
          ListItem(
            id: li['id'] as String,
            listId: li['list_id'] as String,
            name: li['name'] as String,
            quantityMilli: (li['quantity_milli'] as num).toInt(),
            unit: li['unit'] as String,
            estimatedPaise: (li['estimated_paise'] as num).toInt(),
            actualPaise: (li['actual_paise'] as num?)?.toInt(),
            state: ShoppingItemState.values.byName(li['state'] as String),
            carriedFromListId: li['carried_from_list_id'] as String?,
            sortOrder: (li['sort_order'] as num).toInt(),
            updatedAt: DateTime.parse(li['updated_at'] as String),
          ),
      ],
      loadedListMembers: [
        for (final lm in listMemberRows)
          ListMember(
            id: lm['id'] as String,
            listId: lm['list_id'] as String,
            name: lm['name'] as String,
            upiId: lm['upi_id'] as String?,
            userId: lm['user_id'] as String?,
            isMe: lm['is_me'] == 1,
            isKitty: lm['is_kitty'] == 1,
            coupleUnitId: lm['couple_unit_id'] as String?,
            joinedAt: DateTime.parse(lm['joined_at'] as String),
            leftAt: DateTime.tryParse((lm['left_at'] ?? '') as String),
            sortOrder: (lm['sort_order'] as num).toInt(),
            archived: lm['archived'] == 1,
          ),
      ],
      loadedListEntries: [
        for (final le in listEntryRows)
          ListEntry(
            id: le['id'] as String,
            listId: le['list_id'] as String,
            title: le['title'] as String,
            date: DateTime.parse(le['date'] as String),
            category: le['category'] as String,
            note: le['note'] as String,
            kind: ListEntryKind.values.byName(le['kind'] as String),
            refundOfEntryId: le['refund_of_entry_id'] as String?,
            payerMemberId: le['payer_member_id'] as String?,
            originalMinor: (le['original_minor'] as num).toInt(),
            currencyCode: le['currency_code'] as String,
            rateToInrMicros: (le['rate_to_inr_micros'] as num).toInt(),
            amountPaise: (le['amount_paise'] as num).toInt(),
            splitMode: SplitMode.values.byName(le['split_mode'] as String),
            taxPaise: (le['tax_paise'] as num).toInt(),
            tipPaise: (le['tip_paise'] as num).toInt(),
            discountPaise: (le['discount_paise'] as num).toInt(),
            linkedTransactionId: le['linked_transaction_id'] as String?,
            linkedPlannerItemId: le['linked_planner_item_id'] as String?,
            occurrenceKey: le['occurrence_key'] as String?,
            updatedAt: DateTime.parse(le['updated_at'] as String),
          ),
      ],
      loadedListEntryItems: [
        for (final lei in listEntryItemRows)
          ListEntryItem(
            id: lei['id'] as String,
            entryId: lei['entry_id'] as String,
            name: lei['name'] as String,
            amountPaise: (lei['amount_paise'] as num).toInt(),
            participantMemberIds: List<String>.from(
              jsonDecode((lei['participant_member_ids'] ?? '[]') as String)
                  as List,
            ),
            sortOrder: (lei['sort_order'] as num).toInt(),
          ),
      ],
      loadedListEntryShares: [
        for (final les in listEntryShareRows)
          ListEntryShare(
            entryId: les['entry_id'] as String,
            memberId: les['member_id'] as String,
            sharePaise: (les['share_paise'] as num).toInt(),
            inputValue: (les['input_value'] as num).toInt(),
            included: les['included'] == 1,
          ),
      ],
      loadedListPayments: [
        for (final lp in listPaymentRows)
          ListPayment(
            id: lp['id'] as String,
            listId: lp['list_id'] as String,
            fromMemberId: lp['from_member_id'] as String,
            toMemberId: lp['to_member_id'] as String,
            amountPaise: (lp['amount_paise'] as num).toInt(),
            date: DateTime.parse(lp['date'] as String),
            note: lp['note'] as String,
            linkedTransactionId: lp['linked_transaction_id'] as String?,
            updatedAt: DateTime.parse(lp['updated_at'] as String),
          ),
      ],
    );

    app.loadCaptures(
      captures: [
        for (final r in captureRows)
          ?PaymentCapture.fromJson(
            _decodeSavingsPlanning(r['payload'] as String?),
          ),
      ],
      appLinkedAccounts: _decodeStringMap(meta['capture_app_accounts']),
      rules: [
        for (final r in ruleRows)
          ?PayeeRule.fromJson(_decodeSavingsPlanning(r['payload'] as String?)),
      ],
    );

    _recordSnapshots(_buildSlices(app));
    // A row that could not be read is cleared by writing every record again.
    _savedRecords = unreadable
        ? null
        : _recordsById(app.ledger.transactionsFor('me'));
    _savedHistory = _historyOf(app);
    app.migrateLegacyShoppingPlans();
    app.migrateLegacyDebtRepayments();
    return (app: app, wasEmpty: false);
  }

  Future<AppController> loadBook(String name) async =>
      (await loadBookWithStatus(name)).app;

  Map<String, ({String digest, List<Map<String, Object?>> rows})> _buildSlices(
    AppController app,
  ) {
    final notice = app.debtRepaymentMigrationNotice;
    final metaRows = <Map<String, Object?>>[
      {'key': 'visible', 'value': app.showBalance.toString()},
      {'key': 'theme', 'value': app.appearance},
      {'key': 'lock', 'value': app.lockEnabled.toString()},
      {'key': 'autoSms', 'value': app.autoSms.toString()},
      {
        'key': 'capture_auto_save',
        'value': (app.captureAutoSaveLimit ?? '').toString(),
      },
      {'key': 'profile_name', 'value': app.profileName},
      {'key': 'gold_loans', 'value': jsonEncode(app.personalGoldLoanData)},
      {'key': 'savings_planning', 'value': jsonEncode(app.savingsPlanning)},
      if (app.deviceBalanceChecks.isNotEmpty)
        {'key': 'balance_checks', 'value': jsonEncode(app.deviceBalanceChecks)},
      {
        'key': 'hidden',
        'value': jsonEncode(app.hiddenSections.toList()..sort()),
      },
      {'key': 'home_order', 'value': jsonEncode(app.homeOrder)},
      {
        'key': 'tags',
        'value': jsonEncode([for (final t in app.tags.all) t.toJson()]),
      },
      if (app.ledger.transactionsFor('me').any((t) => t.spentFor != null) ||
          app.itemsFor('me').any((i) => i.spentFor != null) ||
          app.budgetsFor('me').any((b) => !b.everyone) ||
          app.spentForChoices.isNotEmpty)
        {
          'key': 'spent_for',
          'value': jsonEncode({
            'entries': {
              for (final t in app.ledger.transactionsFor('me'))
                if (t.spentFor != null) t.id: t.spentFor!,
            },
            'items': {
              for (final i in app.itemsFor('me'))
                if (i.spentFor != null) i.id: i.spentFor!,
            },
            'budgets': {
              for (final b in app.budgetsFor('me'))
                if (!b.everyone) b.id: 'me',
            },
            'choices': app.spentForChoices,
          }),
        },
      if (app.ledger.transactionsFor('me').any((t) => t.payee != null))
        {
          'key': 'payees',
          'value': jsonEncode({
            for (final t in app.ledger.transactionsFor('me'))
              if (t.payee != null) t.id: t.payee!,
          }),
        },
      if (app.ledger.transactionsFor('me').any((t) => t.offRecords))
        {
          'key': 'off_records',
          'value': jsonEncode([
            for (final t in app.ledger.transactionsFor('me'))
              if (t.offRecords) t.id,
          ]),
        },
      if (app
          .debtsFor('me')
          .any((d) => d.interest != null || d.payments.isNotEmpty))
        {
          'key': 'debt_interest',
          'value': jsonEncode({
            for (final d in app.debtsFor('me'))
              if (d.interest != null || d.payments.isNotEmpty)
                d.id: {
                  if (d.interest != null) 'interest': d.interest!.toJson(),
                  'payments': [for (final p in d.payments) p.toJson()],
                },
          }),
        },
      {
        'key': 'capture_app_accounts',
        'value': jsonEncode(app.captureQueue.appLinkedAccounts),
      },
      if (app.togetherListsState case final state?)
        {'key': 'together_lists', 'value': jsonEncode(state)},
      {
        'key': 'debt_repayments_migrated_v1',
        'value': app.debtRepaymentsMigratedV1.toString(),
      },
      if (notice != null)
        {
          'key': 'debt_migration_notice',
          'value': jsonEncode({
            'converted': notice.converted,
            'needsReview': notice.needsReview,
            'dismissed': notice.dismissed,
          }),
        },
    ];

    final accountRows = <Map<String, Object?>>[
      for (final a in app.ledger.accountsFor('me'))
        {
          'id': a.id,
          'name': a.name,
          'kind': a.kind.name,
          'opening_paise': a.openingPaise,
          'icon': a.icon,
          'archived': a.archived ? 1 : 0,
          'color_value': a.colorValue,
          'card_details': a.cardDetails == null
              ? null
              : jsonEncode(a.cardDetails!.toJson()),
          'bank_details': a.bankDetails == null
              ? null
              : jsonEncode(a.bankDetails!.toJson()),
        },
    ];

    final goalRows = <Map<String, Object?>>[
      for (final g in app.ledger.goalsFor('me'))
        {
          'id': g.id,
          'title': g.title,
          'paused': g.paused ? 1 : 0,
          'reached_at': g.reachedDate?.toUtc().toIso8601String(),
          'saved_paise': g.savedPaise,
          'target_paise': g.targetPaise,
          'target_date': g.targetDate?.toIso8601String(),
          'detail': g.detail,
          'icon': g.icon,
        },
    ];

    final budgetRows = <Map<String, Object?>>[
      for (final b in app.budgetsFor('me'))
        {
          'id': b.id,
          'title': b.title,
          'limit_paise': b.limitPaise,
          'period_months': b.periodMonths,
          'category': b.category,
          'start_date': b.oneTime ? budgetDay(b.startDate!) : null,
          'end_date': b.oneTime ? budgetDay(b.endDate!) : null,
        },
    ];

    final itemRows = <Map<String, Object?>>[
      for (final i in app.itemsFor('me'))
        if (trackedTableOf(i) == null)
          {
            'id': i.id,
            'type': i.type.name,
            'title': i.title,
            'amount': i.amount,
            'date': i.date?.toIso8601String(),
            'note': i.note,
            'account': i.account,
            'destination_account': i.destinationAccount,
            'payment_details': i.payment.isDefault
                ? null
                : jsonEncode(i.payment.toJson()),
            'interval': i.interval,
            'anchor_day': i.anchorDay,
            'done': i.done ? 1 : 0,
            'auto_post': i.autoPost ? 1 : 0,
            'basis': i.basis,
            'attachment': i.attachment,
            'record_id': i.recordId,
            'cycle_start': i.cycleStart?.toIso8601String(),
          },
    ];

    final subscriptionRows = <Map<String, Object?>>[];
    final refillRows = <Map<String, Object?>>[];
    for (final (position, i) in app.itemsFor('me').indexed) {
      switch (trackedTableOf(i)) {
        case subscriptionsTable:
          subscriptionRows.add(trackedRow(i, position));
        case refillsTable:
          refillRows.add(trackedRow(i, position));
      }
    }

    final debtRows = <Map<String, Object?>>[
      for (final d in app.debtsFor('me'))
        {
          'id': d.id,
          'kind': d.kind.name,
          'person': d.person,
          'amount_paise': d.amountPaise,
          'repaid_paise': d.repaidPaise,
          'date': d.date.toIso8601String(),
          'due_date': d.dueDate?.toIso8601String(),
          'closed_date': d.closedDate?.toIso8601String(),
          'note': d.note,
          'account_id': d.accountId,
          'status': d.status.name,
        },
    ];

    final matchedRows = <Map<String, Object?>>[
      for (final entry in app.matchedImports.entries)
        {'key': entry.key, 'transaction_id': entry.value},
    ];

    final captureRows = <Map<String, Object?>>[
      for (final c in app.captureQueue.captures)
        {
          'id': c.id,
          'txn_time': c.txnTime.toIso8601String(),
          'payload': jsonEncode(c.toJson()),
        },
    ];

    final ruleRows = <Map<String, Object?>>[
      for (final r in app.payeeRules.values)
        {'payee_key': r.payeeKey, 'payload': jsonEncode(r.toJson())},
    ];

    final listRows = <Map<String, Object?>>[
      for (final l in app.allStoredLists)
        {
          'id': l.id,
          'workspace': l.workspaceId,
          'name': l.name,
          'type': l.type.name,
          'visibility': l.visibility.name,
          'currency': l.currency,
          'status': l.status.name,
          'locked_at': l.lockedAt?.toIso8601String(),
          'bill_total_paise': l.billTotalPaise,
          'linked_transaction_ids': jsonEncode(l.linkedTransactionIds),
          'migrated_from': l.migratedFrom,
          'created_at': l.createdAt.toIso8601String(),
          'updated_at': l.updatedAt.toIso8601String(),
        },
    ];

    final listItemRows = <Map<String, Object?>>[
      for (final li in app.allListItems)
        {
          'id': li.id,
          'list_id': li.listId,
          'name': li.name,
          'quantity_milli': li.quantityMilli,
          'unit': li.unit,
          'estimated_paise': li.estimatedPaise,
          'actual_paise': li.actualPaise,
          'state': li.state.name,
          'carried_from_list_id': li.carriedFromListId,
          'sort_order': li.sortOrder,
          'updated_at': li.updatedAt.toIso8601String(),
        },
    ];

    final listMemberRows = <Map<String, Object?>>[
      for (final lm in app.allListMembers)
        {
          'id': lm.id,
          'list_id': lm.listId,
          'name': lm.name,
          'upi_id': lm.upiId,
          'user_id': lm.userId,
          'is_me': lm.isMe ? 1 : 0,
          'is_kitty': lm.isKitty ? 1 : 0,
          'couple_unit_id': lm.coupleUnitId,
          'joined_at': lm.joinedAt.toIso8601String(),
          'left_at': lm.leftAt?.toIso8601String(),
          'sort_order': lm.sortOrder,
          'archived': lm.archived ? 1 : 0,
        },
    ];

    final listEntryRows = <Map<String, Object?>>[
      for (final le in app.allListEntries)
        {
          'id': le.id,
          'list_id': le.listId,
          'title': le.title,
          'date': le.date.toIso8601String(),
          'category': le.category,
          'note': le.note,
          'kind': le.kind.name,
          'refund_of_entry_id': le.refundOfEntryId,
          'payer_member_id': le.payerMemberId,
          'original_minor': le.originalMinor,
          'currency_code': le.currencyCode,
          'rate_to_inr_micros': le.rateToInrMicros,
          'amount_paise': le.amountPaise,
          'split_mode': le.splitMode.name,
          'tax_paise': le.taxPaise,
          'tip_paise': le.tipPaise,
          'discount_paise': le.discountPaise,
          'linked_transaction_id': le.linkedTransactionId,
          'linked_planner_item_id': le.linkedPlannerItemId,
          'occurrence_key': le.occurrenceKey,
          'updated_at': le.updatedAt.toIso8601String(),
        },
    ];

    final listEntryItemRows = <Map<String, Object?>>[
      for (final lei in app.allListEntryItems)
        {
          'id': lei.id,
          'entry_id': lei.entryId,
          'name': lei.name,
          'amount_paise': lei.amountPaise,
          'participant_member_ids': jsonEncode(lei.participantMemberIds),
          'sort_order': lei.sortOrder,
        },
    ];

    final listEntryShareRows = <Map<String, Object?>>[
      for (final les in app.allListEntryShares)
        {
          'entry_id': les.entryId,
          'member_id': les.memberId,
          'share_paise': les.sharePaise,
          'input_value': les.inputValue,
          'included': les.included ? 1 : 0,
        },
    ];

    final listPaymentRows = <Map<String, Object?>>[
      for (final lp in app.allListPayments)
        {
          'id': lp.id,
          'list_id': lp.listId,
          'from_member_id': lp.fromMemberId,
          'to_member_id': lp.toMemberId,
          'amount_paise': lp.amountPaise,
          'date': lp.date.toIso8601String(),
          'note': lp.note,
          'linked_transaction_id': lp.linkedTransactionId,
          'updated_at': lp.updatedAt.toIso8601String(),
        },
    ];

    final listsChildrenDigest = jsonEncode([
      listRows,
      listItemRows,
      listMemberRows,
      listEntryRows,
      listEntryItemRows,
      listEntryShareRows,
      listPaymentRows,
    ]);
    return {
      'app_meta': (digest: jsonEncode(metaRows), rows: metaRows),
      'accounts': (digest: jsonEncode(accountRows), rows: accountRows),
      'goals': (digest: jsonEncode(goalRows), rows: goalRows),
      'budgets': (digest: jsonEncode(budgetRows), rows: budgetRows),
      'planner_items': (digest: jsonEncode(itemRows), rows: itemRows),
      subscriptionsTable: (
        digest: jsonEncode(subscriptionRows),
        rows: subscriptionRows,
      ),
      refillsTable: (digest: jsonEncode(refillRows), rows: refillRows),
      'debts': (digest: jsonEncode(debtRows), rows: debtRows),
      'matched_imports': (digest: jsonEncode(matchedRows), rows: matchedRows),
      'payment_captures': (digest: jsonEncode(captureRows), rows: captureRows),
      'payee_rules': (digest: jsonEncode(ruleRows), rows: ruleRows),
      'lists': (digest: listsChildrenDigest, rows: listRows),
      'list_items': (digest: listsChildrenDigest, rows: listItemRows),
      'list_members': (digest: listsChildrenDigest, rows: listMemberRows),
      'list_entries': (digest: listsChildrenDigest, rows: listEntryRows),
      'list_entry_items': (
        digest: listsChildrenDigest,
        rows: listEntryItemRows,
      ),
      'list_entry_shares': (
        digest: listsChildrenDigest,
        rows: listEntryShareRows,
      ),
      'list_payments': (digest: listsChildrenDigest, rows: listPaymentRows),
    };
  }

  void _recordSnapshots(
    Map<String, ({String digest, List<Map<String, Object?>> rows})> slices,
  ) {
    for (final entry in slices.entries) {
      _sliceSnapshots[entry.key] = entry.value.digest;
    }
  }

  /// Persists only modified tables into SQLite and skips unchanged slices.
  /// Returns the list of table names actually written (helpful for diagnostics
  /// and tests).
  Future<List<String>> saveBook(AppController app) async {
    final slices = _buildSlices(app);
    final records = app.ledger.transactionsFor('me');
    final recordChanges = _recordChanges(records);
    final history = _historyOf(app);
    final historyChanges = _historyChanges(history);
    const parentFirstOrder = [
      'app_meta',
      'accounts',
      'goals',
      'budgets',
      'planner_items',
      subscriptionsTable,
      refillsTable,
      'debts',
      'matched_imports',
      'payment_captures',
      'payee_rules',
      'lists',
      'list_items',
      'list_members',
      'list_entries',
      'list_entry_items',
      'list_entry_shares',
      'list_payments',
    ];
    final dirtyTables = <String>[];
    for (final table in parentFirstOrder) {
      if (_sliceSnapshots[table] != slices[table]!.digest) {
        dirtyTables.add(table);
      }
    }
    if (dirtyTables.isEmpty &&
        recordChanges == null &&
        historyChanges == null) {
      return const [];
    }

    await _db.transaction((txn) async {
      final batch = txn.batch();
      // Delete children before parents to satisfy ON DELETE foreign keys.
      for (final table in parentFirstOrder.reversed) {
        if (dirtyTables.contains(table)) batch.delete(table);
      }
      // Insert parents before children.
      for (final table in dirtyTables) {
        for (final row in slices[table]!.rows) {
          batch.insert(table, row);
        }
      }
      if (recordChanges != null) _writeRecords(batch, recordChanges);
      if (historyChanges != null) _writeHistory(batch, historyChanges);
      await batch.commit(noResult: true);
    });
    _recordSnapshots(slices);
    _savedRecords = _recordsById(records);
    _savedHistory = history;
    return [
      ...dirtyTables,
      if (recordChanges != null) ...['transactions', 'postings'],
      if (historyChanges != null) 'audit_history',
    ];
  }

  static Map<String, LedgerTransaction> _recordsById(
    List<LedgerTransaction> records,
  ) {
    final byId = {for (final t in records) t.id: t};
    // Checked here because writing only the changes would drop one of them.
    if (byId.length != records.length) {
      throw StateError('Two records have the same ID');
    }
    return byId;
  }

  /// What a save must do to the records, or null when nothing changed. A
  /// record never changes in place, so the same object needs no comparing.
  _RecordChanges? _recordChanges(List<LedgerTransaction> records) {
    final now = _recordsById(records);
    final saved = _savedRecords;
    if (saved == null) return (remove: null, add: records);
    bool same(LedgerTransaction a, LedgerTransaction? b) =>
        identical(a, b) ||
        b != null &&
            jsonEncode([_recordRow(a), _postingRows(a)]) ==
                jsonEncode([_recordRow(b), _postingRows(b)]);
    final add = [
      for (final t in records)
        if (!same(t, saved[t.id])) t,
    ];
    final added = {for (final t in add) t.id};
    final remove = [
      for (final id in saved.keys)
        if (added.contains(id) || !now.containsKey(id)) id,
    ];
    if (add.isEmpty && remove.isEmpty) return null;
    // Clearing the tables is quicker than removing most rows one by one.
    return remove.length * 2 > saved.length
        ? (remove: null, add: records)
        : (remove: remove, add: add);
  }

  static void _writeRecords(Batch batch, _RecordChanges changes) {
    if (changes.remove case final ids?) {
      for (final id in ids) {
        batch.delete('postings', where: 'transaction_id = ?', whereArgs: [id]);
        batch.delete('transactions', where: 'id = ?', whereArgs: [id]);
      }
    } else {
      batch.delete('postings');
      batch.delete('transactions');
    }
    for (final t in changes.add) {
      batch.insert('transactions', _recordRow(t));
      for (final row in _postingRows(t)) {
        batch.insert('postings', row);
      }
    }
  }

  static Map<String, Object?> _recordRow(LedgerTransaction t) => {
    'id': t.id,
    'title': t.title,
    'date': t.date.toIso8601String(),
    'kind': t.kind.name,
    'refund_of': t.refundOf,
    'foreign_currency': t.foreignAmount?.currency.code,
    'foreign_minor': t.foreignAmount?.minorUnits,
    'paid_by_me': t.split == null ? null : (t.split!.paidByMe ? 1 : 0),
    'my_share_bps': t.split?.myShareBps,
    'my_share_paise': t.split?.mySharePaise,
    'settles_list_payment_id': t.settlesListPaymentId,
    'settles_debt_id': t.settlesDebtId,
    'linked_list_id': t.linkedListId,
    'linked_list_entry_id': t.linkedListEntryId,
    'labels': jsonEncode(t.labels),
    'category': t.category,
    'account_label': t.accountLabel,
    'status': t.status.name,
  };

  static List<Map<String, Object?>> _postingRows(LedgerTransaction t) => [
    for (final p in t.postings)
      {
        'transaction_id': t.id,
        'account_id': p.accountId,
        'amount_paise': p.amountPaise,
      },
  ];

  static List<String> _historyOf(AppController app) => [
    for (final h in app.history)
      if (h['workspace'] == 'me') jsonEncode(h),
  ];

  /// History only grows at its end and is cut at its start, so usually a save
  /// removes a few old rows and adds a few new ones.
  _HistoryChanges? _historyChanges(List<String> now) {
    final saved = _savedHistory;
    if (saved == null) return (removeFirst: null, add: now);
    for (var cut = 0; cut <= saved.length; cut++) {
      final kept = saved.length - cut;
      if (kept > now.length) continue;
      var i = 0;
      while (i < kept && saved[cut + i] == now[i]) {
        i++;
      }
      if (i < kept) continue;
      if (kept == 0 && cut > 0) break;
      if (cut == 0 && kept == now.length) return null;
      return (removeFirst: cut, add: now.sublist(kept));
    }
    return (removeFirst: null, add: now);
  }

  static void _writeHistory(Batch batch, _HistoryChanges changes) {
    if (changes.removeFirst case final count?) {
      if (count > 0) {
        batch.delete(
          'audit_history',
          where: 'id IN (SELECT id FROM audit_history ORDER BY id ASC LIMIT ?)',
          whereArgs: [count],
        );
      }
    } else {
      batch.delete('audit_history');
    }
    for (final payload in changes.add) {
      batch.insert('audit_history', {'payload': payload});
    }
  }

  /// Keeps the raw text of an allow-listed payment message on this device so
  /// the inbox can show the original. It never enters the book or a backup and
  /// is purged by [purgeCaptureTexts].
  Future<void> saveCaptureText({
    required String captureId,
    required String source,
    required String sender,
    required String text,
    required DateTime receivedAt,
  }) => _db.insert('capture_texts', {
    'capture_id': captureId,
    'received_at': receivedAt.toUtc().toIso8601String(),
    'source': source,
    'sender': sender,
    'body': text,
  });

  /// Raw messages behind one capture, oldest first.
  Future<List<String>> captureTexts(String captureId) async {
    final rows = await _db.query(
      'capture_texts',
      columns: ['body'],
      where: 'capture_id = ?',
      whereArgs: [captureId],
      orderBy: 'received_at ASC',
    );
    return [for (final r in rows) r['body'] as String];
  }

  /// Deletes raw message text older than [keep]. Returns the rows removed.
  Future<int> purgeCaptureTexts(
    DateTime now, {
    Duration keep = captureTextRetention,
  }) => _db.delete(
    'capture_texts',
    where: 'received_at < ?',
    whereArgs: [now.subtract(keep).toUtc().toIso8601String()],
  );

  /// Names this install in cloud uploads. Made once and never changed.
  Future<String> installId() async {
    final rows = await _db.query('sync_meta', where: "key = 'install'");
    if (rows.isNotEmpty) return rows.single['value'] as String;
    final random = Random.secure();
    final id = [
      for (var i = 0; i < 8; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await _db.insert('sync_meta', {'key': 'install', 'value': id});
    return id;
  }

  /// Books this phone and the cloud both had, newest first.
  Future<List<({String mark, String seen, String book})>> syncPoints() async {
    final rows = await _db.query('sync_points', orderBy: 'id DESC');
    final books = await _unpackAll([
      for (final r in rows) r['book'] as Uint8List,
    ]);
    return [
      for (final (i, r) in rows.indexed)
        (mark: r['mark'] as String, seen: r['seen'] as String, book: books[i]),
    ];
  }

  /// Keeps the newest six points and the one named [keep].
  Future<void> addSyncPoint({
    required String mark,
    required String seen,
    required String book,
    required String keep,
  }) async {
    final packed = await _pack(book);
    await _db.transaction((txn) async {
      await txn.delete('sync_points', where: 'mark = ?', whereArgs: [mark]);
      await txn.insert('sync_points', {
        'mark': mark,
        'seen': seen,
        'book': packed,
      });
      await txn.delete(
        'sync_points',
        where:
            'mark != ? AND id NOT IN '
            '(SELECT id FROM sync_points ORDER BY id DESC LIMIT 6)',
        whereArgs: [keep],
      );
    });
  }

  /// Earlier copies of the book, newest first, without their contents.
  Future<List<Map<String, Object?>>> bookCopies() => _db.query(
    'book_copies',
    columns: ['id', 'at', 'reason', 'accounts', 'records'],
    orderBy: 'id DESC',
  );

  /// One copy's book, or null when it is gone.
  Future<String?> bookCopy(int id) async {
    final rows = await _db.query(
      'book_copies',
      columns: ['book'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty
        ? null
        : (await _unpackAll([rows.single['book'] as Uint8List])).single;
  }

  Future<void> addBookCopy({
    required String book,
    required DateTime at,
    required String reason,
    required int accounts,
    required int records,
  }) async => _db.insert('book_copies', {
    'at': at.toUtc().toIso8601String(),
    'reason': reason,
    'accounts': accounts,
    'records': records,
    'book': await _pack(book),
  });

  Future<void> deleteBookCopies(Iterable<int> ids) async {
    for (final id in ids) {
      await _db.delete('book_copies', where: 'id = ?', whereArgs: [id]);
    }
  }

  Future<void> close() => _db.close();
}

/// Compressed, because Android cannot read rows over about two megabytes.
Future<Uint8List> _pack(String text) => _aside(
  text.length,
  () => Uint8List.fromList(gzip.encode(utf8.encode(text))),
);

Future<List<String>> _unpackAll(List<Uint8List> all) => _aside(
  all.fold(0, (sum, b) => sum + b.length * 10),
  () => [for (final bytes in all) utf8.decode(gzip.decode(bytes))],
);

/// Runs [work] on about [size] characters. A large book is handled away from
/// the screen's own thread, so scrolling and typing don't stop for it.
Future<T> _aside<T>(int size, T Function() work) async =>
    size < 200000 ? work() : Isolate.run(work);

/// Records to take out of SQLite and to write. A null [remove] clears all.
typedef _RecordChanges = ({List<String>? remove, List<LedgerTransaction> add});

/// Oldest history rows to remove and new ones to write. Null clears all.
typedef _HistoryChanges = ({int? removeFirst, List<String> add});

/// How long raw payment message text stays on the device.
const captureTextRetention = Duration(days: 30);

Future<void> _createCaptureTables(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS payment_captures ('
    'id TEXT PRIMARY KEY, txn_time TEXT NOT NULL, payload TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS payee_rules ('
    'payee_key TEXT PRIMARY KEY, payload TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS capture_texts ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, capture_id TEXT NOT NULL, '
    'received_at TEXT NOT NULL, source TEXT NOT NULL, sender TEXT NOT NULL, '
    'body TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS capture_texts_capture_idx '
    'ON capture_texts(capture_id)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS capture_texts_received_idx '
    'ON capture_texts(received_at)',
  );
}

Future<void> _createListTablesV11(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS lists ('
    'id TEXT PRIMARY KEY, workspace TEXT NOT NULL, name TEXT NOT NULL, '
    'type TEXT NOT NULL, visibility TEXT NOT NULL, currency TEXT NOT NULL, '
    'status TEXT NOT NULL, locked_at TEXT, bill_total_paise INTEGER, '
    "linked_transaction_ids TEXT NOT NULL DEFAULT '[]', "
    'migrated_from TEXT, created_at TEXT NOT NULL, updated_at TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS list_items ('
    'id TEXT PRIMARY KEY, '
    'list_id TEXT NOT NULL REFERENCES lists(id) ON DELETE CASCADE, '
    'name TEXT NOT NULL, quantity_milli INTEGER NOT NULL, unit TEXT NOT NULL, '
    'estimated_paise INTEGER NOT NULL, actual_paise INTEGER, '
    'state TEXT NOT NULL, carried_from_list_id TEXT, '
    'sort_order INTEGER NOT NULL, updated_at TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS list_items_list_idx ON list_items(list_id)',
  );
}

PlannerItem _plannerItem(Map<String, Object?> i) => PlannerItem(
  id: i['id'] as String,
  workspace: 'me',
  type: PlanType.values.byName(i['type'] as String),
  title: i['title'] as String,
  amount: (i['amount'] as num).toInt(),
  date: DateTime.tryParse((i['date'] ?? '') as String),
  note: i['note'] as String,
  account: i['account'] as String,
  destinationAccount: i['destination_account'] as String,
  payment: PlannedPayment.fromJson(
    _decodeSavingsPlanning(i['payment_details'] as String?),
  ),
  interval: (i['interval'] as num).toInt(),
  anchorDay: (i['anchor_day'] as num).toInt(),
  done: (i['done'] as num).toInt() == 1,
  autoPost: (i['auto_post'] as num).toInt() == 1,
  basis: (i['basis'] as num).toInt(),
  attachment: i['attachment'] as String?,
  recordId: i['record_id'] as String?,
  cycleStart: DateTime.tryParse((i['cycle_start'] ?? '') as String),
);

/// Every plan in the order it was saved. Tracked plans know their place; the
/// others fill the gaps.
List<PlannerItem> _plansInOrder(
  List<Map<String, Object?>> planRows,
  List<Map<String, Object?>> trackedRows,
) {
  final items = [for (final row in planRows) _plannerItem(row)];
  final tracked = [...trackedRows]
    ..sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
  for (final row in tracked) {
    final place = (row['position'] as num).toInt().clamp(0, items.length);
    items.insert(place, trackedItem(row));
  }
  return items;
}

/// Sync notes and earlier copies. They belong to this device only.
Future<void> _createSyncTables(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE sync_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE TABLE sync_points ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, mark TEXT NOT NULL UNIQUE, '
    'seen TEXT NOT NULL, book BLOB NOT NULL)',
  );
  await db.execute(
    'CREATE TABLE book_copies ('
    'id INTEGER PRIMARY KEY AUTOINCREMENT, at TEXT NOT NULL, '
    'reason TEXT NOT NULL, accounts INTEGER NOT NULL, '
    'records INTEGER NOT NULL, book BLOB NOT NULL)',
  );
}

Future<void> _upgradeToV12(DatabaseExecutor db) async {
  await db.execute('ALTER TABLE transactions ADD COLUMN paid_by_me INTEGER');
  await db.execute('ALTER TABLE transactions ADD COLUMN my_share_bps INTEGER');
  await db.execute(
    'ALTER TABLE transactions ADD COLUMN my_share_paise INTEGER',
  );
  await db.execute(
    'ALTER TABLE transactions ADD COLUMN settles_list_payment_id TEXT',
  );
  await db.execute('ALTER TABLE transactions ADD COLUMN settles_debt_id TEXT');
  await db.execute('ALTER TABLE transactions ADD COLUMN linked_list_id TEXT');
  await db.execute(
    'ALTER TABLE transactions ADD COLUMN linked_list_entry_id TEXT',
  );
  await _createListTablesV12(db);
}

Future<void> _createListTablesV12(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS list_members ('
    'id TEXT PRIMARY KEY, '
    'list_id TEXT NOT NULL REFERENCES lists(id) ON DELETE CASCADE, '
    'name TEXT NOT NULL, upi_id TEXT, user_id TEXT, '
    'is_me INTEGER NOT NULL DEFAULT 0, is_kitty INTEGER NOT NULL DEFAULT 0, '
    'couple_unit_id TEXT, joined_at TEXT NOT NULL, left_at TEXT, '
    'sort_order INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS list_members_list_idx ON list_members(list_id)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS list_entries ('
    'id TEXT PRIMARY KEY, '
    'list_id TEXT NOT NULL REFERENCES lists(id) ON DELETE CASCADE, '
    'title TEXT NOT NULL, date TEXT NOT NULL, category TEXT NOT NULL, '
    'note TEXT NOT NULL, kind TEXT NOT NULL, refund_of_entry_id TEXT, '
    'payer_member_id TEXT, original_minor INTEGER NOT NULL, '
    'currency_code TEXT NOT NULL, rate_to_inr_micros INTEGER NOT NULL, '
    'amount_paise INTEGER NOT NULL, split_mode TEXT NOT NULL, '
    'tax_paise INTEGER NOT NULL DEFAULT 0, tip_paise INTEGER NOT NULL DEFAULT 0, '
    'discount_paise INTEGER NOT NULL DEFAULT 0, '
    'linked_transaction_id TEXT, linked_planner_item_id TEXT, '
    'occurrence_key TEXT, updated_at TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS list_entries_list_idx ON list_entries(list_id)',
  );
  await db.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS list_entries_linked_tx_uidx '
    'ON list_entries(linked_transaction_id) '
    'WHERE linked_transaction_id IS NOT NULL',
  );
  await db.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS list_entries_plan_occ_uidx '
    'ON list_entries(list_id, linked_planner_item_id, occurrence_key) '
    'WHERE linked_planner_item_id IS NOT NULL AND occurrence_key IS NOT NULL',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS list_entry_items ('
    'id TEXT PRIMARY KEY, '
    'entry_id TEXT NOT NULL REFERENCES list_entries(id) ON DELETE CASCADE, '
    'name TEXT NOT NULL, amount_paise INTEGER NOT NULL, '
    "participant_member_ids TEXT NOT NULL DEFAULT '[]', "
    'sort_order INTEGER NOT NULL)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS list_entry_items_entry_idx '
    'ON list_entry_items(entry_id)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS list_entry_shares ('
    'entry_id TEXT NOT NULL REFERENCES list_entries(id) ON DELETE CASCADE, '
    'member_id TEXT NOT NULL, share_paise INTEGER NOT NULL, '
    'input_value INTEGER NOT NULL DEFAULT 0, '
    'included INTEGER NOT NULL DEFAULT 1, '
    'PRIMARY KEY (entry_id, member_id))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS list_payments ('
    'id TEXT PRIMARY KEY, '
    'list_id TEXT NOT NULL REFERENCES lists(id) ON DELETE CASCADE, '
    'from_member_id TEXT NOT NULL, to_member_id TEXT NOT NULL, '
    'amount_paise INTEGER NOT NULL, date TEXT NOT NULL, note TEXT NOT NULL, '
    'linked_transaction_id TEXT, updated_at TEXT NOT NULL)',
  );
  await db.execute(
    'CREATE INDEX IF NOT EXISTS list_payments_list_idx ON list_payments(list_id)',
  );
  await db.execute(
    'CREATE UNIQUE INDEX IF NOT EXISTS list_payments_linked_tx_uidx '
    'ON list_payments(linked_transaction_id) '
    'WHERE linked_transaction_id IS NOT NULL',
  );
}

({int converted, int needsReview, bool dismissed})? _decodeDebtNotice(
  String? raw,
) {
  final decoded = _decodeSavingsPlanning(raw);
  if (decoded is! Map) return null;
  final converted = (decoded['converted'] as num?)?.toInt() ?? 0;
  final needsReview = (decoded['needsReview'] as num?)?.toInt() ?? 0;
  final dismissed = decoded['dismissed'] == true;
  if (converted == 0 && needsReview == 0) return null;
  return (converted: converted, needsReview: needsReview, dismissed: dismissed);
}

Map<String, String> _decodeStringMap(String? raw) {
  final decoded = _decodeSavingsPlanning(raw);
  if (decoded is! Map) return const {};
  return {
    for (final e in decoded.entries)
      if (e.key is String && e.value is String)
        e.key as String: e.value as String,
  };
}

Object? _decodeSavingsPlanning(String? raw) {
  if (raw == null) return null;
  try {
    return jsonDecode(raw);
  } on FormatException {
    return null;
  }
}
