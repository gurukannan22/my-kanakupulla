import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../app_state.dart';
import '../domain/account_credit.dart';
import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/ledger.dart';
import '../domain/money.dart';
import '../domain/planner.dart';
import 'demo_repository.dart';

/// Normalized on-device SQLite database for a user's personal book.
class LocalDatabase {
  LocalDatabase._(this._db);
  final Database _db;

  static Future<LocalDatabase> open(String owner) async {
    final safeOwner = owner.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final dbPath = p.join(
      await getDatabasesPath(),
      'kanakupulla_$safeOwner.db',
    );
    final db = await openDatabase(
      dbPath,
      version: 4,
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
          'card_details TEXT, archived INTEGER NOT NULL DEFAULT 0)',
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
          'CREATE TABLE goals ('
          'id TEXT PRIMARY KEY, title TEXT NOT NULL, saved_paise INTEGER NOT NULL, '
          'target_paise INTEGER NOT NULL, target_date TEXT, '
          'detail TEXT NOT NULL, icon TEXT NOT NULL)',
        );
        await db.execute(
          'CREATE TABLE budgets ('
          'id TEXT PRIMARY KEY, title TEXT NOT NULL, limit_paise INTEGER NOT NULL, '
          'period_months INTEGER NOT NULL, category TEXT)',
        );
        await db.execute(
          'CREATE TABLE planner_items ('
          'id TEXT PRIMARY KEY, type TEXT NOT NULL, title TEXT NOT NULL, '
          'amount INTEGER NOT NULL, date TEXT, note TEXT NOT NULL, '
          'account TEXT NOT NULL, interval INTEGER NOT NULL, '
          'anchor_day INTEGER NOT NULL, done INTEGER NOT NULL, '
          'auto_post INTEGER NOT NULL, basis INTEGER NOT NULL, '
          'attachment TEXT, record_id TEXT, cycle_start TEXT, '
          "destination_account TEXT NOT NULL DEFAULT '')",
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
      },
    );
    return LocalDatabase._(db);
  }

  Future<bool> hasData() async {
    final rows = await _db.rawQuery('SELECT COUNT(*) AS c FROM accounts');
    final meta = await _db.rawQuery('SELECT COUNT(*) AS c FROM app_meta');
    return (Sqflite.firstIntValue(rows) ?? 0) > 0 ||
        (Sqflite.firstIntValue(meta) ?? 0) > 0;
  }

  Future<AppController> loadBook(String name) async {
    final repo = DemoRepository.empty();
    final app = AppController(repo: repo, profileName: name, local: true);
    if (!await hasData()) {
      repo.addAccount(
        const LedgerAccount(
          id: 'cash',
          name: 'Cash',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'cash',
        ),
      );
      return app;
    }

    final metaRows = await _db.query('app_meta');
    final meta = {
      for (final r in metaRows) r['key'] as String: r['value'] as String,
    };
    app.showBalance = meta['visible'] != 'false';
    app.lockEnabled = meta['lock'] == 'true';
    app.autoSms = meta['autoSms'] == 'true';
    if (meta['hidden'] != null) {
      app.hiddenSections = Set<String>.from(
        jsonDecode(meta['hidden']!) as List,
      );
    }

    for (final a in await _db.query('accounts')) {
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
        ),
      );
    }

    final postingRows = await _db.query('postings');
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

    for (final t in await _db.query('transactions')) {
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

    for (final g in await _db.query('goals')) {
      repo.addGoal(
        Goal(
          id: g['id'] as String,
          workspaceId: 'me',
          title: g['title'] as String,
          savedPaise: (g['saved_paise'] as num).toInt(),
          targetPaise: (g['target_paise'] as num).toInt(),
          targetDate: DateTime.tryParse((g['target_date'] ?? '') as String),
          detail: g['detail'] as String,
          icon: g['icon'] as String,
        ),
      );
    }

    for (final b in await _db.query('budgets')) {
      app.saveBudget(
        Budget(
          id: b['id'] as String,
          workspaceId: 'me',
          title: b['title'] as String,
          limitPaise: (b['limit_paise'] as num).toInt(),
          periodMonths: (b['period_months'] as num).toInt(),
          category: b['category'] as String?,
        ),
      );
    }

    for (final i in await _db.query('planner_items')) {
      app.saveItem(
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
          interval: (i['interval'] as num).toInt(),
          anchorDay: (i['anchor_day'] as num).toInt(),
          done: (i['done'] as num).toInt() == 1,
          autoPost: (i['auto_post'] as num).toInt() == 1,
          basis: (i['basis'] as num).toInt(),
          attachment: i['attachment'] as String?,
          recordId: i['record_id'] as String?,
          cycleStart: DateTime.tryParse((i['cycle_start'] ?? '') as String),
        ),
      );
    }

    for (final d in await _db.query('debts')) {
      app.addDebt(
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
      );
    }

    for (final m in await _db.query('matched_imports')) {
      app.matchedImports[m['key'] as String] = m['transaction_id'] as String;
    }

    for (final h in await _db.query('audit_history', orderBy: 'id ASC')) {
      app.history.add(
        Map<String, dynamic>.from(jsonDecode(h['payload'] as String) as Map),
      );
    }

    return app;
  }

  Future<void> saveBook(AppController app) async {
    await _db.transaction((txn) async {
      final batch = txn.batch();
      for (final table in const [
        'app_meta',
        'postings',
        'transactions',
        'accounts',
        'goals',
        'budgets',
        'planner_items',
        'debts',
        'matched_imports',
        'audit_history',
      ]) {
        batch.delete(table);
      }

      batch.insert('app_meta', {
        'key': 'visible',
        'value': app.showBalance.toString(),
      });
      batch.insert('app_meta', {
        'key': 'lock',
        'value': app.lockEnabled.toString(),
      });
      batch.insert('app_meta', {
        'key': 'autoSms',
        'value': app.autoSms.toString(),
      });
      batch.insert('app_meta', {
        'key': 'hidden',
        'value': jsonEncode(app.hiddenSections.toList()),
      });

      for (final a in app.repo.accountsFor('me')) {
        batch.insert('accounts', {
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
        });
      }

      for (final t in app.repo.transactionsFor('me')) {
        batch.insert('transactions', {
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
          batch.insert('postings', {
            'transaction_id': t.id,
            'account_id': posting.accountId,
            'amount_paise': posting.amountPaise,
          });
        }
      }

      for (final g in app.repo.goalsFor('me')) {
        batch.insert('goals', {
          'id': g.id,
          'title': g.title,
          'saved_paise': g.savedPaise,
          'target_paise': g.targetPaise,
          'target_date': g.targetDate?.toIso8601String(),
          'detail': g.detail,
          'icon': g.icon,
        });
      }

      for (final b in app.budgetsFor('me')) {
        batch.insert('budgets', {
          'id': b.id,
          'title': b.title,
          'limit_paise': b.limitPaise,
          'period_months': b.periodMonths,
          'category': b.category,
        });
      }

      for (final i in app.itemsFor('me')) {
        batch.insert('planner_items', {
          'id': i.id,
          'type': i.type.name,
          'title': i.title,
          'amount': i.amount,
          'date': i.date?.toIso8601String(),
          'note': i.note,
          'account': i.account,
          'destination_account': i.destinationAccount,
          'interval': i.interval,
          'anchor_day': i.anchorDay,
          'done': i.done ? 1 : 0,
          'auto_post': i.autoPost ? 1 : 0,
          'basis': i.basis,
          'attachment': i.attachment,
          'record_id': i.recordId,
          'cycle_start': i.cycleStart?.toIso8601String(),
        });
      }

      for (final d in app.debtsFor('me')) {
        batch.insert('debts', {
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
        });
      }

      for (final entry in app.matchedImports.entries) {
        batch.insert('matched_imports', {
          'key': entry.key,
          'transaction_id': entry.value,
        });
      }

      for (final h in app.history.where((e) => e['workspace'] == 'me')) {
        batch.insert('audit_history', {'payload': jsonEncode(h)});
      }

      await batch.commit(noResult: true);
    });
  }

  Future<void> close() => _db.close();
}
