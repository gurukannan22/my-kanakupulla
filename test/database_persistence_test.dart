import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/device_book_store.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/local_db.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/gold_investment.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/term_deposit.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

class _InMemoryBatch implements Batch {
  _InMemoryBatch(this._tables);
  final Map<String, List<Map<String, Object?>>> _tables;
  final List<void Function()> _ops = [];
  int deleteOps = 0;

  @override
  void delete(String table, {String? where, List<Object?>? whereArgs}) {
    deleteOps++;
    _ops.add(() => (_tables[table] ??= []).clear());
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
  };
  int transactionCalls = 0;
  int queryCalls = 0;
  int closedCalls = 0;

  Batch _newBatch() => _InMemoryBatch(tables);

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

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('SQLite book retains goal transfer links and deposit terms', () async {
    final db = LocalDatabase.withDatabase(_InMemoryDatabase());
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final due = DateTime(2025, 3, 1);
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
      account: 'cash',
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
          jeweller: '  Local Jeweller  ',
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
      expect(details.jeweller, 'Local Jeweller');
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
}
