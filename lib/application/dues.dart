import '../domain/dues.dart';
import '../domain/gold_loan.dart';
import '../domain/ledger.dart';
import '../domain/planner.dart';
import '../domain/statistics_period.dart';
import 'app_controller.dart';

/// Worked out once for each state of the records and cards.
final _found = Expando<(DateTime, String, List<CardDue>)>();

extension Dues on AppController {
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
  ];

  /// Cards, planned payments and pledge renewals up to [days] from now.
  /// Of [space], or of the book that shows now.
  List<Due> duesWithin(
    int days, {
    DateTime? now,
    bool repeats = true,
    String? space,
  }) {
    final today = localDay(now ?? DateTime.now());
    return duesUntil(
      DateTime(today.year, today.month, today.day + days),
      today: today,
      repeats: repeats,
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
}
