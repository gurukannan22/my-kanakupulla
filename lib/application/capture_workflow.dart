part of 'app_controller.dart';

/// Saving waiting payments without opening the entry form: one tap from the
/// To review list, all ready ones at once, or by itself for small payments to
/// payees the owner has already saved the same way.
mixin _CaptureWorkflow on _BookState {
  /// Largest payment, in paise, saved without asking. Null keeps it off.
  int? get captureAutoSaveLimit => _captureAutoSaveLimit;

  void setCaptureAutoSaveLimit(int? paise) {
    _captureAutoSaveLimit = paise == null || paise <= 0 ? null : paise;
    _notifyDurable();
  }

  /// Payments waiting for the owner, newest first.
  /// UPI Lite top-ups wait here too, as transfers.
  List<PaymentCapture> get capturesToReview =>
      [...captureQueue.inbox, ...captureQueue.pendingTopups]
        ..sort((a, b) => b.txnTime.compareTo(a.txnTime));

  /// When each bank's mail was last read, by bank code, newest first.
  Map<String, DateTime> get lastBankMail {
    final last = <String, DateTime>{};
    for (final c in captureQueue.captures) {
      final bank = c.bankCode;
      if (bank == null || !c.mergedFrom.contains(CaptureSource.mail.name)) {
        continue;
      }
      last.putIfAbsent(bank, () => c.txnTime);
    }
    return last;
  }

  /// Saves the payments whose category was picked on the pop-up, by prompt
  /// key. One that still needs an account, or that is not a plain expense,
  /// stays in the list with the picked category. Returns the saved records.
  List<String> applyCaptureChoices(Map<String, String> categoryByKey) {
    final saved = <String>[];
    for (final MapEntry(:key, value: category) in categoryByKey.entries) {
      final id = _captureByPromptKey[key];
      final capture = id == null ? null : captureQueue[id];
      if (capture == null ||
          capture.status != CaptureStatus.pending ||
          category.trim().isEmpty) {
        continue;
      }
      _pickedCategories[capture.id] = category.trim();
      final draft = captureDraft(capture.id);
      if (draft == null ||
          draft.kind != TransactionKind.expense ||
          draft.refundOf != null ||
          capture.needsDuplicateReview) {
        continue;
      }
      if (saveCapture(capture.id) case final record?) saved.add(record);
    }
    if (categoryByKey.isNotEmpty) _notifyListeners();
    return saved;
  }

  /// What the pop-up needs to suggest a category while the app is closed:
  /// known payees with their category, the best guess first, and the
  /// categories used most. It never holds amounts or accounts.
  CaptureHints captureHints() =>
      buildCaptureHints(_repo.transactionsFor('me'), payeeRules.values);

  /// Payments saved without asking in the last two weeks, newest first.
  List<PaymentCapture> autoSavedCaptures(DateTime now) => [
    for (final c in captureQueue.captures)
      if (c.autoSaved &&
          c.status == CaptureStatus.recorded &&
          now.difference(c.txnTime) < const Duration(days: 14))
        c,
  ];

  /// Whether [draft] has everything a record needs. Repayments always open
  /// the form, because the owner picks the debt or split they settle.
  static bool _complete(CaptureDraft draft) => switch (draft.kind) {
    TransactionKind.repayment => false,
    TransactionKind.transfer =>
      draft.accountId != null &&
          draft.toAccountId != null &&
          draft.accountId != draft.toAccountId,
    _ => draft.accountId != null && draft.category.trim().isNotEmpty,
  };

  CaptureDraft? _draftWith(String id, String? category, String? accountId) {
    final d = captureDraft(id);
    if (d == null) return null;
    return (
      captureId: d.captureId,
      payee: d.payee,
      kind: d.kind,
      amountPaise: d.amountPaise,
      date: d.date,
      category: category ?? d.category,
      categoryPicked:
          (category != null && category.trim().isNotEmpty) || d.categoryPicked,
      categories: d.categories,
      accountId: accountId ?? d.accountId,
      toAccountId: d.toAccountId,
      refundOf: d.refundOf,
      always: d.always,
    );
  }

  /// Whether [saveCapture] with the same arguments would record [id].
  bool canSaveCapture(String id, {String? category, String? accountId}) {
    final draft = _draftWith(id, category, accountId);
    return draft != null && _complete(draft);
  }

  /// Records a waiting payment as suggested, with [category] or [accountId]
  /// in place of the suggestion. Returns the new record's id, or null when
  /// something is still missing.
  String? saveCapture(String id, {String? category, String? accountId}) {
    final draft = _draftWith(id, category, accountId);
    if (draft == null || !_complete(draft)) return null;
    final names = {for (final a in activeAccountsFor('me')) a.id: a.name};
    final account = names[draft.accountId];
    if (account == null) return null;
    final paise = draft.amountPaise;
    final transfer = draft.kind == TransactionKind.transfer;
    if (transfer && names[draft.toAccountId] == null) return null;
    final inflow =
        draft.kind == TransactionKind.income || draft.refundOf != null;
    final other = switch (draft.kind) {
      TransactionKind.transfer => draft.toAccountId!,
      TransactionKind.income => 'income',
      _ => 'expense',
    };
    var stamp = DateTime.now().microsecondsSinceEpoch;
    while (transactions.any((t) => t.id == 'u$stamp')) {
      stamp++;
    }
    final record = LedgerTransaction(
      id: 'u$stamp',
      workspaceId: 'me',
      refundOf: draft.refundOf,
      title: transfer ? 'Transfer' : draft.payee,
      payee: transfer || draft.payee == unknownPayee ? null : draft.payee,
      date: draft.date,
      kind: draft.kind,
      category: transfer ? 'Transfer' : draft.category.trim(),
      accountLabel: transfer
          ? '$account → ${names[draft.toAccountId]}'
          : account,
      visibility: Visibility.private,
      postings: [
        Posting(draft.accountId!, inflow ? paise : -paise),
        Posting(other, inflow ? -paise : paise),
      ],
    );
    return recordCapture(id, record, categoryChosen: draft.categoryPicked)
        ? record.id
        : null;
  }

  /// Deletes records made from captures, which puts the payments back in the
  /// To review list.
  void undoSavedCaptures(Iterable<String> transactionIds) {
    for (final id in transactionIds.toList()) {
      final record = _repo
          .transactionsFor('me')
          .where((t) => t.id == id)
          .firstOrNull;
      if (record != null) revise(record, null);
    }
  }

  void skipCapture(String id) {
    captureQueue.skip(id);
    _notifyDurable();
  }

  void reopenCapture(String id) {
    captureQueue.reopen(id);
    _notifyDurable();
  }

  void keepBothCaptures(String id) {
    captureQueue.keepBoth(id);
    _notifyDurable();
  }

  /// Whether [capture] can be saved without asking: a small plain expense to
  /// a payee saved the same way three times, or always, with a known account.
  bool _autoSavable(PaymentCapture capture) {
    final limit = _captureAutoSaveLimit;
    final amount = capture.amountPaise;
    if (limit == null ||
        amount == null ||
        amount > limit ||
        capture.autoSaved ||
        capture.direction.isInflow ||
        capture.needsDuplicateReview ||
        capture.id == _captureRequest) {
      return false;
    }
    final rule = ruleFor(capture, payeeRules);
    if (rule == null || !(rule.pinned || rule.offerAutoRecord)) return false;
    final draft = captureDraft(capture.id);
    if (draft == null ||
        draft.kind != TransactionKind.expense ||
        draft.refundOf != null ||
        draft.category != rule.category) {
      return false;
    }
    // A mail's sender name can be faked, so mail alone also has to name the
    // bank account the owner added.
    if (capture.mergedFrom.every((s) => s == CaptureSource.mail.name)) {
      final match = matchAccount(capture, activeAccountsFor('me'));
      if (match.confidence != AccountMatchConfidence.exact) return false;
    }
    return _complete(draft);
  }

  /// Saves the waiting payments that need no question. Returns how many.
  int autoSaveCaptures() {
    if (_captureAutoSaveLimit == null) return 0;
    var saved = 0;
    for (final capture in captureQueue.inbox) {
      if (!_autoSavable(capture)) continue;
      if (saveCapture(capture.id) == null) continue;
      captureQueue.markAutoSaved(capture.id);
      saved++;
    }
    if (saved > 0) _notifyDurable();
    return saved;
  }
}
