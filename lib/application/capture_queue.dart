import '../domain/money_message.dart';
import '../domain/payment_capture.dart';

/// Wait this long after the first message for a second source to merge
/// before prompting, unless both sources have already arrived.
const captureMergeWindow = Duration(seconds: 8);

/// Messages older than this go straight to the inbox without a heads-up.
const captureHeadsUpLimit = Duration(hours: 24);

/// What [CaptureQueue.ingest] did with a message.
enum IngestResult { added, merged, possibleDuplicate, ignored }

/// The on-device queue that turns parsed bank SMS and payment-app
/// notifications into one capture per payment.
///
/// Pure Dart: storage, notifications and the ledger write sit around it.
class CaptureQueue {
  CaptureQueue({
    Iterable<PaymentCapture> captures = const [],
    Map<String, String> appLinkedAccounts = const {},
    String Function()? newId,
  }) : _captures = {for (final c in captures) c.id: c},
       _appLinkedAccounts = {...appLinkedAccounts},
       _newId = newId ?? _counterIds();

  final Map<String, PaymentCapture> _captures;
  final Map<String, String> _appLinkedAccounts;
  final String Function() _newId;

  List<PaymentCapture> get captures =>
      _captures.values.toList()..sort((a, b) => b.txnTime.compareTo(a.txnTime));

  PaymentCapture? operator [](String id) => _captures[id];

  /// The account each payment app last paid from, learned when an app
  /// notification merges with a bank SMS that names the account.
  Map<String, String> get appLinkedAccounts =>
      Map.unmodifiable(_appLinkedAccounts);

  /// Adds [message] to the queue: merges it with the capture it repeats,
  /// flags a possible duplicate when that is unclear, or adds a new one.
  ({IngestResult result, PaymentCapture? capture}) ingest(
    ParsedMoneyMessage message, {
    bool possibleRepost = false,
  }) {
    if (message.isUnparsed && message.upiRef == null) {
      return (result: IngestResult.ignored, capture: null);
    }
    PaymentCapture? ambiguousWith;
    // Keep Android reposts for review regardless of when the first alert arrived.
    final known = possibleRepost ? const <PaymentCapture>[] : captures;
    for (final existing in [
      // The same reference decides before a similar amount and time.
      for (final c in known)
        if (!c.possibleRepost &&
            message.upiRef != null &&
            c.upiRef == message.upiRef)
          c,
      ...known,
    ]) {
      if (existing.status == CaptureStatus.notPayment ||
          (existing.possibleRepost &&
              (message.upiRef == null || existing.upiRef != message.upiRef))) {
        continue;
      }
      switch (relationTo(existing, message)) {
        case CaptureRelation.same:
          final merged = mergeCapture(existing, message);
          _captures[merged.id] = merged;
          return (result: IngestResult.merged, capture: merged);
        case CaptureRelation.ambiguous:
          ambiguousWith ??= existing;
        case CaptureRelation.none:
          break;
      }
    }
    var capture = PaymentCapture.fromMessage(_newId(), message).copyWith(
      possibleDuplicateOf: ambiguousWith?.id,
      possibleRepost: possibleRepost,
    );
    if (originalFor(capture, _captures.values) case final original?) {
      capture = capture.copyWith(linkedCaptureId: original.id);
    }
    _captures[capture.id] = capture;
    return (
      result: capture.needsDuplicateReview
          ? IngestResult.possibleDuplicate
          : IngestResult.added,
      capture: capture,
    );
  }

  /// Captures ready for a heads-up prompt now.
  ///
  /// A capture waits [captureMergeWindow] for its second source unless both
  /// have arrived. Captures older than [captureHeadsUpLimit] never prompt;
  /// they wait in the inbox.
  List<PaymentCapture> dueForPrompt(DateTime now) => [
    for (final c in captures.reversed)
      if (c.isPromptable &&
          c.promptedAt == null &&
          !c.needsDuplicateReview &&
          now.difference(c.txnTime) < captureHeadsUpLimit &&
          (c.mergedFrom.length > 1 ||
              now.difference(c.createdAt) >= captureMergeWindow))
        c,
  ];

  void markPrompted(String id, DateTime now) => _update(
    id,
    (c) => c.copyWith(
      promptedAt: c.promptedAt ?? now,
      remindedCount: c.promptedAt == null ? null : c.remindedCount + 1,
    ),
  );

  /// The "To categorise" inbox: open payments, newest first. Failed and
  /// pending payments and UPI Lite top-ups never show here.
  List<PaymentCapture> get inbox => [
    for (final c in captures)
      if (c.isPromptable) c,
  ];

  /// UPI Lite top-ups waiting to be recorded as a transfer.
  List<PaymentCapture> get pendingTopups => [
    for (final c in captures)
      if (c.isPendingTopup) c,
  ];

  void skip(String id) =>
      _update(id, (c) => c.copyWith(status: CaptureStatus.skipped));

  /// Marks a capture as not a payment (a misread promo, a test message).
  void notPayment(String id) =>
      _update(id, (c) => c.copyWith(status: CaptureStatus.notPayment));

  /// Puts a skipped or not-a-payment capture back in the inbox.
  void reopen(String id) => _update(
    id,
    (c) => c.status == CaptureStatus.recorded
        ? c
        : c.copyWith(status: CaptureStatus.pending),
  );

  /// Marks a capture recorded as [transactionId], learns the app's account,
  /// and closes a possible duplicate that the owner confirmed is the same.
  void record(String id, String transactionId, {String? accountId}) {
    final capture = _captures[id];
    if (capture == null) return;
    _captures[id] = capture.copyWith(
      status: CaptureStatus.recorded,
      transactionId: transactionId,
    );
    if (accountId != null && capture.source == CaptureSource.notification) {
      _appLinkedAccounts[capture.sourceApp] = accountId;
    }
  }

  /// Notes that [id] was saved without asking. The mark stays if the record is
  /// deleted, so the same payment is never saved by itself twice.
  void markAutoSaved(String id) =>
      _update(id, (c) => c.copyWith(autoSaved: true));

  /// The owner confirmed that [id] is a separate payment.
  void keepBoth(String id) =>
      _update(id, (c) => c.copyWith(clearDuplicate: true));

  /// A recorded transaction was deleted: its capture returns to the inbox.
  void onTransactionDeleted(String transactionId) {
    for (final c in _captures.values.toList()) {
      if (c.transactionId == transactionId) {
        _captures[c.id] = c.copyWith(
          status: CaptureStatus.pending,
          clearTransaction: true,
        );
      }
    }
  }

  /// The capture recorded as [transactionId], if any.
  PaymentCapture? forTransaction(String transactionId) {
    for (final c in _captures.values) {
      if (c.transactionId == transactionId) return c;
    }
    return null;
  }

  /// The transaction a refund capture should link to, through its original.
  String? refundTargetFor(String id) {
    final linked = _captures[id]?.linkedCaptureId;
    return linked == null ? null : _captures[linked]?.transactionId;
  }

  /// True when a statement line with this UPI reference is already captured.
  bool hasUpiRef(String ref) => _captures.values.any((c) => c.upiRef == ref);

  void _update(String id, PaymentCapture Function(PaymentCapture) change) {
    final capture = _captures[id];
    if (capture != null) _captures[id] = change(capture);
  }
}

String Function() _counterIds() {
  var next = 0;
  final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  return () => 'cap-$stamp-${next++}';
}
