import '../domain/budget.dart';
import '../domain/dues.dart';
import '../domain/gold_loan.dart';
import '../domain/ledger.dart';
import '../domain/month_plan.dart';
import '../domain/payday.dart';
import '../domain/planner.dart';
import '../domain/statistics_period.dart';
import '../domain/tracked_plan.dart';
import 'app_controller.dart';

/// Worked out once for each state of the records and cards.
final _found = Expando<(DateTime, String, List<CardDue>)>();

extension Dues on AppController {
  /// The accounts behind Home's Bank and cash balance.
  List<LedgerAccount> get bankAndCashAccounts => activeAccounts
      .where(
        (a) =>
            a.kind == AccountKind.asset &&
            !isMatured(a) &&
            !isInvestmentHolding(a),
      )
      .toList();

  /// Cards of [space], or of the book that shows now.
  List<CardDue> cardDuesOn(DateTime now, {String? space}) {
    final today = localDay(now);
    final records = ledger.transactionsFor(space ?? workspace);
    final cards = [
      for (final a in activeAccountsFor(space ?? workspace))
        if (a.icon == 'card') a,
    ];
    final key = [
      for (final c in cards)
        '${c.id} ${c.openingPaise} ${c.cardDetails?.toJson()}',
    ].join('\n');
    if (_found[records] case (final day, final same, final dues)
        when day == today && same == key) {
      return dues;
    }
    final dues = cardDues(cards, records, today);
    _found[records] = (today, key, dues);
    return dues;
  }

  /// Everything that can ask for a reminder, whichever book shows now.
  List<PlannerItem> reminderItems(DateTime now) => [
    ...itemsFor('me'),
    if (linked) ...itemsFor('together'),
    for (final loan in ownGoldLoans)
      if (loan.balance(now) case final b when b.principal + b.interest > 0)
        renewalReminder(loan),
    for (final due in cardDuesOn(now, space: 'me'))
      if (due.amount > 0) cardReminder(due),
    for (final (:month, :day) in monthPlans.remindersFrom(now))
      PlannerItem(
        id: '$monthPlanReminderPrefix${monthKey(month)}-${budgetDay(day)}',
        workspace: 'me',
        type: PlanType.template,
        title: monthName(month.month),
        date: day,
        payment: const PlannedPayment(remindDays: 0),
      ),
  ];

  /// Cards, planned payments and pledge renewals up to [days] from now.
  /// Of [space], or of the book that shows now.
  List<Due> duesWithin(
    int days, {
    DateTime? now,
    bool repeats = true,
    bool unrecordedOnly = false,
    String? space,
  }) {
    final today = localDay(now ?? DateTime.now());
    return duesUntil(
      DateTime(today.year, today.month, today.day + days),
      today: today,
      repeats: repeats,
      includePayment: unrecordedOnly
          ? (item) => !occurrenceRecorded(item, item.date!)
          : null,
      plans: itemsFor(space ?? workspace).where(
        (i) =>
            !i.done &&
            !i.payment.dateUnknown &&
            (i.type == PlanType.bill || i.repaymentCardId != null) &&
            !planPastMaturity(i),
      ),
      cards: cardDuesOn(today, space: space),
      pledges: (space ?? workspace) == 'me' ? ownGoldLoans : const [],
    );
  }

  /// The bank a card or loan is usually paid from.
  String? usualPayerOf(LedgerAccount account) => usualPayer(
    account.id,
    transactions,
    usable: {
      for (final a in activeAccounts)
        if (a.kind == AccountKind.asset) a.id,
    },
  );

  /// What is left of my bank and cash after everything to pay before the next
  /// payday. Counts 30 days when there is no usual payday. Null when there is
  /// nothing to pay, and in Together.
  TillPayday? moneyTillPayday(DateTime now) {
    if (workspace != 'me') return null;
    final today = localDay(now);
    final accounts = bankAndCashAccounts;
    if (accounts.isEmpty) return null;
    final payday = nextPayday(transactions, {
      for (final a in accounts) a.id,
    }, now);
    final days = payday == null
        ? 30
        : payday.waiting
        ? 0
        : paymentDay(payday.date).difference(paymentDay(today)).inDays - 1;
    final last = DateTime(today.year, today.month, today.day + days);
    return tillPayday(
      now: now,
      accounts: accounts,
      records: transactions,
      payday: payday,
      last: last,
      dues: duesWithin(days, now: now, unrecordedOnly: true),
      known: {for (final a in this.accounts) a.id: a},
      payerOf: (card) => usualPayer(
        card.id,
        transactions,
        usable: {for (final a in accounts) a.id},
      ),
      missing: [
        for (final a in activeAccounts)
          if (a.icon == 'card' &&
              a.cardDetails?.paymentDue == null &&
              accountBalanceOn(a, transactions, today) < 0 &&
              !items.any(
                (i) =>
                    !i.done &&
                    !i.payment.dateUnknown &&
                    i.amount > 0 &&
                    i.repaymentCardId == a.id &&
                    i.date != null &&
                    !localDay(i.date!).isAfter(last),
              ))
            '${a.name} due date',
        for (final i in items)
          if (!i.done && i.type == PlanType.bill && i.payment.dateUnknown)
            '${i.title} date',
      ],
    );
  }
}
