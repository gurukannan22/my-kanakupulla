import 'money_message.dart';

/// Where a capture is in the record-it flow.
enum CaptureStatus { pending, recorded, skipped, notPayment, hiddenFailed }

enum AccountMatchConfidence { exact, likely, none }

/// Shown when an alert names nobody. It is never saved as the payee.
const unknownPayee = 'Unknown payee';

/// One payment seen on this device, possibly merged from several messages.
///
/// Only parsed fields live here. Raw message text is stored separately on the
/// device and never enters the book or its backup.
class PaymentCapture {
  const PaymentCapture({
    required this.id,
    required this.createdAt,
    required this.source,
    required this.sourceApp,
    required this.direction,
    required this.txnTime,
    this.amountPaise,
    this.payeeName,
    this.payeeVpa,
    this.bankCode,
    this.accountSuffix,
    this.viaCard = false,
    this.viaUpiLite = false,
    this.upiRef,
    this.merchantHint,
    this.mergedFrom = const [],
    this.status = CaptureStatus.pending,
    this.transactionId,
    this.promptedAt,
    this.remindedCount = 0,
    this.linkedCaptureId,
    this.possibleDuplicateOf,
    this.possibleRepost = false,
    this.autoSaved = false,
  });

  factory PaymentCapture.fromMessage(String id, ParsedMoneyMessage message) =>
      PaymentCapture(
        id: id,
        createdAt: message.receivedAt,
        source: message.source,
        sourceApp: message.sender,
        direction: message.direction,
        txnTime: message.receivedAt,
        amountPaise: message.amountPaise,
        payeeName: message.payeeName,
        payeeVpa: message.payeeVpa,
        bankCode: message.bankCode,
        accountSuffix: message.accountSuffix,
        viaCard: message.viaCard,
        viaUpiLite: message.viaUpiLite,
        upiRef: message.upiRef,
        merchantHint: message.merchantHint,
        mergedFrom: [message.source.name],
        status: message.direction.isOutcomeUnknown
            ? CaptureStatus.hiddenFailed
            : CaptureStatus.pending,
      );

  final String id;
  final DateTime createdAt, txnTime;
  final CaptureSource source;

  /// SMS sender ID or app package of the first message.
  final String sourceApp;
  final CaptureDirection direction;
  final int? amountPaise;
  final String? payeeName, payeeVpa, bankCode, accountSuffix, upiRef;
  final bool viaCard, viaUpiLite;
  final String? merchantHint;

  /// Sources merged into this capture, such as `['sms', 'notification']`.
  final List<String> mergedFrom;
  final CaptureStatus status;
  final String? transactionId;
  final DateTime? promptedAt;
  final int remindedCount;

  /// For a refund or reversal, the capture it pays back.
  final String? linkedCaptureId;

  /// Set when two captures may be one payment but cannot be merged safely.
  final String? possibleDuplicateOf;

  /// Android reused a notification key with identical text and a new time.
  final bool possibleRepost;

  bool get needsDuplicateReview =>
      possibleRepost || possibleDuplicateOf != null;

  /// Recorded without asking, because the payee is known and the amount small.
  final bool autoSaved;

  /// Dedup key: the UPI reference, else none (time-window matching applies).
  String? get dedupKey => upiRef == null ? null : 'upi:$upiRef';

  bool get isPromptable =>
      status == CaptureStatus.pending &&
      direction != CaptureDirection.liteTopup &&
      !direction.isOutcomeUnknown;

  /// Money moved into UPI Lite, waiting to be recorded as a transfer.
  bool get isPendingTopup =>
      status == CaptureStatus.pending &&
      direction == CaptureDirection.liteTopup;

  /// Payee name, else VPA, for display.
  String get payeeLabel =>
      payeeName ??
      payeeVpa ??
      (direction == CaptureDirection.liteTopup
          ? 'UPI Lite top-up'
          : unknownPayee);

  PaymentCapture copyWith({
    CaptureDirection? direction,
    int? amountPaise,
    String? payeeName,
    String? payeeVpa,
    String? bankCode,
    String? accountSuffix,
    bool? viaCard,
    bool? viaUpiLite,
    String? upiRef,
    String? merchantHint,
    DateTime? txnTime,
    List<String>? mergedFrom,
    CaptureStatus? status,
    String? transactionId,
    bool clearTransaction = false,
    DateTime? promptedAt,
    int? remindedCount,
    String? linkedCaptureId,
    String? possibleDuplicateOf,
    bool? possibleRepost,
    bool clearDuplicate = false,
    bool? autoSaved,
  }) => PaymentCapture(
    id: id,
    createdAt: createdAt,
    source: source,
    sourceApp: sourceApp,
    direction: direction ?? this.direction,
    txnTime: txnTime ?? this.txnTime,
    amountPaise: amountPaise ?? this.amountPaise,
    payeeName: payeeName ?? this.payeeName,
    payeeVpa: payeeVpa ?? this.payeeVpa,
    bankCode: bankCode ?? this.bankCode,
    accountSuffix: accountSuffix ?? this.accountSuffix,
    viaCard: viaCard ?? this.viaCard,
    viaUpiLite: viaUpiLite ?? this.viaUpiLite,
    upiRef: upiRef ?? this.upiRef,
    merchantHint: merchantHint ?? this.merchantHint,
    mergedFrom: mergedFrom ?? this.mergedFrom,
    status: status ?? this.status,
    transactionId: clearTransaction
        ? null
        : (transactionId ?? this.transactionId),
    promptedAt: promptedAt ?? this.promptedAt,
    remindedCount: remindedCount ?? this.remindedCount,
    linkedCaptureId: linkedCaptureId ?? this.linkedCaptureId,
    possibleDuplicateOf: clearDuplicate
        ? null
        : (possibleDuplicateOf ?? this.possibleDuplicateOf),
    possibleRepost: !clearDuplicate && (possibleRepost ?? this.possibleRepost),
    autoSaved: autoSaved ?? this.autoSaved,
  );

  /// Synced fields only: no raw text, sender text or balance.
  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'source': source.name,
    'sourceApp': sourceApp,
    'direction': direction.name,
    'txnTime': txnTime.toIso8601String(),
    if (amountPaise != null) 'amount': amountPaise,
    if (payeeName != null) 'payeeName': payeeName,
    if (payeeVpa != null) 'payeeVpa': payeeVpa,
    if (bankCode != null) 'bank': bankCode,
    if (accountSuffix != null) 'suffix': accountSuffix,
    if (viaCard) 'card': true,
    if (viaUpiLite) 'lite': true,
    if (upiRef != null) 'upiRef': upiRef,
    if (merchantHint != null) 'hint': merchantHint,
    'mergedFrom': mergedFrom,
    'status': status.name,
    if (transactionId != null) 'transactionId': transactionId,
    if (promptedAt != null) 'promptedAt': promptedAt!.toIso8601String(),
    if (remindedCount > 0) 'reminded': remindedCount,
    if (linkedCaptureId != null) 'linked': linkedCaptureId,
    if (possibleDuplicateOf != null) 'maybeDuplicate': possibleDuplicateOf,
    if (possibleRepost) 'possibleRepost': true,
    if (autoSaved) 'autoSaved': true,
  };

  static PaymentCapture? fromJson(Object? json) {
    if (json is! Map) return null;
    T? pick<T>(String key) => json[key] is T ? json[key] as T : null;
    DateTime? date(String key) =>
        json[key] is String ? DateTime.tryParse(json[key] as String) : null;
    E? byName<E extends Enum>(List<E> values, String key) {
      final name = pick<String>(key);
      for (final value in values) {
        if (value.name == name) return value;
      }
      return null;
    }

    final id = pick<String>('id');
    final created = date('createdAt');
    final txnTime = date('txnTime');
    final source = byName(CaptureSource.values, 'source');
    final direction = byName(CaptureDirection.values, 'direction');
    final sourceApp = pick<String>('sourceApp');
    if (id == null ||
        created == null ||
        txnTime == null ||
        source == null ||
        direction == null ||
        sourceApp == null) {
      return null;
    }
    return PaymentCapture(
      id: id,
      createdAt: created,
      source: source,
      sourceApp: sourceApp,
      direction: direction,
      txnTime: txnTime,
      amountPaise: pick<int>('amount'),
      payeeName: pick<String>('payeeName'),
      payeeVpa: pick<String>('payeeVpa'),
      bankCode: pick<String>('bank'),
      accountSuffix: pick<String>('suffix'),
      viaCard: pick<bool>('card') ?? false,
      viaUpiLite: pick<bool>('lite') ?? false,
      upiRef: pick<String>('upiRef'),
      merchantHint: pick<String>('hint'),
      mergedFrom: [
        for (final item in pick<List>('mergedFrom') ?? const [])
          if (item is String) item,
      ],
      status: byName(CaptureStatus.values, 'status') ?? CaptureStatus.pending,
      transactionId: pick<String>('transactionId'),
      promptedAt: date('promptedAt'),
      remindedCount: pick<int>('reminded') ?? 0,
      linkedCaptureId: pick<String>('linked'),
      possibleDuplicateOf: pick<String>('maybeDuplicate'),
      possibleRepost: pick<bool>('possibleRepost') ?? false,
      autoSaved: pick<bool>('autoSaved') ?? false,
    );
  }
}

/// Messages about one payment arrive within this window when no UPI
/// reference ties them together.
const dedupWindow = Duration(minutes: 5);

/// Bank mail often arrives later than the SMS or app alert.
const mailDedupWindow = Duration(minutes: 30);

/// Refunds and reversals link to a payment from up to this long before.
const refundLinkWindow = Duration(days: 7);

/// How an incoming message relates to an existing capture.
enum CaptureRelation {
  /// Unrelated payment.
  none,

  /// Same payment: merge into the existing capture.
  same,

  /// Might be the same payment, but merging could lose a real one.
  ambiguous,
}

bool _sameKind(CaptureDirection a, CaptureDirection b) {
  if (a == b) return true;
  // A pending or failed message is upgraded by its definitive outcome.
  if (a.isOutcomeUnknown || b.isOutcomeUnknown) {
    final other = a.isOutcomeUnknown ? b : a;
    return other.isOutflow || other.isOutcomeUnknown;
  }
  return (a.isOutflow && b.isOutflow);
}

bool _compatible(String? a, String? b) => a == null || b == null || a == b;

bool _suffixCompatible(String? a, String? b) =>
    a == null || b == null || a.endsWith(b) || b.endsWith(a);

/// Whether [message] is the same payment as [capture].
///
/// UPI references decide when both have one. Otherwise the same amount,
/// direction and compatible account within [dedupWindow] means the same
/// payment when the messages came from different sources (bank SMS and app
/// notification). Two messages from the same source without references are
/// [CaptureRelation.ambiguous]: they may be two real payments.
CaptureRelation relationTo(PaymentCapture capture, ParsedMoneyMessage message) {
  if (!_sameKind(capture.direction, message.direction)) {
    return CaptureRelation.none;
  }
  if (capture.upiRef != null && message.upiRef != null) {
    return capture.upiRef == message.upiRef
        ? CaptureRelation.same
        : CaptureRelation.none;
  }
  if (capture.amountPaise == null ||
      message.amountPaise == null ||
      capture.amountPaise != message.amountPaise) {
    return CaptureRelation.none;
  }
  final gap = capture.txnTime.difference(message.receivedAt).abs();
  final viaMail =
      message.source == CaptureSource.mail ||
      capture.mergedFrom.contains(CaptureSource.mail.name);
  if (gap > (viaMail ? mailDedupWindow : dedupWindow)) {
    return CaptureRelation.none;
  }
  if (!_suffixCompatible(capture.accountSuffix, message.accountSuffix) ||
      !_compatible(capture.bankCode, message.bankCode)) {
    return CaptureRelation.none;
  }
  if (capture.payeeVpa != null &&
      message.payeeVpa != null &&
      capture.payeeVpa != message.payeeVpa) {
    return CaptureRelation.none;
  }
  final sameSource = capture.mergedFrom.contains(message.source.name);
  return sameSource ? CaptureRelation.ambiguous : CaptureRelation.same;
}

/// Merges [message] into [capture], keeping the richer field from each.
///
/// The bank SMS usually knows the account; the app notification usually
/// knows a cleaner payee name, so a notification's name wins.
PaymentCapture mergeCapture(
  PaymentCapture capture,
  ParsedMoneyMessage message,
) {
  final definitive =
      capture.direction.isOutcomeUnknown && !message.direction.isOutcomeUnknown;
  final fromNotification = message.source == CaptureSource.notification;
  return capture.copyWith(
    direction: definitive ? message.direction : null,
    amountPaise: capture.amountPaise ?? message.amountPaise,
    payeeName: fromNotification
        ? (message.payeeName ?? capture.payeeName)
        : (capture.payeeName ?? message.payeeName),
    payeeVpa: capture.payeeVpa ?? message.payeeVpa,
    bankCode: capture.bankCode ?? message.bankCode,
    accountSuffix:
        (message.accountSuffix?.length ?? 0) >
            (capture.accountSuffix?.length ?? 0)
        ? message.accountSuffix
        : capture.accountSuffix,
    viaCard: capture.viaCard || message.viaCard,
    viaUpiLite: capture.viaUpiLite || message.viaUpiLite,
    upiRef: capture.upiRef ?? message.upiRef,
    merchantHint: capture.merchantHint ?? message.merchantHint,
    txnTime: message.receivedAt.isBefore(capture.txnTime)
        ? message.receivedAt
        : null,
    mergedFrom: {...capture.mergedFrom, message.source.name}.toList(),
    status: definitive && capture.status == CaptureStatus.hiddenFailed
        ? CaptureStatus.pending
        : null,
  );
}

/// The payment a refund or reversal pays back: same UPI reference, else the
/// same payee and amount within [refundLinkWindow] before it.
PaymentCapture? originalFor(
  PaymentCapture refund,
  Iterable<PaymentCapture> captures,
) {
  if (!refund.direction.isInflow ||
      refund.direction == CaptureDirection.credit) {
    return null;
  }
  PaymentCapture? best;
  for (final candidate in captures) {
    if (candidate.id == refund.id || !candidate.direction.isOutflow) continue;
    if (refund.upiRef != null && candidate.upiRef == refund.upiRef) {
      return candidate;
    }
    final age = refund.txnTime.difference(candidate.txnTime);
    if (age.isNegative || age > refundLinkWindow) continue;
    if (candidate.amountPaise != refund.amountPaise) continue;
    final samePayee =
        (refund.payeeVpa != null && refund.payeeVpa == candidate.payeeVpa) ||
        (refund.payeeName != null &&
            payeeKey(name: refund.payeeName) ==
                payeeKey(name: candidate.payeeName));
    if (!samePayee) continue;
    if (best == null || candidate.txnTime.isAfter(best.txnTime)) {
      best = candidate;
    }
  }
  return best;
}

/// The key payee rules use: the VPA when known, else the normalised name.
String? payeeKey({String? vpa, String? name}) {
  final v = vpa?.trim().toLowerCase();
  if (v != null && v.isNotEmpty) return v;
  final n = name?.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  return n == null || n.isEmpty ? null : n;
}
