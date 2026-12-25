import 'categories.dart';
import 'ledger.dart';
import 'planner.dart';
import 'statistics_period.dart';

/// The three sorts of investment, always in this order.
enum InvestmentSort {
  gold('Gold'),
  deposit('Deposits'),
  market('Funds, shares and others');

  const InvestmentSort(this.label);
  final String label;

  static InvestmentSort of(LedgerAccount a) => a.isGoldInvestment
      ? gold
      : a.icon == 'invest'
      ? market
      : deposit;
}

/// What an investment was worth on some days, next to the owner's own money in
/// it. Growth is the difference, so the two always add up to the worth.
class InvestmentWorth {
  const InvestmentWorth({
    required this.account,
    required this.values,
    required this.putIn,
    required this.paidIn,
    this.lastValued,
    this.waitingValues = const [],
  });
  final LedgerAccount account;

  /// Worth, and money put in less money taken out, at the end of each day.
  final List<int> values, putIn;

  /// Everything ever put in, before anything was taken out.
  final int paidIn;

  /// When its balance was last set to a checked value.
  final DateTime? lastValued;

  /// Saved values dated after the last applied value, oldest first.
  final List<PlannerItem> waitingValues;
  PlannerItem? get waiting => waitingValues.lastOrNull;

  int get value => values.last;
  int get invested => putIn.last;
  int get growth => value - invested;

  /// Growth between the first and the last day.
  int get recentGrowth => growth - (values.first - putIn.first);
  int? get percent => growthPercent(growth, paidIn);

  /// False for one that never held anything.
  bool get used => value != 0 || paidIn != 0;

  /// Its worth moves by itself, so it needs a new valuation now and then.
  bool staleOn(DateTime today) =>
      value > 0 &&
      InvestmentSort.of(account) != InvestmentSort.deposit &&
      (lastValued == null ||
          lastValued!.isBefore(
            DateTime(today.year, today.month, today.day - valuationDays),
          ));
}

/// How long a valuation says something about today.
const valuationDays = 30;

/// Whole percent, or null when nothing was put in to compare with.
int? growthPercent(int growth, int paidIn) =>
    paidIn <= 0 ? null : (growth * 100 / paidIn).round();

/// Several investments added up.
class InvestmentTotals {
  InvestmentTotals(this.each);
  final List<InvestmentWorth> each;

  List<int> _sum(List<int> Function(InvestmentWorth) of) => [
    if (each.isNotEmpty)
      for (var i = 0; i < of(each.first).length; i++)
        each.fold(0, (sum, w) => sum + of(w)[i]),
  ];
  late final List<int> values = _sum((w) => w.values);
  late final List<int> putIn = _sum((w) => w.putIn);

  /// The gains alone and the losses alone, both positive.
  late final int gains = each.fold(
    0,
    (sum, w) => w.growth > 0 ? sum + w.growth : sum,
  );
  late final int losses = each.fold(
    0,
    (sum, w) => w.growth < 0 ? sum - w.growth : sum,
  );

  /// Worth of the ones above zero, the whole that shares are taken of.
  late final int held = each.fold(
    0,
    (sum, w) => w.value > 0 ? sum + w.value : sum,
  );
}

const _ownIncome = {'Interest', 'Dividends'};
const _charges = {'Bank charges', 'Taxes'};

/// Sets an account's balance to what it is really worth.
bool _revalues(LedgerTransaction t) =>
    t.kind == TransactionKind.transfer &&
    (t.id.startsWith('value-') || t.balanceAdjustmentPaise != null);

/// The part of [moved] that is growth and not the owner's money moving:
/// valuations, interest and dividends kept in the account, and its charges.
int _growthPart(LedgerTransaction t, int moved) {
  if (_revalues(t)) return moved;
  int leg(String id) => -t.postings
      .where((p) => p.accountId == id)
      .fold<int>(0, (sum, p) => sum + p.amountPaise);
  final like = categoryLike(t.category)?.name;
  return switch (t.kind) {
    // Interest paid out with a matured deposit, not where it was paid to.
    TransactionKind.transfer when moved < 0 => leg('income'),
    TransactionKind.income when _ownIncome.contains(like) => leg('income'),
    TransactionKind.expense when _charges.contains(like) => leg('expense'),
    _ => 0,
  };
}

typedef _Move = ({DateTime day, int moved, int growth});

/// Reads [accounts] at the end of each of [days], oldest first.
///
/// Worth is always the ledger balance, so it agrees with the account and with
/// net worth. An opening balance counts as money put in, unless a valuation in
/// use names the total contributed.
List<InvestmentWorth> investmentWorths({
  required Iterable<LedgerAccount> accounts,
  required Iterable<LedgerTransaction> transactions,
  required Iterable<PlannerItem> items,
  required List<DateTime> days,
  required DateTime today,
}) {
  final moves = {for (final a in accounts) a.id: <_Move>[]};
  final revalued = <String, DateTime>{};
  final now = localDay(today);
  for (final t in transactions) {
    for (final id in {for (final p in t.postings) p.accountId}) {
      final list = moves[id];
      if (list == null) continue;
      final moved = t.postings
          .where((p) => p.accountId == id)
          .fold<int>(0, (sum, p) => sum + p.amountPaise);
      final day = localDay(t.date);
      list.add((day: day, moved: moved, growth: _growthPart(t, moved)));
      if (_revalues(t) &&
          !day.isAfter(now) &&
          (revalued[id] == null || day.isAfter(revalued[id]!))) {
        revalued[id] = day;
      }
    }
  }
  final valuations = <String, List<PlannerItem>>{};
  for (final item in items) {
    final date = item.date;
    if (item.type != PlanType.investment || date == null) continue;
    if (localDay(date).isAfter(now)) continue;
    (valuations[item.account] ??= []).add(item);
  }

  return [
    for (final a in accounts)
      _worth(
        a,
        moves[a.id]!,
        (valuations[a.id] ?? [])..sort((x, y) => x.date!.compareTo(y.date!)),
        revalued[a.id],
        [for (final d in days) localDay(d)],
      ),
  ];
}

InvestmentWorth _worth(
  LedgerAccount account,
  List<_Move> moves,
  List<PlannerItem> valuations,
  DateTime? revalued,
  List<DateTime> days,
) {
  int until(DateTime day, int Function(_Move) of) =>
      moves.fold(0, (sum, m) => m.day.isAfter(day) ? sum : sum + of(m));
  int own(_Move m) => m.moved - m.growth;
  int worthOn(DateTime day) =>
      account.openingPaise + until(day, (m) => m.moved);

  // A valuation counts once the balance on its day says the same.
  final inUse = valuations
      .where(
        (v) =>
            (!v.tracksValuationApplication || v.done) &&
            worthOn(localDay(v.date!)) == v.amount,
      )
      .toList();
  var valued = revalued;
  for (final applied in [
    ...inUse,
    ...valuations.where((v) => v.tracksValuationApplication && v.done),
  ]) {
    final day = localDay(applied.date!);
    if (valued == null || day.isAfter(valued)) valued = day;
  }
  final waiting = valuations
      .where((v) => valued == null || localDay(v.date!).isAfter(valued))
      .toList();

  // Money the records do not know about. It was there before the app when the
  // account started with a balance, or else arrived by the valuation's day.
  final told = inUse.where((v) => v.basis > 0).lastOrNull;
  final toldDay = told == null ? null : localDay(told.date!);
  final missing = told == null
      ? 0
      : told.basis - account.openingPaise - until(toldDay!, own);
  final before = account.openingPaise != 0;
  int putIn(DateTime day) =>
      account.openingPaise +
      until(day, own) +
      (before || (toldDay != null && !toldDay.isAfter(day)) ? missing : 0);

  final last = days.last;
  return InvestmentWorth(
    account: account,
    values: [for (final day in days) worthOn(day)],
    putIn: [for (final day in days) putIn(day)],
    paidIn:
        account.openingPaise +
        until(last, (m) => own(m) > 0 ? own(m) : 0) +
        (before || missing > 0 ? missing : 0),
    lastValued: valued,
    waitingValues: waiting,
  );
}

/// Why net worth changed in some days. The four parts add up to the change.
typedef WorthChange = ({int earned, int spent, int revalued, int other});

/// [investments] are the accounts whose revaluations count as growth. Spending
/// is the full amount paid, as that is what left the accounts.
WorthChange worthChange(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
  StatSpan span, {
  required Set<String> investments,
}) {
  final own = {
    for (final a in accounts)
      if (a.isFinancialAccount) a.id,
  };
  var earned = 0, spent = 0, revalued = 0, other = 0;
  for (final t in transactions) {
    if (!span.contains(t.date)) continue;
    var change = 0, income = 0, expense = 0;
    for (final p in t.postings) {
      if (own.contains(p.accountId)) change += p.amountPaise;
      if (p.accountId == 'income') income -= p.amountPaise;
      if (p.accountId == 'expense') expense += p.amountPaise;
    }
    earned += income;
    spent += expense;
    final rest = change - income + expense;
    if (_revalues(t) &&
        t.postings.any((p) => investments.contains(p.accountId))) {
      revalued += rest;
    } else {
      other += rest;
    }
  }
  return (earned: earned, spent: spent, revalued: revalued, other: other);
}
