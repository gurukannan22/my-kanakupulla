import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/debt_plan.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/gold_price.dart';
import 'package:finance_app/domain/investment_funding.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/money.dart';
import 'package:finance_app/domain/month_plan.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/record_tags.dart';
import 'package:finance_app/domain/supply_stock.dart';

/// An empty book, as on a phone that was just set up.
AppController emptyBook() =>
    AppController(repo: InMemoryLedger(), profileName: 'Owner', local: true);

/// A made-up book holding every kind of record the app can save.
AppController fullBook() {
  final day = DateTime(2026, 12, 16);
  final app = emptyBook();
  for (final a in [
    const LedgerAccount(
      id: 'bank',
      name: 'Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 5000000,
      colorValue: 0xFF224466,
      bankDetails: BankDetails(bankName: 'Test Bank', accountType: 'Savings'),
    ),
    const LedgerAccount(
      id: 'home-loan',
      name: 'Home loan',
      kind: AccountKind.liability,
      ownerId: 'me',
      openingPaise: -90000000,
      icon: 'loan',
      bankDetails: BankDetails(bankName: 'Lender', accountType: 'Home loan'),
    ),
    const LedgerAccount(
      id: 'card',
      name: 'Card',
      kind: AccountKind.liability,
      ownerId: 'me',
      icon: 'card',
      cardDetails: CardDetails(limitPaise: 10000000, lastFour: '1234'),
    ),
    LedgerAccount(
      id: 'old',
      name: 'Old investment ${'x' * 80}',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'invest',
      archived: true,
    ),
  ]) {
    app.addAccount(a);
  }

  app.addAccount(
    const LedgerAccount(
      id: 'coin',
      name: 'Coins',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'physical-gold',
    ),
    goldHolding: const GoldHolding(8250, GoldPurity.k22),
  );

  LedgerTransaction expense(
    String id,
    int paise, {
    Split? split,
    String? refundOf,
    ForeignAmount? foreign,
    String? title,
    String? spentFor,
    String? payee,
  }) => LedgerTransaction(
    id: id,
    workspaceId: 'me',
    title: title ?? id,
    date: day,
    kind: TransactionKind.expense,
    category: 'Food',
    labels: const ['trip'],
    split: split,
    refundOf: refundOf,
    foreignAmount: foreign,
    spentFor: spentFor,
    payee: payee,
    postings: [Posting('bank', -paise), Posting('expense', paise)],
  );
  app
    ..addTransaction(
      expense('plain', 25000, spentFor: 'Mum', payee: 'Tea shop'),
    )
    ..addTransaction(expense('refund', -5000, refundOf: 'plain'))
    ..addTransaction(
      expense(
        'half',
        30000,
        split: const Split(paidByMe: true, myShareBps: 5000),
        spentFor: 'Me + Anu',
      ),
    )
    ..addTransaction(
      expense(
        'exact',
        30000,
        split: const Split(
          paidByMe: false,
          myShareBps: 3333,
          mySharePaise: 10001,
        ),
      ),
    )
    ..addTransaction(
      expense('abroad', 84000, foreign: ForeignAmount.restore('USD', 1000)),
    )
    ..addTransaction(expense('long', 100, title: 'Long title ${'y' * 130}'));

  app
    ..addGoal(
      Goal(
        id: 'trip',
        workspaceId: 'me',
        title: 'Trip',
        savedPaise: 1000,
        targetPaise: 50000,
        detail: 'z' * 170,
        icon: 'travel',
        targetDate: DateTime(2027, 3, 1),
      ),
    )
    ..addGoal(
      const Goal(
        id: 'extra',
        workspaceId: 'me',
        title: 'Saved more than planned',
        savedPaise: 60000,
        targetPaise: 50000,
        detail: '',
      ),
    )
    ..addGoal(
      const Goal(
        id: 'gold',
        workspaceId: 'me',
        title: 'Gold',
        savedPaise: 0,
        targetPaise: 0,
        targetGoldMg: 8000,
        savedGoldMg: 1000,
        detail: '',
        icon: 'gold',
      ),
    )
    ..saveBudget(
      const Budget(
        id: 'food',
        workspaceId: 'me',
        title: 'Food',
        limitPaise: 500000,
        periodMonths: 1,
        category: 'Food',
        everyone: false,
      ),
    )
    ..saveBudget(
      Budget(
        id: 'wedding',
        workspaceId: 'me',
        title: 'Wedding',
        limitPaise: 900000,
        periodMonths: 1,
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2027, 1, 31),
      ),
    );

  for (final type in PlanType.values) {
    if (type == PlanType.shopping) continue;
    app.restorePlanItem(
      PlannerItem(
        id: 'plan-${type.name}',
        workspace: 'me',
        type: type,
        title: 'Plan ${type.name}',
        amount: 19900,
        date: DateTime(2027, 1, 5),
        note: 'note',
        account: 'bank',
        interval: 1,
        anchorDay: 5,
        recordId: 'plain',
        cycleStart: DateTime(2026, 12, 5),
        spentFor: type == PlanType.template || type == PlanType.bill
            ? 'Mum'
            : null,
        payment: const PlannedPayment(
          everyDays: 28,
          paymentsLeft: 4,
          remindDays: 3,
          autoPay: true,
        ),
      ),
    );
  }

  // One plan for each tracker table, using every field they have.
  app
    ..restorePlanItem(
      PlannerItem(
        id: 'subscription',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Family music',
        amount: 17900,
        date: DateTime(2027, 1, 9),
        note: 'Subscriptions',
        account: 'bank',
        interval: 1,
        anchorDay: 9,
        payment: PlannedPayment(
          preset: PaymentPreset.ott,
          autoPay: true,
          remindDays: 3,
          paymentsLeft: 6,
          endDate: DateTime(2027, 6, 9),
          service: 'spotify',
          logoUrl: 'https://example.com/logo.png',
        ),
      ),
    )
    ..restorePlanItem(
      PlannerItem(
        id: 'refill',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Vitamin tablets',
        amount: 24000,
        date: DateTime(2027, 1, 20),
        note: 'Health',
        account: 'bank',
        anchorDay: 20,
        payment: PlannedPayment(
          preset: PaymentPreset.medicine,
          remindDays: 3,
          stock: SupplyStock(
            left: 12500,
            perDay: 500,
            pack: 30000,
            countedOn: DateTime(2027, 1, 1),
            unit: 'tablets',
            refills: 2,
          ),
        ),
      ),
    );

  app
    ..addDebt(
      Debt(
        id: 'lent',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Asha',
        amountPaise: 100000,
        date: day,
        accountId: 'bank',
      ),
    )
    ..addDebt(
      Debt(
        id: 'borrowed',
        workspaceId: 'me',
        kind: DebtKind.borrowed,
        person: 'Ravi',
        amountPaise: 200000,
        date: day,
        dueDate: DateTime(2027, 2, 1),
        note: 'rent',
      ),
    )
    ..addDebt(
      Debt(
        id: 'with-interest',
        workspaceId: 'me',
        kind: DebtKind.borrowed,
        person: 'Mani',
        amountPaise: 300000,
        date: DateTime(2026, 6, 16),
        interest: const DebtInterest(200, InterestPer.month),
      ),
    )
    ..addTransaction(
      LedgerTransaction(
        id: 'past-emi',
        workspaceId: 'me',
        title: 'Past EMI',
        date: DateTime(2026, 1, 5),
        kind: TransactionKind.transfer,
        accountLabel: 'Outside → Home loan',
        offRecords: true,
        postings: const [
          Posting(outsideAccountId, -100000),
          Posting('home-loan', 100000),
        ],
      ),
    );
  app
    ..repayDebt(app.debtsFor('me').first, 40000, accountId: 'bank')
    ..repayDebt(
      app.debtsFor('me').firstWhere((d) => d.id == 'with-interest'),
      50000,
      accountId: 'bank',
      paidOn: day,
    );

  final shopping = app.createShoppingList(name: 'Groceries');
  app.saveListItem(
    ListItem(
      id: 'milk',
      listId: shopping.id,
      name: 'Milk',
      estimatedPaise: 6000,
      updatedAt: day,
    ),
  );
  final trip = app.createSplitList(
    name: 'Goa',
    myName: 'Owner',
    initialMembers: const [(name: 'Arun', upiId: null)],
  );
  final members = app.membersForList(trip.id);
  final me = members.firstWhere((m) => m.isMe);
  final arun = members.firstWhere((m) => !m.isMe);
  app
    ..addSplitEntry(
      listId: trip.id,
      title: 'Boat',
      date: day,
      payerMemberId: me.id,
      originalMinor: 100000,
      mode: SplitMode.equal,
      participants: members,
    )
    ..recordSplitPayment(
      listId: trip.id,
      fromMemberId: arun.id,
      toMemberId: me.id,
      amountPaise: 20000,
      date: day,
      accountId: 'bank',
    );

  app.saveDebtPlan(
    const DebtPlan(
      monthly: 1500000,
      first: PayFirst.smallest,
      rates: {'card': 4200},
      payments: {'card': 90000},
      included: {'card': false},
    ),
  );

  app.saveMonthPlans(
    MonthPlans(
      income: const {
        'freelance': ExpectedIncome(
          id: 'freelance',
          title: 'Freelance',
          amount: 600000,
          day: 20,
          month: '2027-01',
        ),
      },
      always: const {'usual-income': 6200000},
      months: const {
        '2027-02': {'budgets': 1500000},
      },
      finished: const {
        '2027-01': (
          moneyIn: 6800000,
          mustPay: 3040000,
          setAside: 1000000,
          everyday: 1800000,
        ),
      },
      remindDay: 25,
      remindFrom: DateTime(2027, 1, 1),
    ),
  );

  final loan = GoldLoan(
    id: 'pledge',
    borrower: 'Owner',
    lender: 'Test lender',
    opening: 1000000,
    unpaid: 80000,
    terms: [PledgeTerms(day, 0, day, DateTime(2027, 12, 16))],
  );
  app
    ..createGoldLoan(loan)
    ..payGoldLoan(
      loan,
      from: 'bank',
      payer: 'Owner',
      date: day,
      amount: 500000,
      interest: 80000,
    )
    ..addAccount(
      const LedgerAccount(
        id: 'started-rd',
        name: 'Started RD',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'rd',
        openingPaise: 400000,
      ),
      funding: InvestmentFunding(
        sourceId: 'bank',
        amountPaise: 200000,
        dueDate: DateTime(2026, 8, 12),
        paidCount: 2,
      ),
    )
    ..setAppearance('dark')
    ..setHomeOrder(const ['budgets', 'accounts'])
    ..setHidden('goals', true)
    ..saveTag(
      const RecordTag(
        kind: TagKind.expense,
        name: 'Temple trip',
        icon: 'temple',
        color: 'amber',
      ),
    )
    ..saveTag(
      const RecordTag(kind: TagKind.label, name: 'office', color: 'teal'),
    )
    ..addSpentForChoice('Dad')
    ..setCaptureAutoSaveLimit(20000)
    ..autoSms = true;
  return app;
}

/// Everything in a book, one line per record, in a fixed order.
List<String> bookLines(AppController app) {
  final book = jsonDecode(encodeBook(app)) as Map<String, dynamic>;
  return [
    for (final MapEntry(:key, :value) in book.entries)
      if (value is List && key != 'home_order')
        for (final row in value) '$key ${jsonEncode(row)}'
      else
        '$key ${jsonEncode(value)}',
    'autoSms ${app.autoSms}',
    'autoSaveLimit ${app.captureAutoSaveLimit}',
  ]..sort();
}
