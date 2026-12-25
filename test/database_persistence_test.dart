import 'dart:convert';

import 'package:finance_app/data/together_lists_wire.dart';
import 'package:finance_app/application/together_repository.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/application/earlier_copies.dart';
import 'package:finance_app/data/device_copies.dart';
import 'package:finance_app/data/exact_book.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/device_book_store.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/local_db.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/gold_investment.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/money.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/domain/payment_capture.dart';
import 'package:finance_app/domain/payment_capture_rules.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/record_tags.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/term_deposit.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'fake_cloud.dart';
import 'full_book.dart';

class _InMemoryBatch implements Batch {
  _InMemoryBatch(this._tables);
  final Map<String, List<Map<String, Object?>>> _tables;
  final List<void Function()> _ops = [];
  int deleteOps = 0;

  @override
  void delete(String table, {String? where, List<Object?>? whereArgs}) {
    deleteOps++;
    final rows = _tables[table] ??= [];
    _ops.add(() {
      switch (where) {
        case null:
          rows.clear();
        case 'id = ?' || 'transaction_id = ?':
          final column = where.split(' ').first;
          rows.removeWhere((row) => row[column] == whereArgs!.single);
        case final w when w.contains('LIMIT ?'):
          rows.removeRange(0, whereArgs!.single! as int);
        default:
          throw UnsupportedError(where);
      }
    });
  }

  @override
  void insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) {
    _ops.add(
      () => (_tables[table] ??= []).add(Map<String, Object?>.from(values)),
    );
  }

  @override
  Future<List<Object?>> commit({
    bool? exclusive,
    bool? noResult,
    bool? continueOnError,
  }) async {
    for (final op in _ops) {
      op();
    }
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryExecutor implements DatabaseExecutor {
  _InMemoryExecutor(this._db);
  final _InMemoryDatabase _db;

  @override
  Batch batch() => _db._newBatch();

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) => _db.insert(table, values);

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) =>
      _db.delete(table, where: where, whereArgs: whereArgs);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    _db.queryCalls++;
    return List<Map<String, Object?>>.from(_db.tables[table] ?? const []);
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    _db.queryCalls++;
    return const [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryDatabase implements Database {
  final Map<String, List<Map<String, Object?>>> tables = {
    'app_meta': [],
    'accounts': [],
    'transactions': [],
    'postings': [],
    'goals': [],
    'budgets': [],
    'planner_items': [],
    'debts': [],
    'matched_imports': [],
    'audit_history': [],
    'payment_captures': [],
    'payee_rules': [],
    'capture_texts': [],
    'lists': [],
    'list_items': [],
    'sync_meta': [],
    'sync_points': [],
    'book_copies': [],
  };
  int _ids = 0;
  int transactionCalls = 0;
  int queryCalls = 0;
  int closedCalls = 0;

  Batch _newBatch() => _InMemoryBatch(tables);

  /// Supports the single-column `col = ?` and `col < ?` filters that
  /// LocalDatabase uses outside the book snapshot.
  bool Function(Map<String, Object?>) _filter(
    String? where,
    List<Object?>? args,
  ) {
    if (where == null) return (_) => true;
    if (where == "key = 'install'") return (row) => row['key'] == 'install';
    if (where.startsWith('mark != ?')) {
      final newest = {
        for (final r in tables['sync_points']!.reversed.take(6)) r['id'],
      };
      return (row) =>
          row['mark'] != args!.single && !newest.contains(row['id']);
    }
    final m = RegExp(r'^(\w+) ([=<]) \?$').firstMatch(where)!;
    final column = m.group(1)!, value = args!.single;
    return m.group(2) == '='
        ? (row) => row[column] == value
        : (row) => (row[column] as String).compareTo(value as String) < 0;
  }

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    final rows = tables[table] ??= [];
    rows.add({'id': ++_ids, ...values});
    return rows.length;
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    queryCalls++;
    final keep = _filter(where, whereArgs);
    final rows = [...?tables[table]?.where(keep)];
    return orderBy == 'id DESC' ? rows.reversed.toList() : rows;
  }

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    final rows = tables[table] ??= [];
    final before = rows.length;
    rows.removeWhere(_filter(where, whereArgs));
    return before - rows.length;
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    transactionCalls++;
    return action(_InMemoryTransaction(this));
  }

  @override
  Future<T> readTransaction<T>(Future<T> Function(Transaction txn) action) =>
      transaction(action);

  @override
  Future<void> close() async {
    closedCalls++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _InMemoryTransaction extends _InMemoryExecutor implements Transaction {
  _InMemoryTransaction(super.db);
}

LedgerTransaction _spend(
  String id,
  int paise, {
  String? refundOf,
  List<String> labels = const [],
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: DateTime(2026, 12, 5),
  kind: TransactionKind.expense,
  category: 'Food',
  accountLabel: 'HDFC Bank',
  refundOf: refundOf,
  labels: labels,
  postings: [Posting('bank', -paise), Posting('expense', paise)],
);

void main() {
  setUp(() => kUseGoogleFonts = false);

  test(
    'open balance checks persist on the device but stay out of backups',
    () async {
      final db = LocalDatabase.withDatabase(_InMemoryDatabase());
      final app = decodeBook(null, 'Fixture');
      final cash = app.accounts.single;
      final before = exactBook(app);
      expect(
        app.saveBalanceCheck(cash, expectedBalance: 0, targetPaise: 130000),
        isTrue,
      );
      expect(exactBook(app), before);
      await db.saveBook(app);
      final restored = (await db.loadBookWithStatus('Fixture')).app;
      expect(restored.openBalanceGap?.id, cash.id);
      final date = DateTime.now();
      restored.addTransaction(
        LedgerTransaction(
          id: 'missing-deposit',
          workspaceId: 'me',
          title: 'Recorded deposit',
          date: date,
          kind: TransactionKind.income,
          postings: const [Posting('cash', 130000), Posting('income', -130000)],
        ),
      );
      expect(restored.openBalanceGap, isNull);
    },
  );

  test(
    'SQLite retains the gold pledge and its payment ledger together',
    () async {
      final db = LocalDatabase.withDatabase(_InMemoryDatabase());
      final app = decodeBook(null, 'Fixture');
      final day = DateTime(2025, 1, 15);
      final loan = GoldLoan(
        id: 'test-pledge',
        borrower: 'Fixture',
        lender: 'Bank',
        opening: 10000,
        unpaid: 100,
        terms: [PledgeTerms(day, 0, day, day)],
      );
      expect(app.createGoldLoan(loan), isTrue);
      expect(
        app.payGoldLoan(
          loan,
          from: 'cash',
          payer: 'Fixture',
          date: day,
          amount: 1100,
          interest: 100,
        ),
        isTrue,
      );
      await db.saveBook(app);
      final restored = (await db.loadBookWithStatus('Fixture')).app;
      expect(restored.goldLoans.single.balance(day), (
        principal: 9000,
        interest: 0,
      ));
      expect(restored.transactions.length, 2);
    },
  );

  test('SQLite book retains goal transfer links and deposit terms', () async {
    final db = LocalDatabase.withDatabase(_InMemoryDatabase());
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final due = DateTime(2025, 3, 1);
    app.addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'rd',
        name: 'RD',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'rd',
      ),
      depositTerms: DepositTerms(maturity: due, annualRateBasisPoints: 725),
    );
    app.addGoal(
      const Goal(
        id: 'goal',
        workspaceId: 'me',
        title: 'Laptop',
        savedPaise: 0,
        targetPaise: 5000,
        detail: '',
      ),
    );
    final plan = PlannerItem(
      id: 'plan',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Deposit',
      date: due,
      amount: 5000,
      account: 'bank',
      destinationAccount: 'rd',
    );
    app.saveItem(plan, goalId: 'goal');
    expect(app.recordPlan(plan), isTrue);
    await db.saveBook(app);

    final restored = (await db.loadBookWithStatus('Fixture')).app;
    addTearDown(restored.dispose);
    expect(restored.goals.single.savedPaise, 5000);
    expect(restored.goals.single.reachedDate, due);
    expect(restored.goalContributions(restored.goals.single), hasLength(1));
    expect(restored.goalForPlan(restored.items.single), 'goal');
    final restoredDeposit = restored.accounts.singleWhere((a) => a.id == 'rd');
    expect(restoredDeposit.termDepositType, TermDepositType.recurring);
    expect(restored.accountMaturity(restoredDeposit), due);
    expect(restored.depositAnnualRate(restoredDeposit), 725);
  });

  test(
    'SQLite retains offline gold plan details without a deposit payout date',
    () async {
      final db = LocalDatabase.withDatabase(_InMemoryDatabase());
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      final plan = LedgerAccount(
        id: 'store',
        name: 'Store savings',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: GoldInvestmentType.offlinePlan.icon,
        openingPaise: 50000,
      );
      app.addAccount(plan);
      app.editAccount(
        plan,
        plan.name,
        plan.openingPaise,
        offlineGoldPlan: OfflineGoldPlanDetails(
          jeweller: '  GRT Jewellers  ',
          scheme: 'Gold Tree',
          planType: 'Monthly Value Plan',
          reference: 'PL-713',
          maturity: DateTime(2025, 9, 3),
        ),
      );
      await db.saveBook(app);
      final restored = (await db.loadBookWithStatus('Fixture')).app;
      addTearDown(restored.dispose);
      final account = restored.accounts.singleWhere((a) => a.id == plan.id);
      final details = restored.offlineGoldPlanDetails(account)!;
      expect(account.goldInvestmentType, GoldInvestmentType.offlinePlan);
      expect(account.openingPaise, 50000);
      expect(details.jeweller, 'GRT Jewellers');
      expect(details.scheme, 'Gold Tree');
      expect(details.planType, 'Monthly Value Plan');
      expect(details.reference, 'PL-713');
      expect(details.maturity, DateTime(2025, 9, 3));
      expect(restored.accountMaturity(account), isNull);
      expect(restored.isMatured(account), isFalse);
    },
  );

  test('LocalDatabase persists and retrieves all book slices in one read snapshot', () async {
    final memDb = _InMemoryDatabase();
    final localDb = LocalDatabase.withDatabase(memDb);

    final initial = await localDb.loadBookWithStatus('Balli');
    expect(initial.wasEmpty, isTrue);
    // Empty startup checks only app_meta + accounts inside a single transaction.
    expect(memDb.transactionCalls, 1);
    expect(memDb.queryCalls, 2);

    final app = initial.app;
    app.toggleBalance();
    app.setLock(true);
    app.setHidden('Net worth', true);
    app.setHomeOrder(const ['Loans', 'Accounts']);
    app.addAccount(
      const LedgerAccount(
        id: 'card-1',
        name: 'Sapphire',
        kind: AccountKind.liability,
        ownerId: 'me',
        openingPaise: -150000,
        icon: 'card',
        colorValue: 0xff224466,
        cardDetails: CardDetails(limitPaise: 10000000, billingDay: 15),
      ),
    );
    app.addTransaction(
      LedgerTransaction(
        id: 'tx-fx',
        workspaceId: 'me',
        title: 'App Store',
        date: DateTime(2026, 11, 20),
        kind: TransactionKind.expense,
        category: 'Apps',
        accountLabel: 'Sapphire',
        status: RecordStatus.verified,
        labels: const ['work'],
        foreignAmount: const ForeignAmount(ForeignCurrency.usd, 999),
        postings: const [Posting('card-1', -84000), Posting('expense', 84000)],
      ),
    );
    app.addGoal(
      Goal(
        id: 'g-home',
        workspaceId: 'me',
        title: 'Laptop',
        savedPaise: 50000,
        targetPaise: 1200000,
        targetDate: DateTime(2027, 5, 1),
        detail: 'M4',
        icon: 'laptop',
      ),
    );
    app.saveBudget(
      const Budget(
        id: 'b-food',
        workspaceId: 'me',
        title: 'Dining',
        limitPaise: 500000,
        periodMonths: 1,
        category: 'Dining out',
      ),
    );
    app.saveItem(
      const PlannerItem(
        id: 'tpl-sip',
        workspace: 'me',
        type: PlanType.template,
        title: 'Monthly SIP',
        amount: 250000,
        account: 'cash',
        destinationAccount: 'card-1',
      ),
    );
    app.addDebt(
      Debt(
        id: 'd-1',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Arun',
        amountPaise: 300000,
        date: DateTime(2026, 11, 10),
        note: 'Dinner split',
      ),
    );

    app.saveItem(
      PlannerItem(
        id: 'recharge',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Recharge',
        amount: 29900,
        account: 'cash',
        date: DateTime(2026, 12, 1),
        payment: const PlannedPayment(
          preset: PaymentPreset.mobile,
          everyDays: 84,
          paymentsLeft: 4,
        ),
      ),
    );
    app.saveTag(
      const RecordTag(kind: TagKind.expense, name: 'Badminton', color: 'teal'),
    );
    final written = await localDb.saveBook(app);
    expect(written, isNotEmpty);

    // Reload cleanly into a brand-new LocalDatabase wrapper and AppController.
    final readerDb = LocalDatabase.withDatabase(memDb);
    memDb.transactionCalls = 0;
    memDb.queryCalls = 0;
    final restored = await readerDb.loadBookWithStatus('there');
    expect(restored.wasEmpty, isFalse);
    expect(memDb.transactionCalls, 1);

    final loadedApp = restored.app;
    final recharge = loadedApp.items.singleWhere(
      (item) => item.id == 'recharge',
    );
    expect(recharge.payment.preset, PaymentPreset.mobile);
    expect(recharge.payment.everyDays, 84);
    expect(recharge.payment.paymentsLeft, 4);
    expect(loadedApp.profileName, 'Balli');
    expect(loadedApp.showBalance, isFalse);
    expect(loadedApp.lockEnabled, isTrue);
    expect(loadedApp.hiddenSections, contains('Net worth'));
    expect(loadedApp.homeOrder, ['Loans', 'Accounts']);
    expect(loadedApp.tags.category('badminton')?.color, 'teal');
    expect(
      loadedApp.ledger
          .accountsFor('me')
          .any(
            (a) =>
                a.id == 'card-1' &&
                a.cardDetails?.limitPaise == 10000000 &&
                a.colorValue == 0xff224466,
          ),
      isTrue,
    );
    final loadedTx = loadedApp.ledger
        .transactionsFor('me')
        .firstWhere((t) => t.id == 'tx-fx');
    expect(loadedTx.foreignAmount?.currency, ForeignCurrency.usd);
    expect(loadedTx.foreignAmount?.minorUnits, 999);
    expect(loadedTx.labels, ['work']);
    expect(loadedApp.budgetsFor('me').single.title, 'Dining');
    expect(
      loadedApp
          .itemsFor('me')
          .singleWhere((i) => i.id == 'tpl-sip')
          .destinationAccount,
      'card-1',
    );
    expect(loadedApp.debtsFor('me').single.person, 'Arun');
  });

  test(
    'dirty-slice saveBook skips unchanged tables and no-op writes',
    () async {
      final memDb = _InMemoryDatabase();
      final localDb = LocalDatabase.withDatabase(memDb);
      final app = (await localDb.loadBookWithStatus('Ananya')).app;
      await localDb.saveBook(app);

      final txBeforeNoOp = memDb.transactionCalls;
      final noOp = await localDb.saveBook(app);
      expect(noOp, isEmpty);
      expect(memDb.transactionCalls, txBeforeNoOp);

      // Toggling showBalance writes ONLY app_meta.
      app.toggleBalance();
      final dirtyMeta = await localDb.saveBook(app);
      expect(dirtyMeta, ['app_meta']);

      // UI-only notifications do not bump durableRevision.
      final revBefore = app.durableRevision;
      app.setWorkspace('me');
      app.setSmsReview(false, [
        StatementLine('sms-1', DateTime(2026, 11, 28), 'Alert', -5000),
      ]);
      expect(app.durableRevision, revBefore);
    },
  );

  test('a save writes only the records that changed', () async {
    final memDb = _InMemoryDatabase();
    final localDb = LocalDatabase.withDatabase(memDb);
    final app = (await localDb.loadBookWithStatus('Owner')).app;
    addTearDown(app.dispose);
    LedgerTransaction record(String id, int paise) => LedgerTransaction(
      id: id,
      workspaceId: 'me',
      title: id,
      date: DateTime(2026, 12, 1),
      kind: TransactionKind.expense,
      category: 'Fuel',
      postings: [Posting('cash', -paise), Posting('expense', paise)],
    );
    for (var i = 0; i < 6; i++) {
      app.addTransaction(record('r$i', 100 + i));
    }
    await localDb.saveBook(app);
    final before = {for (final row in memDb.tables['transactions']!) row};

    LedgerTransaction find(String id) =>
        app.transactions.singleWhere((t) => t.id == id);
    app.revise(find('r1'), find('r1').revised(amount: 900));
    app.revise(find('r2'), null);
    app.addTransaction(record('new', 50));
    expect(await localDb.saveBook(app), [
      'transactions',
      'postings',
      'audit_history',
    ]);

    final rows = memDb.tables['transactions']!;
    expect(
      {for (final row in rows) row['id']},
      {'r0', 'r1', 'r3', 'r4', 'r5', 'new'},
    );
    expect(rows.where(before.contains), hasLength(4), reason: 'left alone');
    expect(memDb.tables['postings'], hasLength(12));
    expect(memDb.tables['audit_history'], hasLength(app.history.length));

    // The same records in new objects, as after a cloud merge.
    showExactBook(app, exactBook(app));
    expect(await localDb.saveBook(app), isNot(contains('transactions')));

    final back = (await LocalDatabase.withDatabase(
      memDb,
    ).loadBookWithStatus('Owner')).app;
    addTearDown(back.dispose);
    expect(sameExactBook(exactBook(back), exactBook(app)), isTrue);
  });

  test(
    'changes that touch a split and a debt are saved with the rest',
    () async {
      final memDb = _InMemoryDatabase();
      final localDb = LocalDatabase.withDatabase(memDb);
      final app = (await localDb.loadBookWithStatus('Owner')).app;
      addTearDown(app.dispose);
      Future<void> saveAndCompare() async {
        await localDb.saveBook(app);
        final back = (await LocalDatabase.withDatabase(
          memDb,
        ).loadBookWithStatus('Owner')).app;
        addTearDown(back.dispose);
        expect(sameExactBook(exactBook(back), exactBook(app)), isTrue);
      }

      for (final id in ['hotel', 'taxi', 'tea']) {
        app.addTransaction(_spend(id, 40000));
      }
      final list = app.createSplitList(
        name: 'Trip',
        visibility: ListVisibility.private,
      );
      final me = app.membersForList(list.id).single;
      app.addSplitEntry(
        listId: list.id,
        title: 'Hotel',
        date: DateTime(2026, 12, 5),
        payerMemberId: me.id,
        originalMinor: 40000,
        participants: [me],
        linkedTransactionId: 'hotel',
      );
      await saveAndCompare();

      // A new amount changes the split too.
      LedgerTransaction find(String id) =>
          app.transactions.singleWhere((x) => x.id == id);
      app.revise(find('hotel'), find('hotel').revised(amount: 50000));
      expect(app.entriesForList(list.id).single.amountPaise, 50000);
      await saveAndCompare();

      // Another phone removed a record and this one added one.
      final base = exactBook(app);
      final other = (await LocalDatabase.withDatabase(
        memDb,
      ).loadBookWithStatus('Owner')).app;
      addTearDown(other.dispose);
      other.revise(other.transactions.singleWhere((x) => x.id == 'tea'), null);
      app.addTransaction(_spend('dinner', 9000));
      final merged = mergeExactBooks(
        base: base,
        mine: exactBook(app),
        theirs: exactBook(other),
        profileName: 'Owner',
      );
      showExactBook(app, merged.book);
      expect(
        {for (final x in app.transactions) x.id},
        {'hotel', 'taxi', 'dinner'},
      );
      await saveAndCompare();
      expect(memDb.tables['transactions'], hasLength(3));
      expect(memDb.tables['postings'], hasLength(6));
    },
  );

  test('history drops its oldest rows without writing the rest', () async {
    final memDb = _InMemoryDatabase();
    final localDb = LocalDatabase.withDatabase(memDb);
    final app = (await localDb.loadBookWithStatus('Owner')).app;
    addTearDown(app.dispose);
    Map<String, dynamic> event(int i) => {'workspace': 'me', 'id': '$i'};
    app.history.addAll([for (var i = 0; i < 5; i++) event(i)]);
    await localDb.saveBook(app);
    final kept = memDb.tables['audit_history']!.sublist(2);

    app.history
      ..removeRange(0, 2)
      ..addAll([event(5), event(6)]);
    expect(await localDb.saveBook(app), ['audit_history']);
    final rows = memDb.tables['audit_history']!;
    expect(
      [
        for (final row in rows)
          (jsonDecode(row['payload']! as String) as Map)['id'],
      ],
      ['2', '3', '4', '5', '6'],
    );
    expect(rows.take(3), kept);
    expect(await localDb.saveBook(app), isEmpty);
  });

  test('a record that cannot be read is cleared by the next save', () async {
    final memDb = _InMemoryDatabase();
    final localDb = LocalDatabase.withDatabase(memDb);
    final app = (await localDb.loadBookWithStatus('Owner')).app;
    addTearDown(app.dispose);
    app.addTransaction(
      LedgerTransaction(
        id: 'whole',
        workspaceId: 'me',
        title: 'Whole',
        date: DateTime(2026, 12, 1),
        kind: TransactionKind.expense,
        postings: const [Posting('cash', -100), Posting('expense', 100)],
      ),
    );
    await localDb.saveBook(app);
    memDb.tables['transactions']!.add({
      ...memDb.tables['transactions']!.single,
      'id': 'broken',
    });

    final reopened = LocalDatabase.withDatabase(memDb);
    final back = (await reopened.loadBookWithStatus('Owner')).app;
    addTearDown(back.dispose);
    await reopened.saveBook(back);
    expect(memDb.tables['transactions']!.single['id'], 'whole');
  });

  test('a new phone waits for the cloud copy across restarts', () async {
    final memDb = _InMemoryDatabase();
    FlutterSecureStorage.setMockInitialValues({});
    final other = decodeBook(null, 'Owner')
      ..addAccount(
        LedgerAccount(
          id: 'bank',
          name: 'Savings',
          kind: AccountKind.asset,
          ownerId: 'me',
        ),
      );
    addTearDown(other.dispose);
    final cloud = FakeCloud()
      ..book = exactBook(other)
      ..state = const CloudState(mark: 'other:1', seen: {'other': 1})
      ..offline = true;
    final store = DeviceBookStore(
      openDb: (_) async => LocalDatabase.withDatabase(memDb),
      cloudCopy: (book) => FakeCloudCopy(cloud, book),
    );

    final first = await store.open(owner: 'signed-in', name: 'Owner');
    addTearDown(first.controller.dispose);
    expect(first.controller.cloudBackup!.status, BackupStatus.failed);

    cloud.offline = false;
    final second = await store.open(owner: 'signed-in', name: 'Owner');
    final app = second.controller;
    addTearDown(app.dispose);
    var saved = app.durableRevision;
    app.addListener(() {
      if (app.durableRevision == saved) return;
      saved = app.durableRevision;
      second.save(app);
    });
    await app.cloudBackup!.sync();
    await pumpEventQueue(times: 80);
    expect(
      app.ledger.accountsFor('me').map((a) => a.name),
      contains('Savings'),
    );
    expect(app.cloudBackup!.status, BackupStatus.saved);
    expect(cloud.book, contains('"Savings"'));
    expect(
      memDb.tables['accounts']!.map((a) => a['name']),
      contains('Savings'),
    );
    // The next open knows this copy already.
    expect(memDb.tables['sync_points'], isNotEmpty);
    final fetches = cloud.fetches;
    final third = await store.open(owner: 'signed-in', name: 'Owner');
    addTearDown(third.controller.dispose);
    await third.controller.cloudBackup!.sync();
    await pumpEventQueue(times: 80);
    expect(third.controller.cloudBackup!.status, BackupStatus.saved);
    expect(cloud.fetches, fetches);
  });

  test('records from before signing in reach the account cloud copy', () async {
    final old = LocalDatabase.withDatabase(_InMemoryDatabase());
    final oldBook = fullBook();
    addTearDown(oldBook.dispose);
    await old.saveBook(oldBook);
    FlutterSecureStorage.setMockInitialValues({});
    final cloud = FakeCloud();
    final memDb = _InMemoryDatabase();
    final store = DeviceBookStore(
      openDb: (_) async => LocalDatabase.withDatabase(memDb),
      openWithoutAccount: () async => old,
      cloudCopy: (book) => FakeCloudCopy(cloud, book),
    );
    expect(await store.hasRecordsWithoutAccount(), isTrue);

    final open = await store.open(owner: 'signed-in', name: 'Owner');
    final app = open.controller;
    addTearDown(app.dispose);
    await app.transfer!.beforeSignIn!.add();
    await open.save(app);
    await pumpEventQueue(times: 80);

    expect(sameExactBook(cloud.book!, exactBook(oldBook)), isTrue);
    expect(await store.hasRecordsWithoutAccount(), isFalse);
    final next = await store.open(owner: 'signed-in', name: 'Owner');
    addTearDown(next.controller.dispose);
    expect(next.controller.transfer!.beforeSignIn, isNull);
    expect(sameExactBook(exactBook(next.controller), cloud.book!), isTrue);
  });

  test('an unopenable database never shows an empty account', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = DeviceBookStore(
      openDb: (_) async => throw StateError('newer database'),
    );
    await expectLater(
      store.open(owner: 'signed-in', name: 'Owner'),
      throwsStateError,
    );
  });

  test('a new phone that restores at once keeps its sync point', () async {
    final memDb = _InMemoryDatabase();
    FlutterSecureStorage.setMockInitialValues({});
    final other = fullBook();
    addTearDown(other.dispose);
    final cloud = FakeCloud()
      ..book = exactBook(other)
      ..state = const CloudState(mark: 'other:1', seen: {'other': 1});
    final store = DeviceBookStore(
      openDb: (_) async => LocalDatabase.withDatabase(memDb),
      cloudCopy: (book) => FakeCloudCopy(cloud, book),
    );
    final opened = await store.open(owner: 'signed-in', name: 'Owner');
    addTearDown(opened.controller.dispose);
    await opened.controller.cloudBackup!.sync();
    await pumpEventQueue(times: 80);
    expect(
      sameExactBook(exactBook(opened.controller), exactBook(other)),
      isTrue,
    );
    expect(
      memDb.tables['sync_points']!.map((p) => p['mark']),
      contains('other:1'),
    );
    expect(opened.controller.cloudBackup!.status, BackupStatus.saved);
  });

  group('sync notes in SQLite', () {
    test('the install keeps one id', () async {
      final db = LocalDatabase.withDatabase(_InMemoryDatabase());
      final id = await db.installId();
      expect(id, hasLength(16));
      expect(await db.installId(), id);
    });

    test('the newest six points and the shared one are kept', () async {
      final db = LocalDatabase.withDatabase(_InMemoryDatabase());
      for (var i = 1; i <= 9; i++) {
        await db.addSyncPoint(
          mark: 'a:$i',
          seen: '{}',
          book: 'book $i',
          keep: 'a:1',
        );
      }
      final points = await db.syncPoints();
      expect(points.map((p) => p.mark), [
        for (var i = 9; i > 3; i--) 'a:$i',
        'a:1',
      ]);
      expect(points.last.book, 'book 1');
    });
  });

  group('earlier copies', () {
    late LocalDatabase db;
    late AppController app;
    late DateTime now;
    late DeviceCopies copies;

    setUp(() {
      db = LocalDatabase.withDatabase(_InMemoryDatabase());
      app = fullBook();
      now = DateTime(2026, 1, 1, 9);
      copies = DeviceCopies(db, app, now: () => now);
    });
    tearDown(() => app.dispose());

    void addAccount(String name) => app.addAccount(
      LedgerAccount(
        id: name,
        name: name,
        kind: AccountKind.asset,
        ownerId: 'me',
      ),
    );

    test('one a day is kept, and a blank book never', () async {
      await copies.keep(exactBook(app), CopyReason.daily);
      addAccount('Second');
      await copies.keep(exactBook(app), CopyReason.daily);
      expect(await copies.list(), hasLength(1));
      now = now.add(const Duration(days: 1));
      await copies.keep(exactBook(app), CopyReason.daily);
      expect(await copies.list(), hasLength(2));

      final empty = decodeBook(null, 'Owner');
      addTearDown(empty.dispose);
      final blank = DeviceCopies(
        LocalDatabase.withDatabase(_InMemoryDatabase()),
        empty,
      );
      await blank.keep(exactBook(empty), CopyReason.daily);
      expect(await blank.list(), isEmpty);
    });

    test('copies older than a month are removed', () async {
      for (var i = 0; i < 45; i++) {
        addAccount('Account $i');
        await copies.keep(exactBook(app), CopyReason.daily);
        now = now.add(const Duration(days: 1));
      }
      final kept = await copies.list();
      expect(kept, hasLength(31));
      expect(kept.first.at.isAfter(kept.last.at), isTrue);
    });

    test('going back can be undone', () async {
      final before = exactBook(app);
      await copies.keep(before, CopyReason.daily);
      addAccount('Later');
      final after = exactBook(app);
      expect(await copies.bringBack((await copies.list()).last.id), isTrue);
      expect(sameExactBook(exactBook(app), before), isTrue);
      final undo = (await copies.list()).first;
      expect(undo.reason, CopyReason.restore);
      expect(await copies.bringBack(undo.id), isTrue);
      expect(sameExactBook(exactBook(app), after), isTrue);
    });
  });

  testWidgets(
    'DeviceSession migrates legacy secure storage into DB and clears secure storage',
    (tester) async {
      final memDb = _InMemoryDatabase();
      final legacyBook = AppController(
        repo: InMemoryLedger()
          ..addAccount(
            const LedgerAccount(
              id: 'bank-1',
              name: 'HDFC',
              kind: AccountKind.asset,
              ownerId: 'me',
              openingPaise: 900000,
            ),
          ),
        profileName: 'MigratedUser',
        local: true,
      );
      FlutterSecureStorage.setMockInitialValues({
        'kanakupulla.private.v1.offline': encodeBook(legacyBook),
        'kanakupulla.private.v1.offline.autoSms': 'yes',
      });
      legacyBook.dispose();

      late AppController sessionBook;
      await tester.pumpWidget(
        DeviceSession(
          services: const PlatformDeviceServices(),
          openBook: () => DeviceBookStore(
            openDb: (_) async => LocalDatabase.withDatabase(memDb),
          ).open(owner: 'offline', name: 'MigratedUser'),
          builder: (controller) {
            sessionBook = controller;
            return MaterialApp(
              home: Scaffold(body: Text(controller.profileName)),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(sessionBook.autoSms, isTrue);
      expect(
        sessionBook.ledger.accountsFor('me').any((a) => a.name == 'HDFC'),
        isTrue,
      );
      // All data migrated into SQLite DB and removed from FlutterSecureStorage.
      expect(memDb.tables['accounts'], isNotEmpty);
      expect(
        await const FlutterSecureStorage().read(
          key: 'kanakupulla.private.v1.offline',
        ),
        isNull,
      );
    },
  );

  group('payment captures (KANA-19)', () {
    final paidAt = DateTime(2026, 12, 5, 10, 22);

    ParsedMoneyMessage hdfcDebit() => parseMoneyMessage(
      source: CaptureSource.sms,
      sender: 'VM-HDFCBK',
      text:
          'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
          'On 05/12/26 Ref 434512345678',
      receivedAt: paidAt,
    )!;

    PayeeRule rule() => PayeeRule(
      payeeKey: 'saravana bhavan',
      category: 'Dining out',
      accountId: 'cash',
      timesConfirmed: 2,
      updatedAt: paidAt,
    );

    test('captures, app links and payee rules survive a reload', () async {
      final memDb = _InMemoryDatabase();
      final localDb = LocalDatabase.withDatabase(memDb);
      final app = (await localDb.loadBookWithStatus('Balli')).app;
      addTearDown(app.dispose);
      final capture = app.captureQueue
          .ingest(
            parseMoneyMessage(
              source: CaptureSource.notification,
              sender: 'com.google.android.apps.nbu.paisa.user',
              text: '₹250 paid to Saravana Bhavan',
              receivedAt: paidAt,
            )!,
          )
          .capture!;
      app.captureQueue.ingest(hdfcDebit());
      app.payeeRules['saravana bhavan'] = rule();
      app.captureQueue.record(capture.id, 'tx-1', accountId: 'cash');
      final written = await localDb.saveBook(app);
      expect(written, containsAll(['payment_captures', 'payee_rules']));
      final stored = memDb.tables['payment_captures']!.single;
      expect(stored['payload'] as String, isNot(contains('Sent Rs')));

      final restored = (await LocalDatabase.withDatabase(
        memDb,
      ).loadBookWithStatus('Balli')).app;
      addTearDown(restored.dispose);
      final back = restored.captureQueue[capture.id]!;
      expect(back.status, CaptureStatus.recorded);
      expect(back.transactionId, 'tx-1');
      expect(back.upiRef, '434512345678');
      expect(back.mergedFrom, containsAll(['sms', 'notification']));
      expect(restored.captureQueue.appLinkedAccounts, {
        'com.google.android.apps.nbu.paisa.user': 'cash',
      });
      expect(restored.payeeRules['saravana bhavan']!.toJson(), rule().toJson());
    });

    test('unsent Together list changes survive closing the app', () async {
      final memDb = _InMemoryDatabase();
      final app = (await LocalDatabase.withDatabase(
        memDb,
      ).loadBookWithStatus('Balli')).app;
      addTearDown(app.dispose);
      app.openTogetherSpace('space');
      app.onSyncTogetherLists = (_, _) async {};
      final list = app.createSplitList(
        name: 'Trip',
        visibility: ListVisibility.together,
      );
      final me = app.membersForList(list.id).single;
      app.addSplitEntry(
        listId: list.id,
        title: 'Hotel',
        date: paidAt,
        payerMemberId: me.id,
        originalMinor: 40000,
        participants: [me],
      );
      await app.sendTogetherLists();
      app.onSyncTogetherLists = (_, _) async => throw StateError('offline');
      app.addTransaction(_spend('taxi', 5000));
      app.addSplitEntry(
        listId: list.id,
        title: 'Taxi',
        date: paidAt,
        payerMemberId: me.id,
        originalMinor: 5000,
        participants: [me],
        linkedTransactionId: 'taxi',
      );
      await LocalDatabase.withDatabase(memDb).saveBook(app);
      expect(exactBook(app), isNot(contains('unsent')));

      final db = LocalDatabase.withDatabase(memDb);
      final back = (await db.loadBookWithStatus('Balli')).app;
      addTearDown(back.dispose);
      TogetherChanges? sent;
      Future<TogetherRows> rows(TogetherListsSnapshot lists) => togetherRows(
        lists,
        workspaceId: 'space',
        owner: 'u',
        uuidFor: (kind, id) async => '$kind-$id',
      );
      back.onSyncTogetherLists = (now, shared) async =>
          sent = togetherChanges(await rows(shared), await rows(now));
      back.openTogetherSpace('space');
      await back.sendTogetherLists();
      expect(sent!.added['list_entries']!.single['title'], 'Taxi');
      expect(sent!.added.keys, ['list_entries', 'list_entry_shares']);
      expect(sent!.removed, isEmpty);
      expect(sent!.changed.expand((c) => c.values.keys), ['updated_at']);

      await db.saveBook(back);
      final after = (await LocalDatabase.withDatabase(
        memDb,
      ).loadBookWithStatus('Balli')).app;
      addTearDown(after.dispose);
      expect(after.hasUnsentTogetherLists, isFalse);

      // Changed after opening the app, before Together is opened.
      final taxi = after.transactions.firstWhere((x) => x.id == 'taxi');
      after.revise(taxi, taxi.revised(amount: 6000));
      expect(after.hasUnsentTogetherLists, isTrue);
      await LocalDatabase.withDatabase(memDb).saveBook(after);
      final last = (await LocalDatabase.withDatabase(
        memDb,
      ).loadBookWithStatus('Balli')).app;
      addTearDown(last.dispose);
      last.onSyncTogetherLists = (now, shared) async =>
          sent = togetherChanges(await rows(shared), await rows(now));
      last.openTogetherSpace('space');
      await last.sendTogetherLists();
      final resized = sent!.changed.singleWhere(
        (c) => c.table == 'list_entries',
      );
      expect(resized.values['amount_paise'], 6000);
    });

    test('only the capture slice is written when a capture changes', () async {
      final localDb = LocalDatabase.withDatabase(_InMemoryDatabase());
      final app = (await localDb.loadBookWithStatus('Balli')).app;
      addTearDown(app.dispose);
      app.captureQueue.ingest(hdfcDebit());
      await localDb.saveBook(app);
      app.captureQueue.skip(app.captureQueue.captures.single.id);
      expect(await localDb.saveBook(app), ['payment_captures']);
      app.payeeRules['saravana bhavan'] = rule();
      expect(await localDb.saveBook(app), ['payee_rules']);
    });

    test('the book backup carries captures and rules', () {
      final app = decodeBook(null, 'Balli');
      addTearDown(app.dispose);
      app.captureQueue.ingest(hdfcDebit());
      app.payeeRules['saravana bhavan'] = rule();
      final raw = encodeBook(app);
      expect(raw, isNot(contains('Sent Rs.250.00')));
      final back = decodeBook(raw, 'Balli');
      addTearDown(back.dispose);
      expect(back.captureQueue.captures.single.amountPaise, 25000);
      expect(back.payeeRules.keys, ['saravana bhavan']);

      final older = decodeBook(
        raw.replaceFirst(RegExp(r',"captures":.*\}$'), '}'),
        'Balli',
      );
      addTearDown(older.dispose);
      expect(older.captureQueue.captures, isEmpty);
      expect(older.payeeRules, isEmpty);
    });

    test('restoring a personal book replaces captures and rules', () {
      final app = decodeBook(null, 'Balli');
      final backup = decodeBook(null, 'Balli');
      addTearDown(app.dispose);
      addTearDown(backup.dispose);
      app.captureQueue.ingest(hdfcDebit());
      backup.payeeRules['saravana bhavan'] = rule();
      app.restorePersonal(backup);
      expect(app.captureQueue.captures, isEmpty);
      expect(app.payeeRules.keys, ['saravana bhavan']);
    });

    test('deleting a recorded payment puts its capture back in the inbox', () {
      final app = decodeBook(null, 'Balli');
      addTearDown(app.dispose);
      app.addAccount(
        const LedgerAccount(
          id: 'food',
          name: 'Dining out',
          kind: AccountKind.expense,
          ownerId: 'me',
        ),
      );
      final record = LedgerTransaction(
        id: 'tx-1',
        workspaceId: 'me',
        title: 'Saravana Bhavan',
        date: paidAt,
        kind: TransactionKind.expense,
        category: 'Dining out',
        postings: const [Posting('cash', -25000), Posting('food', 25000)],
      );
      app.addTransaction(record);
      final capture = app.captureQueue.ingest(hdfcDebit()).capture!;
      app.captureQueue.record(capture.id, 'tx-1');
      expect(app.captureQueue.inbox, isEmpty);
      app.revise(record, null);
      expect(app.captureQueue[capture.id]!.status, CaptureStatus.pending);
      expect(app.captureQueue.inbox, hasLength(1));
    });

    test('raw message text stays local and is purged after 30 days', () async {
      final memDb = _InMemoryDatabase();
      final localDb = LocalDatabase.withDatabase(memDb);
      await localDb.saveCaptureText(
        captureId: 'cap-1',
        source: 'sms',
        sender: 'HDFCBK',
        text: 'Sent Rs.250.00 From HDFC Bank',
        receivedAt: paidAt,
      );
      await localDb.saveCaptureText(
        captureId: 'cap-2',
        source: 'notification',
        sender: 'com.phonepe.app',
        text: '₹90 paid to Tea Stall',
        receivedAt: paidAt.add(const Duration(days: 20)),
      );
      expect(await localDb.captureTexts('cap-1'), [
        'Sent Rs.250.00 From HDFC Bank',
      ]);
      final removed = await localDb.purgeCaptureTexts(
        paidAt.add(const Duration(days: 31)),
      );
      expect(removed, 1);
      expect(await localDb.captureTexts('cap-1'), isEmpty);
      expect(await localDb.captureTexts('cap-2'), hasLength(1));

      final app = (await localDb.loadBookWithStatus('Balli')).app;
      addTearDown(app.dispose);
      app.captureQueue.ingest(hdfcDebit());
      await localDb.saveBook(app);
      expect(memDb.tables['capture_texts'], hasLength(1));
    });
  });

  test(
    'saving the book moves captured payment text to the device table',
    () async {
      final memDb = _InMemoryDatabase();
      FlutterSecureStorage.setMockInitialValues({});
      final opened = await DeviceBookStore(
        openDb: (_) async => LocalDatabase.withDatabase(memDb),
      ).open(owner: 'capture-owner', name: 'Capture');
      final app = opened.controller;
      addTearDown(app.dispose);

      app.ingestCapturedMessages([
        (
          key: 'prompt-1',
          source: CaptureSource.sms,
          sender: 'VM-HDFCBK',
          text:
              'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
              'On 05/12/26 Ref 434512345678',
          receivedAt: DateTime(2026, 12, 5, 10, 22),
          possibleDuplicate: false,
        ),
      ]);
      await opened.save(app);

      final capture = app.captureQueue.captures.single;
      expect(memDb.tables['payment_captures'], hasLength(1));
      expect(memDb.tables['capture_texts'], hasLength(1));
      expect(memDb.tables['capture_texts']!.single['capture_id'], capture.id);
      // The book slice keeps parsed fields only.
      expect(
        memDb.tables['payment_captures']!.single.values.join(' '),
        isNot(contains('Sent Rs')),
      );
      expect(app.pendingCaptureTexts, isEmpty);
      expect(encodeBook(app), isNot(contains('Sent Rs')));
    },
  );

  test('restoring the cloud copy keeps payments found on this phone', () async {
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    app.ingestCapturedMessages([
      (
        key: 'prompt-1',
        source: CaptureSource.sms,
        sender: 'VM-HDFCBK',
        text:
            'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
            'On 05/12/26 Ref 434512345678',
        receivedAt: DateTime(2026, 12, 5, 10, 22),
        possibleDuplicate: false,
      ),
    ]);
    final found = app.captureQueue.captures.single.id;
    SupabaseDbService('owner', app).restore({
      'meta': <String, dynamic>{},
      'accounts': [
        {'id': 'a', 'local_id': 'bank', 'name': 'Savings', 'kind': 'asset'},
      ],
    });
    expect(
      app.ledger.accountsFor('me').map((a) => a.name),
      contains('Savings'),
    );
    expect(app.captureQueue.captures.single.id, found);
  });

  test('v11 lists and list_items round-trip cleanly and dirty-slice write only changed slices', () async {
    final memDb = _InMemoryDatabase();
    final localDb = LocalDatabase.withDatabase(memDb);
    final app = (await localDb.loadBookWithStatus('Balli')).app;
    addTearDown(app.dispose);

    final created = app.createShoppingList(name: 'Weekly Market');
    app.addShoppingItem(
      listId: created.id,
      name: 'Tomatoes',
      quantityMilli: 1500,
      unit: 'kg',
      estimatedPaise: 9000,
    );
    final written = await localDb.saveBook(app);
    expect(written, containsAll(['lists', 'list_items']));

    app.saveAppList(created.copyWith(name: 'Weekly Market Updated'));
    final listOnly = await localDb.saveBook(app);
    expect(listOnly, contains('lists'));
    expect(listOnly, isNot(contains('transactions')));
    expect(listOnly, isNot(contains('accounts')));

    final item = app.itemsForList(created.id).single;
    app.setShoppingItemState(created.id, item.id, ShoppingItemState.picked);
    final itemOnly = await localDb.saveBook(app);
    expect(itemOnly, contains('list_items'));
    expect(itemOnly, isNot(contains('budgets')));

    final restored = (await LocalDatabase.withDatabase(
      memDb,
    ).loadBookWithStatus('Balli')).app;
    addTearDown(restored.dispose);
    final backList = restored.listById(created.id)!;
    expect(backList.name, 'Weekly Market Updated');
    final backItem = restored.itemsForList(created.id).single;
    expect(backItem.name, 'Tomatoes');
    expect(backItem.quantityMilli, 1500);
    expect(backItem.unit, 'kg');
    expect(backItem.estimatedPaise, 9000);
    expect(backItem.state, ShoppingItemState.picked);
  });

  test('v12 split lists, items/shares, payments, repayment links, and linkedListId round-trip cleanly', () async {
    final memDb = _InMemoryDatabase();
    final localDb = LocalDatabase.withDatabase(memDb);
    final app = (await localDb.loadBookWithStatus('Leo')).app;
    addTearDown(app.dispose);

    app.ledger.accountsFor('me');
    final split = app.createSplitList(
      name: 'Bangkok',
      currency: 'THB',
      myName: 'Leo',
      initialMembers: const [(name: 'Arun', upiId: 'arun@okaxis')],
    );
    final members = app.membersForList(split.id);
    final me = members.firstWhere((m) => m.isMe);
    final arun = members.firstWhere((m) => !m.isMe);

    app.addSplitEntry(
      listId: split.id,
      title: 'Pad Thai',
      date: DateTime(2026, 12, 16),
      payerMemberId: me.id,
      originalMinor: 100000,
      currencyCode: 'THB',
      rateToInrMicros: 2450000,
      mode: SplitMode.item,
      participants: members,
      items: [
        (
          name: 'Noodles',
          amountPaise: 200000,
          participantMemberIds: [me.id, arun.id],
        ),
      ],
      taxPaise: 45000,
    );
    app.recordSplitPayment(
      listId: split.id,
      fromMemberId: arun.id,
      toMemberId: me.id,
      amountPaise: 122500,
      date: DateTime(2026, 12, 16),
      accountId: 'cash',
    );
    await localDb.saveBook(app);

    final restored = (await LocalDatabase.withDatabase(
      memDb,
    ).loadBookWithStatus('Leo')).app;
    addTearDown(restored.dispose);

    expect(restored.listById(split.id)?.currency, 'THB');
    expect(restored.membersForList(split.id), hasLength(2));
    expect(restored.entriesForList(split.id), hasLength(1));
    expect(
      restored.entryItemsForEntry(restored.entriesForList(split.id).single.id),
      hasLength(1),
    );
    expect(restored.paymentsForList(split.id), hasLength(1));
    expect(restored.splitSummary(split.id)!.isSettled, isTrue);
    expect(
      restored.transactions.any((t) => t.kind == TransactionKind.repayment),
      isTrue,
    );
  });
}
