import 'planned_payment.dart';
import 'spent_for.dart';

enum PlanType {
  bill,

  /// Legacy shopping checklist type, migrated automatically to [ListType.shopping].
  shopping,
  warranty,
  investment,
  loan,
  card,
  template,
  rule,
  receipt,
}

class PlannerItem {
  const PlannerItem({
    required this.id,
    required this.workspace,
    required this.type,
    required this.title,
    this.amount = 0,
    this.date,
    this.note = '',
    this.account = '',
    this.destinationAccount = '',
    this.interval = 0,
    this.anchorDay = 0,
    this.done = false,
    this.autoPost = false,
    this.attachment,
    this.recordId,
    this.cycleStart,
    this.basis = 0,
    this.spentFor,
    this.payment = const PlannedPayment(),
  });
  final String id, workspace, title, note, account, destinationAccount;
  bool get isTransfer => type == PlanType.bill && destinationAccount.isNotEmpty;
  // A confirmed card destination, not the generic account on older plans.
  String? get repaymentCardId =>
      type == PlanType.card && destinationAccount.isNotEmpty
      ? destinationAccount
      : null;

  /// New valuations use the existing done field for explicit confirmation.
  /// Older values are still read using their dated ledger balance.
  bool get tracksValuationApplication =>
      type == PlanType.investment && id.startsWith('valuation-');

  final PlanType type;
  final int amount, interval, anchorDay, basis;
  final DateTime? date;
  final bool done, autoPost;
  final String? attachment, recordId, spentFor;
  final DateTime? cycleStart;
  final PlannedPayment payment;
  String? get linkedListId => payment.linkedListId;
  bool get repeats =>
      payment.preset != PaymentPreset.fd &&
      (interval > 0 || payment.everyDays > 0 || payment.stock != null);

  PlannerItem once() {
    if (interval == 0 &&
        payment.everyDays == 0 &&
        payment.paymentsLeft == null &&
        payment.endDate == null) {
      return this;
    }
    return PlannerItem.fromJson({
      ...toJson(),
      'interval': 0,
      'payment': PlannedPayment(
        preset: payment.preset,
        variableAmount: payment.variableAmount,
      ).toJson(),
    });
  }

  /// Moves to the next date. [paidOn] matters for a refill, which is counted
  /// from the day it was bought, and for a late recharge, whose validity starts
  /// on the day it was paid.
  PlannerItem advance({DateTime? paidOn}) {
    final d = date;
    final repeating = d != null && repeats;
    final stock = payment.stock?.refilled(paidOn ?? d ?? DateTime.now());
    final late =
        d != null &&
        paidOn != null &&
        payment.preset.startsWhenPaid &&
        paymentDay(paidOn).isAfter(paymentDay(d));
    final from = late ? DateTime(paidOn.year, paidOn.month, paidOn.day) : d;
    final effectiveAnchor = late
        ? paidOn.day
        : anchorDay == 0 && d != null
        ? d.day
        : anchorDay;
    final next = !repeating || from == null
        ? d
        : stock != null
        ? stock.reorderOn
        : payment.everyDays > 0
        ? DateTime(from.year, from.month, from.day + payment.everyDays)
        : nextMonth(from, interval, effectiveAnchor);
    final remaining = payment.afterPayment().copyWith(stock: stock);
    final ends = remaining.endDate;
    final exhausted =
        remaining.paymentsLeft == 0 ||
        (ends != null &&
            next != null &&
            paymentDay(next).isAfter(paymentDay(ends)));
    return PlannerItem(
      id: id,
      workspace: workspace,
      type: type,
      title: title,
      amount: amount,
      date: exhausted ? d : next,
      note: note,
      account: account,
      destinationAccount: destinationAccount,
      interval: interval,
      anchorDay: repeating ? effectiveAnchor : anchorDay,
      done: exhausted || (!repeating && !done),
      autoPost: autoPost,
      basis: basis,
      payment: remaining,
      attachment: attachment,
      recordId: recordId,
      cycleStart: cycleStart,
      spentFor: spentFor,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'space': workspace,
    'type': type.name,
    'title': title,
    'amount': amount,
    'date': date?.toIso8601String(),
    'note': note,
    'account': account,
    if (destinationAccount.isNotEmpty) 'destinationAccount': destinationAccount,
    'interval': interval,
    'anchor': anchorDay,
    'done': done,
    'autoPost': autoPost,
    'basis': basis,
    'attachment': attachment,
    'recordId': recordId,
    'cycleStart': cycleStart?.toIso8601String(),
    if (spentFor != null) 'spentFor': spentFor,
    if (!payment.isDefault) 'payment': payment.toJson(),
  };
  factory PlannerItem.fromJson(Map<String, dynamic> j) => PlannerItem(
    id: (j['id'] ?? '').toString(),
    workspace: (j['space'] ?? 'me').toString(),
    type: PlanType.values.firstWhere(
      (t) => t.name == j['type'],
      orElse: () => PlanType.bill,
    ),
    title: (j['title'] ?? '').toString(),
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    date: DateTime.tryParse((j['date'] ?? '').toString()),
    note: (j['note'] ?? '').toString(),
    account: (j['account'] ?? '').toString(),
    destinationAccount: (j['destinationAccount'] ?? '').toString(),
    interval: (j['interval'] as num?)?.toInt() ?? 0,
    anchorDay: (j['anchor'] as num?)?.toInt() ?? 0,
    done: j['done'] == true,
    autoPost: j['autoPost'] == true,
    basis: (j['basis'] as num?)?.toInt() ?? 0,
    attachment: j['attachment'] as String?,
    recordId: j['recordId'] as String?,
    cycleStart: DateTime.tryParse((j['cycleStart'] ?? '').toString()),
    spentFor: normalizeSpentFor(j['spentFor'] as String?),
    payment: PlannedPayment.fromJson(j['payment']),
  );
}

DateTime nextMonth(DateTime from, int months, int anchorDay) {
  final last = DateTime(from.year, from.month + months + 1, 0);
  return DateTime(last.year, last.month, anchorDay.clamp(1, last.day));
}
