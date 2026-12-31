import 'dart:collection';

import 'account_credit.dart';
import 'bank_details.dart';
import 'gold_investment.dart';
import 'loan_type.dart';
import 'investment_product.dart';
import 'money.dart';
import 'term_deposit.dart';

/// Values are signed integer paise; postings in a transaction must sum to zero.
enum AccountKind { asset, liability, income, expense, equity }

enum Visibility { private, shared, summaryOnly }

enum TransactionKind { expense, income, transfer, repayment }

enum BalanceAdjustmentMode { record, opening }

enum RecordStatus { provisional, verified, needsReview }

class LedgerAccount {
  const LedgerAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.ownerId,
    this.visibility = Visibility.private,
    this.openingPaise = 0,
    this.icon = 'bank',
    this.colorValue,
    this.cardDetails,
    this.bankDetails,
    this.archived = false,
  });
  final String id, name, ownerId;

  /// Account presentation type, including 'rd' and 'fd' for term deposits.
  final String icon;
  final int? colorValue;
  final CardDetails? cardDetails;
  final BankDetails? bankDetails;
  final bool archived;
  final AccountKind kind;
  final Visibility visibility;
  bool get isFinancialAccount =>
      kind == AccountKind.asset || kind == AccountKind.liability;

  TermDepositType? get termDepositType =>
      kind == AccountKind.asset ? TermDepositType.fromIcon(icon) : null;
  GoldInvestmentType? get goldInvestmentType =>
      kind == AccountKind.asset ? GoldInvestmentType.fromIcon(icon) : null;
  bool get isGoldInvestment =>
      kind == AccountKind.asset &&
      (icon == 'gold' || goldInvestmentType != null);

  /// Gold of the owner's own that is held by weight. A fund is held in units
  /// and a jeweller's plan in rupees. Weights stay in the private book.
  bool get hasGoldWeight =>
      visibility == Visibility.private &&
      kind == AccountKind.asset &&
      (icon == 'gold' ||
          goldInvestmentType == GoldInvestmentType.digital ||
          goldInvestmentType == GoldInvestmentType.physical);

  /// The kind of loan, for loan accounts; unlabelled loans are [LoanType.other].
  LoanType? get loanType => kind == AccountKind.liability && icon == 'loan'
      ? LoanType.fromLabel(bankDetails?.accountType) ?? LoanType.other
      : null;
  InvestmentProduct? get investmentProduct => icon == 'invest'
      ? InvestmentProduct.fromKey(bankDetails?.investmentProduct)
      : null;

  bool get isInvestmentAccount =>
      icon == 'invest' || isGoldInvestment || termDepositType != null;

  /// Signed opening balance: assets positive, liabilities negative.
  final int openingPaise;
}

/// Stands in for an account when money moved outside the owner's accounts,
/// such as a payment made before the book was started or by someone else.
const outsideAccountId = 'equity';

class Posting {
  const Posting(this.accountId, this.amountPaise);
  final String accountId;
  final int amountPaise;
}

/// How a shared or split expense divides the viewer's share.
class Split {
  const Split({
    required this.paidByMe,
    this.myShareBps = 5000,
    this.mySharePaise,
  }) : assert(myShareBps >= 0 && myShareBps <= 10000),
       assert(mySharePaise == null || mySharePaise >= 0);
  final bool paidByMe;

  /// My share in basis points (5000 = 50%).
  final int myShareBps;

  /// Optional exact-paisa share override for Split list entries or unequal splits.
  final int? mySharePaise;
}

class LedgerTransaction {
  LedgerTransaction({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.date,
    required this.kind,
    required List<Posting> postings,
    this.category = '',
    this.accountLabel = '',
    this.status = RecordStatus.provisional,
    this.visibility = Visibility.private,
    this.split,
    this.refundOf,
    this.foreignAmount,
    this.settlesListPaymentId,
    this.settlesDebtId,
    this.linkedListId,
    this.linkedListEntryId,
    this.spentFor,
    this.payee,
    this.offRecords = false,
    List<String> labels = const [],
  }) : assert(settlesListPaymentId == null || settlesDebtId == null),
       assert(
         (settlesListPaymentId == null && settlesDebtId == null) ||
             kind == TransactionKind.repayment,
       ),
       postings = List.unmodifiable(postings),
       labels = List.unmodifiable(labels) {
    if (postings.length < 2 ||
        postings.any((p) => p.amountPaise == 0) ||
        postings.map((p) => p.accountId).toSet().length < 2 ||
        postings.fold<int>(0, (sum, p) => sum + p.amountPaise) != 0) {
      throw ArgumentError(
        'A transaction must have at least two balanced postings',
      );
    }
  }
  final String id, workspaceId, title, category, accountLabel;
  final DateTime date;
  final TransactionKind kind;
  final List<Posting> postings;
  final RecordStatus status;
  final Visibility visibility;
  final Split? split;
  final String? refundOf;
  final ForeignAmount? foreignAmount;
  final String? settlesListPaymentId;
  final String? settlesDebtId;
  final String? linkedListId;
  final String? linkedListEntryId;

  /// Optional private recipient ("Me", "Household", or a custom name). Null
  /// means "Not set" and is never treated as "Me".
  final String? spentFor;

  /// Who the money went to or came from, apart from the note in [title]. Only
  /// in the private book. Read it with [payeeName], which also knows older
  /// imported records; an empty one was cleared by the owner.
  final String? payee;

  /// The payee, or an empty text when there is none. A statement or SMS record
  /// from before payees had their own field holds it in [title].
  String get payeeName =>
      (payee ?? (id.startsWith('import-') ? title : '')).trim();

  /// The name to compare with other payments: the payee, else the title.
  String get matchName => payeeName.isEmpty ? title : payeeName;

  /// What the owner wrote. A record saved without a note is titled after its
  /// payee or category, which is not a note.
  String get note {
    final text = title.trim();
    final key = text.toLowerCase();
    return key == payeeName.toLowerCase() ||
            key == category.trim().toLowerCase()
        ? ''
        : text;
  }

  /// Left out of Records by the owner's choice. It still counts in balances
  /// and stays on the page of the loan it paid.
  final bool offRecords;
  final List<String> labels;

  /// Whether the owner chose Outside as one of its accounts. Records of a debt
  /// and balance corrections balance against the same leg.
  bool get isOutside =>
      kind != TransactionKind.repayment &&
      balanceAdjustmentPaise == null &&
      !id.startsWith('debt-') &&
      postings.any((p) => p.accountId == outsideAccountId);

  /// The signed change to the actual account, not its balancing equity leg.
  /// The ID discriminator falls outside manually entered category names.
  int? get balanceAdjustmentPaise =>
      kind == TransactionKind.transfer &&
          (id.startsWith('adj-') || id.startsWith('value-')) &&
          postings.length == 2 &&
          postings.any((p) => p.accountId == 'equity')
      ? postings.firstWhere((p) => p.accountId != 'equity').amountPaise
      : null;

  /// The change that brings an investment to its value on the record's date.
  bool get isValuation =>
      id.startsWith('value-') && balanceAdjustmentPaise != null;

  int get spendingPaise => refundOf == null ? mySharePaise : -mySharePaise;
  LedgerTransaction revised({
    String? title,
    String? category,
    String? accountLabel,
    DateTime? date,
    TransactionKind? kind,
    RecordStatus? status,
    int? amount,
    List<String>? labels,
    List<Posting>? postings,
    Split? split,
    bool clearSplit = false,
    ForeignAmount? foreignAmount,
    bool clearForeignAmount = false,
    String? settlesListPaymentId,
    String? settlesDebtId,
    bool clearRepaymentLinks = false,
    String? linkedListId,
    String? linkedListEntryId,
    bool clearListLinks = false,
    String? spentFor,
    bool clearSpentFor = false,
    String? payee,
    bool clearPayee = false,
    bool? offRecords,
  }) {
    final nextKind = kind ?? this.kind;
    final nextPostings = postings ?? this.postings;
    if (amount != null && (amount <= 0 || nextPostings.length != 2)) {
      throw ArgumentError('Invalid replacement amount');
    }
    final keepRepaymentLinks =
        !clearRepaymentLinks && nextKind == TransactionKind.repayment;
    return LedgerTransaction(
      id: id,
      workspaceId: workspaceId,
      title: title ?? this.title,
      date: date ?? this.date,
      kind: nextKind,
      category: category ?? this.category,
      accountLabel: accountLabel ?? this.accountLabel,
      status: status ?? this.status,
      visibility: visibility,
      split: clearSplit ? null : (split ?? this.split),
      refundOf: refundOf,
      foreignAmount: clearForeignAmount
          ? null
          : (foreignAmount ?? this.foreignAmount),
      settlesListPaymentId: keepRepaymentLinks
          ? (settlesListPaymentId ?? this.settlesListPaymentId)
          : null,
      settlesDebtId: keepRepaymentLinks
          ? (settlesDebtId ?? this.settlesDebtId)
          : null,
      linkedListId: clearListLinks ? null : (linkedListId ?? this.linkedListId),
      linkedListEntryId: clearListLinks
          ? null
          : (linkedListEntryId ?? this.linkedListEntryId),
      spentFor: clearSpentFor || nextKind != TransactionKind.expense
          ? null
          : (spentFor ?? this.spentFor),
      payee: clearPayee ? null : (payee ?? this.payee),
      offRecords: offRecords ?? this.offRecords,
      labels: labels ?? this.labels,
      postings: amount == null
          ? nextPostings
          : [
              for (final p in nextPostings)
                Posting(p.accountId, p.amountPaise.sign * amount),
            ],
    );
  }

  int get amountPaise => postings
      .where((p) => p.amountPaise > 0)
      .fold<int>(0, (sum, p) => sum + p.amountPaise);

  /// Only the interest portion of a deposit payout is income.
  int get depositPayoutInterestPaise => kind == TransactionKind.transfer
      ? -postings
            .where((p) => p.accountId == 'income')
            .fold<int>(0, (sum, p) => sum + p.amountPaise)
      : 0;

  /// My portion of a shared or split expense, rounded to the paisa.
  int get mySharePaise => split == null
      ? amountPaise
      : split!.mySharePaise ??
            (amountPaise * split!.myShareBps + 5000) ~/ 10000;
}

/// One workspace's records, newest first. It never changes, so what screens ask
/// for again and again is worked out once.
class RecordList extends UnmodifiableListView<LedgerTransaction> {
  RecordList(super.records);

  late final Map<String, int> _changes = () {
    final result = <String, int>{};
    for (final t in this) {
      for (final p in t.postings) {
        result[p.accountId] = (result[p.accountId] ?? 0) + p.amountPaise;
      }
    }
    return result;
  }();

  late final _shares = Map<LedgerTransaction, int>.unmodifiable(
    _expenseShares(this),
  );
  late final _categories = Map<LedgerTransaction, String>.unmodifiable(
    _expenseCategories(this),
  );
  late final _spentFor = Map<LedgerTransaction, String?>.unmodifiable(
    _expenseSpentFor(this),
  );

  RecordList? _today;
  DateTime? _todayIs;

  /// These records without the ones dated after today.
  RecordList get today {
    final now = DateTime.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    if (_todayIs != next) {
      _todayIs = next;
      _today = every((t) => t.date.isBefore(next))
          ? this
          : RecordList([
              for (final t in this)
                if (t.date.isBefore(next)) t,
            ]);
    }
    return _today!;
  }

  /// Everything posted to [accountId], added up.
  int changeOf(String accountId) => _changes[accountId] ?? 0;
}

/// What a balance shown as current counts: records dated up to today. Later
/// ones count from their own date.
RecordList recordsToday(Iterable<LedgerTransaction> transactions) =>
    (transactions is RecordList
            ? transactions
            : RecordList(transactions.toList()))
        .today;

/// [transactions] in a form that can be read more than once.
Iterable<LedgerTransaction> rereadable(
  Iterable<LedgerTransaction> transactions,
) => transactions is RecordList ? transactions : transactions.toList();

/// Categories for spending summaries. A refund offsets its purchase's current
/// category, but keeps its own date. If the purchase is unavailable, use the
/// refund's recorded category rather than guessing across workspaces.
Map<LedgerTransaction, String> expenseCategories(
  Iterable<LedgerTransaction> transactions,
) => transactions is RecordList
    ? transactions._categories
    : _expenseCategories(transactions);

Map<LedgerTransaction, String> _expenseCategories(
  Iterable<LedgerTransaction> transactions,
) {
  final expenses = transactions.where((t) => t.kind == TransactionKind.expense);
  final purchases = {
    for (final t in expenses)
      if (t.refundOf == null) (t.workspaceId, t.id): t.category,
  };
  return {
    for (final t in expenses)
      t: purchases[(t.workspaceId, t.refundOf)] ?? t.category,
  };
}

/// Who each expense counts under. A refund follows its purchase's current
/// `spentFor` in the same workspace, falling back to its own value.
Map<LedgerTransaction, String?> expenseSpentFor(
  Iterable<LedgerTransaction> transactions,
) => transactions is RecordList
    ? transactions._spentFor
    : _expenseSpentFor(transactions);

Map<LedgerTransaction, String?> _expenseSpentFor(
  Iterable<LedgerTransaction> transactions,
) {
  final expenses = transactions.where((t) => t.kind == TransactionKind.expense);
  final purchases = {
    for (final t in expenses)
      if (t.refundOf == null) (t.workspaceId, t.id): t.spentFor,
  };
  return {
    for (final t in expenses)
      t:
          t.refundOf != null &&
              purchases.containsKey((t.workspaceId, t.refundOf))
          ? purchases[(t.workspaceId, t.refundOf)]
          : t.spentFor,
  };
}

/// Signed expense shares. Distribute rounding for successive refunds against
/// the cumulative amount so a full refund always offsets the original share.
Map<LedgerTransaction, int> expenseShares(
  Iterable<LedgerTransaction> transactions,
) => transactions is RecordList
    ? transactions._shares
    : _expenseShares(transactions);

Map<LedgerTransaction, int> _expenseShares(
  Iterable<LedgerTransaction> transactions,
) {
  final result = <LedgerTransaction, int>{};
  final refunds = <(String, String), List<LedgerTransaction>>{};
  final originals = <(String, String), LedgerTransaction>{};
  for (final t in transactions.where(
    (t) => t.kind == TransactionKind.expense,
  )) {
    final original = t.refundOf;
    if (original == null) {
      originals[(t.workspaceId, t.id)] = t;
      result[t] = t.mySharePaise;
    } else {
      (refunds[(t.workspaceId, original)] ??= []).add(t);
    }
  }
  for (final entry in refunds.entries) {
    final items = entry.value
      ..sort((a, b) {
        final byDate = a.date.compareTo(b.date);
        return byDate == 0 ? a.id.compareTo(b.id) : byDate;
      });
    final original = originals[entry.key];
    final exactShare = original?.split?.mySharePaise;
    final originalTotal = original?.amountPaise;
    if (exactShare != null && originalTotal != null && originalTotal > 0) {
      var total = 0;
      var allocated = 0;
      for (final refund in items) {
        total += refund.amountPaise;
        final next =
            ((BigInt.from(total) * BigInt.from(exactShare) +
                        BigInt.from(originalTotal ~/ 2)) ~/
                    BigInt.from(originalTotal))
                .toInt();
        result[refund] = allocated - next;
        allocated = next;
      }
      continue;
    }
    final bps =
        original?.split?.myShareBps ?? items.first.split?.myShareBps ?? 10000;
    var total = 0;
    var allocated = 0;
    for (final refund in items) {
      total += refund.amountPaise;
      final next = (total * bps + 5000) ~/ 10000;
      result[refund] = allocated - next;
      allocated = next;
    }
  }
  return result;
}

/// A recorded repayment between linked partners. Not income or expense.
class Settlement {
  const Settlement({
    required this.amountPaise,
    required this.fromMe,
    required this.date,
  });
  final int amountPaise;
  final bool fromMe;
  final DateTime date;
}

/// Positive: partner owes me. Negative: I owe partner.
int netSharedBalance(
  Iterable<LedgerTransaction> shared,
  Iterable<Settlement> settlements,
) {
  var net = 0;
  final entries = shared.toList();
  final shares = expenseShares(entries);
  for (final t in entries) {
    final s = t.split;
    if (s == null || t.kind != TransactionKind.expense) continue;
    final sign = t.refundOf == null ? 1 : -1;
    final share = shares[t]!;
    net += s.paidByMe ? sign * t.amountPaise - share : -share;
  }
  for (final s in settlements) {
    net += s.fromMe ? s.amountPaise : -s.amountPaise;
  }
  return net;
}

class Goal {
  const Goal({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.savedPaise,
    required this.targetPaise,
    required this.detail,
    this.icon = 'flag',
    this.targetDate,
    this.paused = false,
    this.reachedDate,
    this.targetGoldMg,
    this.savedGoldMg = 0,
  }) : assert(targetGoldMg == null ? targetPaise > 0 : targetGoldMg > 0);

  final String id, workspaceId, title, detail, icon;
  final int savedPaise, targetPaise, savedGoldMg;
  final int? targetGoldMg;
  bool get isGold => targetGoldMg != null;
  int get targetUnits => targetGoldMg ?? targetPaise;
  int get savedUnits => isGold ? savedGoldMg : savedPaise;
  int get remainingUnits =>
      targetUnits <= 0 ? 0 : (targetUnits - savedUnits).clamp(0, targetUnits);
  final DateTime? targetDate, reachedDate;
  final bool paused;
  bool get active => !paused && !completed;

  Goal withProgress({int? saved, bool? paused, DateTime? reachedDate}) => Goal(
    id: id,
    workspaceId: workspaceId,
    title: title,
    savedPaise: isGold ? savedPaise : saved ?? savedPaise,
    targetGoldMg: targetGoldMg,
    savedGoldMg: isGold ? saved ?? savedGoldMg : savedGoldMg,
    targetPaise: targetPaise,
    detail: detail,
    icon: icon,
    targetDate: targetDate,
    paused: paused ?? this.paused,
    reachedDate: reachedDate ?? this.reachedDate,
  );

  int? weeklyTargetPaise(DateTime today) {
    if (isGold || !active || targetDate == null) return null;
    final date = targetDate!;
    final days = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    if (days < 0) return null;
    final weeks = days == 0 ? 1 : (days + 6) ~/ 7;
    return (remainingPaise + weeks - 1) ~/ weeks;
  }

  double get progress =>
      targetUnits <= 0 ? 0 : (savedUnits / targetUnits).clamp(0, 1).toDouble();
  bool get completed =>
      reachedDate != null || (targetUnits > 0 && savedUnits >= targetUnits);
  int get remainingPaise => targetPaise <= 0
      ? 0
      : (targetPaise - savedPaise).clamp(0, targetPaise).toInt();
}

class MonthSummary {
  const MonthSummary(this.incomePaise, this.expensePaise);
  final int incomePaise, expensePaise;
  int get savedPaise => incomePaise - expensePaise;
  double get savingsRate => incomePaise == 0 ? 0 : savedPaise / incomePaise;
}

/// Totals for one month. Transfers (e.g. card repayments) are excluded, and
/// shared expenses count only the viewer's share.
MonthSummary summarize(Iterable<LedgerTransaction> tx, DateTime month) {
  var income = 0, expense = 0;
  final entries = rereadable(tx);
  final shares = expenseShares(entries);
  for (final t in entries) {
    if (t.date.year != month.year || t.date.month != month.month) continue;
    if (t.kind == TransactionKind.income) income += t.amountPaise;
    income += t.depositPayoutInterestPaise;
    expense += shares[t] ?? 0;
  }
  return MonthSummary(income, expense);
}

/// Net worth from opening balances plus every posting to asset or
/// liability accounts in scope.
int netWorth(Iterable<LedgerAccount> accounts, Iterable<LedgerTransaction> tx) {
  final ids = {
    for (final a in accounts)
      if (a.kind == AccountKind.asset || a.kind == AccountKind.liability) a.id,
  };
  var total = accounts
      .where((a) => ids.contains(a.id))
      .fold<int>(0, (s, a) => s + a.openingPaise);
  if (tx is RecordList) {
    return ids.fold(total, (sum, id) => sum + tx.changeOf(id));
  }
  for (final t in tx) {
    for (final p in t.postings) {
      if (ids.contains(p.accountId)) total += p.amountPaise;
    }
  }
  return total;
}

/// Latest posted transfer from a bank account into this credit card.
({DateTime date, int amountPaise})? latestCardPayment(
  LedgerAccount card,
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions, {
  required DateTime asOf,
}) {
  final bankIds = {
    for (final account in accounts)
      if (account.kind == AccountKind.asset && account.icon == 'bank')
        account.id,
  };
  ({DateTime date, int amountPaise})? latest;
  for (final transaction in transactions) {
    if (transaction.kind != TransactionKind.transfer ||
        transaction.date.isAfter(asOf) ||
        (latest != null && !transaction.date.isAfter(latest.date))) {
      continue;
    }
    var bankDebit = 0;
    var cardCredit = 0;
    for (final posting in transaction.postings) {
      if (posting.accountId == card.id) cardCredit += posting.amountPaise;
      if (bankIds.contains(posting.accountId)) bankDebit -= posting.amountPaise;
    }
    if (bankDebit > 0 && cardCredit > 0) {
      latest = (
        date: transaction.date,
        amountPaise: cardCredit < bankDebit ? cardCredit : bankDebit,
      );
    }
  }
  return latest;
}

/// One account's balance: its opening balance plus every posting to it.
int accountBalance(LedgerAccount account, Iterable<LedgerTransaction> tx) =>
    tx is RecordList
    ? account.openingPaise + tx.changeOf(account.id)
    : tx.fold<int>(
        account.openingPaise,
        (sum, t) =>
            sum +
            t.postings
                .where((p) => p.accountId == account.id)
                .fold<int>(0, (s, p) => s + p.amountPaise),
      );

/// The balance at the end of [day], leaving out records dated after it.
int accountBalanceOn(
  LedgerAccount account,
  Iterable<LedgerTransaction> tx,
  DateTime day,
) {
  final next = DateTime(day.year, day.month, day.day + 1);
  return accountBalance(account, tx.where((t) => t.date.isBefore(next)));
}

/// A visibility check for presentation only, never a substitute for backend rules.
bool canSeeTransaction({
  required String viewerId,
  required String ownerId,
  required Visibility visibility,
}) => viewerId == ownerId || visibility == Visibility.shared;

abstract interface class LedgerReader {
  List<LedgerTransaction> transactionsFor(String workspaceId);
  List<LedgerAccount> accountsFor(String workspaceId);
  List<Goal> goalsFor(String workspaceId);
  List<Settlement> get settlements;
}

abstract interface class LedgerRepository implements LedgerReader {
  void addTransaction(LedgerTransaction transaction);
  void addSettlement(Settlement settlement);
  void addAccount(LedgerAccount account);
  void updateAccount(LedgerAccount account);
  void removeAccount(LedgerAccount account);
  void addGoal(Goal goal);
  void updateGoal(Goal goal);
  void removeGoal(Goal goal);
  void removeTransaction(String space, String id);
}
