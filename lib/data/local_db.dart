import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../application/app_controller.dart';
import '../domain/account_credit.dart';
import '../domain/bank_details.dart';
import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/payment_capture.dart';
import '../domain/payment_capture_rules.dart';
import '../domain/planner.dart';
import '../domain/planned_payment.dart';
import 'in_memory_ledger.dart';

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

  @visibleForTesting
  LocalDatabase.withDatabase(this._db);

  static Future<LocalDatabase> open(String owner) async {
    final safeOwner = owner.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dbPath = p.join(
      await getDatabasesPath(),
      'kanakupulla_$safeOwner.db',
    );
    final db = await openDatabase(
      dbPath,
      version: 10,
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
          'foreign_currency TEXT, foreign_minor INTEGER)',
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
    late final List<Map<String, Object?>> debtRows;
    late final List<Map<String, Object?>> matchedRows;
    late final List<Map<String, Object?>> auditRows;
    late final List<Map<String, Object?>> captureRows;
    late final List<Map<String, Object?>> ruleRows;

    await _db.transaction((txn) async {
      metaRows = await txn.query('app_meta');
      accountRows = await txn.query('accounts');
      if (metaRows.isEmpty && accountRows.isEmpty) {
        postingRows = const [];
        txRows = const [];
        goalRows = const [];
        budgetRows = const [];
        itemRows = const [];
        debtRows = const [];
        matchedRows = const [];
        auditRows = const [];
        captureRows = const [];
        ruleRows = const [];
        return;
      }
      postingRows = await txn.query('postings');
      txRows = await txn.query('transactions');
      goalRows = await txn.query('goals');
      budgetRows = await txn.query('budgets');
      itemRows = await txn.query('planner_items');
      debtRows = await txn.query('debts');
      matchedRows = await txn.query('matched_imports');
      auditRows = await txn.query('audit_history', orderBy: 'id ASC');
      captureRows = await txn.query('payment_captures');
      ruleRows = await txn.query('payee_rules');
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

    for (final t in txRows) {
      final id = t['id'] as String;
      final postings = postingsByTx[id];
      if (postings == null || postings.length < 2) continue;
      repo.addTransaction(
        LedgerTransaction(
          id: id,
          workspaceId: 'me',
          title: t['title'] as String,
          date: DateTime.parse(t['date'] as String),
          kind: TransactionKind.values.byName(t['kind'] as String),
          refundOf: t['refund_of'] as String?,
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

    app.hydrateFromDb(
      goldLoanData: _decodeSavingsPlanning(meta['gold_loans']),
      savingsPlanning: _decodeSavingsPlanning(meta['savings_planning']),
      visible: meta['visible'] != 'false',
      theme: meta['theme'],
      lock: meta['lock'] == 'true',
      smsEnabled: meta['autoSms'] == 'true',
      hidden: hidden,
      order: meta['home_order'] != null
          ? List<String>.from(jsonDecode(meta['home_order']!) as List)
          : const [],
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
          ),
      ],
      loadedItems: [
        for (final i in itemRows)
          PlannerItem(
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
          ),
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
    return (app: app, wasEmpty: false);
  }

  Future<AppController> loadBook(String name) async =>
      (await loadBookWithStatus(name)).app;

  Map<String, ({String digest, List<Map<String, Object?>> rows})> _buildSlices(
    AppController app,
  ) {
    final metaRows = <Map<String, Object?>>[
      {'key': 'visible', 'value': app.showBalance.toString()},
      {'key': 'theme', 'value': app.appearance},
      {'key': 'lock', 'value': app.lockEnabled.toString()},
      {'key': 'autoSms', 'value': app.autoSms.toString()},
      {'key': 'profile_name', 'value': app.profileName},
      {'key': 'gold_loans', 'value': jsonEncode(app.personalGoldLoanData)},
      {'key': 'savings_planning', 'value': jsonEncode(app.savingsPlanning)},
      {
        'key': 'hidden',
        'value': jsonEncode(app.hiddenSections.toList()..sort()),
      },
      {'key': 'home_order', 'value': jsonEncode(app.homeOrder)},
      {
        'key': 'capture_app_accounts',
        'value': jsonEncode(app.captureQueue.appLinkedAccounts),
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

    final txRows = <Map<String, Object?>>[];
    final postingRows = <Map<String, Object?>>[];
    for (final t in app.ledger.transactionsFor('me')) {
      txRows.add({
        'id': t.id,
        'title': t.title,
        'date': t.date.toIso8601String(),
        'kind': t.kind.name,
        'refund_of': t.refundOf,
        'foreign_currency': t.foreignAmount?.currency.code,
        'foreign_minor': t.foreignAmount?.minorUnits,
        'labels': jsonEncode(t.labels),
        'category': t.category,
        'account_label': t.accountLabel,
        'status': t.status.name,
      });
      for (final posting in t.postings) {
        postingRows.add({
          'transaction_id': t.id,
          'account_id': posting.accountId,
          'amount_paise': posting.amountPaise,
        });
      }
    }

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

    final auditRows = <Map<String, Object?>>[
      for (final h in app.history.where((e) => e['workspace'] == 'me'))
        {'payload': jsonEncode(h)},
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

    final txCombinedDigest = jsonEncode([txRows, postingRows]);
    return {
      'app_meta': (digest: jsonEncode(metaRows), rows: metaRows),
      'accounts': (digest: jsonEncode(accountRows), rows: accountRows),
      'transactions': (digest: txCombinedDigest, rows: txRows),
      'postings': (digest: txCombinedDigest, rows: postingRows),
      'goals': (digest: jsonEncode(goalRows), rows: goalRows),
      'budgets': (digest: jsonEncode(budgetRows), rows: budgetRows),
      'planner_items': (digest: jsonEncode(itemRows), rows: itemRows),
      'debts': (digest: jsonEncode(debtRows), rows: debtRows),
      'matched_imports': (digest: jsonEncode(matchedRows), rows: matchedRows),
      'audit_history': (digest: jsonEncode(auditRows), rows: auditRows),
      'payment_captures': (digest: jsonEncode(captureRows), rows: captureRows),
      'payee_rules': (digest: jsonEncode(ruleRows), rows: ruleRows),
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
    final dirtyTables = <String>[];
    for (final table in const [
      'app_meta',
      'accounts',
      'transactions',
      'postings',
      'goals',
      'budgets',
      'planner_items',
      'debts',
      'matched_imports',
      'audit_history',
      'payment_captures',
      'payee_rules',
    ]) {
      if (_sliceSnapshots[table] != slices[table]!.digest) {
        dirtyTables.add(table);
      }
    }
    if (dirtyTables.isEmpty) return const [];

    await _db.transaction((txn) async {
      final batch = txn.batch();
      // Delete children before parents if transactions & postings both update.
      if (dirtyTables.contains('postings')) batch.delete('postings');
      for (final table in dirtyTables) {
        if (table == 'postings') continue;
        batch.delete(table);
      }
      for (final table in dirtyTables) {
        for (final row in slices[table]!.rows) {
          batch.insert(table, row);
        }
      }
      await batch.commit(noResult: true);
    });
    _recordSnapshots(slices);
    return dirtyTables;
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

  Future<void> close() => _db.close();
}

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
