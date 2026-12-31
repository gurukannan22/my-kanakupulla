part of 'app_controller.dart';

mixin _ImportReview on _BookState {
  String _importKey(String id, String accountId) {
    final prefix = 'import-$accountId-';
    return id.startsWith(prefix) ? id.substring(prefix.length) : id;
  }

  bool _hasEvidence(
    LedgerTransaction record,
    String accountId, {
    required bool sms,
  }) {
    bool sameKind(String id) =>
        _importKey(id, accountId).startsWith('sms-') == sms;
    final ownsRow =
        record.id.startsWith('import-$accountId-') && sameKind(record.id);
    return ownsRow ||
        matchedImports.entries.any(
          (entry) =>
              entry.value == record.id &&
              !entry.key.startsWith('sms-ref-') &&
              sameKind(entry.key) &&
              (!entry.key.startsWith('import-') ||
                  entry.key.startsWith('import-$accountId-')),
        );
  }

  bool _eligibleImportRecord(
    LedgerTransaction record,
    String accountId, {
    required bool sms,
  }) =>
      record.workspaceId == 'me' &&
      record.visibility == Visibility.private &&
      record.balanceAdjustmentPaise == null &&
      (!record.postings.any((posting) => posting.accountId == 'equity') ||
          record.kind == TransactionKind.repayment) &&
      record.postings.any((posting) => posting.accountId == accountId) &&
      !_hasEvidence(record, accountId, sms: sms);

  List<LedgerTransaction> exactImportCandidates(
    StatementLine line,
    LedgerAccount account, {
    required bool sms,
  }) {
    final date = line.date.toLocal();
    return _repo.transactionsFor('me').where((record) {
      final recorded = record.date.toLocal();
      return _eligibleImportRecord(record, account.id, sms: sms) &&
          record.postings.any(
            (posting) =>
                posting.accountId == account.id &&
                posting.amountPaise == line.signed,
          ) &&
          recorded.year == date.year &&
          recorded.month == date.month &&
          recorded.day == date.day;
    }).toList();
  }

  // Keep existing import IDs stable. Store the referenced row's amount and
  // a one-way content signature separately from the ledger's editable fields.
  String _statementEvidencePrefix(String id) => '$id:evidence:';

  void _rememberStatementEvidence(
    StatementLine line,
    String id,
    String recordId,
  ) {
    final signature = line.referenceFingerprint;
    if (!line.hasStatementReference || signature == null) return;
    final digest = statementOverlapDigest(signature);
    matchedImports['${_statementEvidencePrefix(id)}${line.signed}:$digest'] =
        recordId;
  }

  // Older directly added and corrected rows can still have their original
  // statement evidence in the activity log, keyed by the exact bank ID.
  Iterable<({DateTime date, String title, int amount})>
  _legacyStatementEvidence(String id, String accountId) sync* {
    for (final event in history.reversed) {
      final action = event['action'];
      if (event['id'] != id ||
          !(action == 'Added' ||
              (action is String &&
                  action.startsWith('Statement evidence · ')))) {
        continue;
      }
      final date = DateTime.tryParse(event['date']?.toString() ?? '');
      final title = event['title'];
      final postings = event['postings'];
      if (date == null || title is! String || postings is! List) continue;
      for (final p in postings) {
        if (p is List && p.length == 2 && p[0] == accountId && p[1] is int) {
          yield (date: date, title: title, amount: p[1] as int);
        }
      }
    }
  }

  bool hasStatementReferenceConflict(
    StatementLine line,
    LedgerAccount account,
  ) {
    if (!line.hasStatementReference) return false;
    final ownId = line.entry('me', account, '').id;
    if (!hasImportedRecord(ownId)) return false;
    final prefix = _statementEvidencePrefix(ownId);
    for (final key in matchedImports.keys) {
      if (key.startsWith(prefix)) {
        final amount = int.tryParse(
          key.substring(prefix.length).split(':').first,
        );
        if (amount != null) return amount != line.signed;
      }
    }
    final legacyEvidence = _legacyStatementEvidence(
      ownId,
      account.id,
    ).firstOrNull;
    if (legacyEvidence != null) return legacyEvidence.amount != line.signed;

    // Older linked rows may not have preserved the original bank amount.
    final recordId = matchedImports[ownId] ?? ownId;
    final record = _repo
        .transactionsFor('me')
        .where((t) => t.id == recordId)
        .firstOrNull;
    if (record == null) return false;
    return !record.postings.any(
      (p) => p.accountId == account.id && p.amountPaise == line.signed,
    );
  }

  static final _upiRef = RegExp(r'(?<!\d)\d{12}(?!\d)');

  Iterable<String> _upiRefs(StatementLine line) =>
      _upiRef.allMatches(line.description).map((m) => m[0]!);

  /// The record a payment alert already made for this statement row: the same
  /// UPI reference, account and signed amount. Null when there is none, so a
  /// refund that repeats the reference is still offered.
  LedgerTransaction? recordedFromAlert(
    StatementLine line,
    LedgerAccount account,
  ) {
    final ids = {
      for (final ref in _upiRefs(line)) ?matchedImports['upi-ref:$ref'],
    };
    if (ids.isEmpty) return null;
    return _repo
        .transactionsFor('me')
        .where(
          (t) =>
              ids.contains(t.id) &&
              t.postings.any(
                (p) =>
                    p.accountId == account.id && p.amountPaise == line.signed,
              ),
        )
        .firstOrNull;
  }

  /// A payment still waiting to be saved needs no saving once its statement
  /// row has a record.
  PaymentCapture? _closeWaitingCapture(StatementLine line, String recordId) {
    final refs = _upiRefs(line).toSet();
    if (refs.isEmpty) return null;
    for (final c in captureQueue.captures) {
      if (!refs.contains(c.upiRef) ||
          !(c.status == CaptureStatus.pending ||
              c.status == CaptureStatus.skipped) ||
          c.direction.isOutcomeUnknown ||
          c.direction.isInflow != line.signed > 0 ||
          c.amountPaise != line.signed.abs()) {
        continue;
      }
      matchedImports['capture:${c.id}'] = recordId;
      matchedImports.putIfAbsent('upi-ref:${c.upiRef}', () => recordId);
      captureQueue.record(c.id, recordId);
      return c;
    }
    return null;
  }

  bool addStatementLine(
    StatementLine line,
    LedgerAccount account,
    String source,
  ) {
    if (account.visibility != Visibility.private ||
        !_repo.accountsFor('me').any((a) => a.id == account.id)) {
      return false;
    }
    final record = line.entry('me', account, source);
    if (hasImportedRecord(record.id) ||
        recordedFromAlert(line, account) != null) {
      return false;
    }
    _rememberStatementEvidence(line, record.id, record.id);
    _closeWaitingCapture(line, record.id);
    addTransaction(record);
    return true;
  }

  final _skippedBeforeImport = <String, String>{};

  /// Adds every one of [lines] that has no record yet, as one change. Returns
  /// the new records' ids for [undoImport].
  List<String> addImportLines(
    Iterable<(StatementLine, LedgerAccount)> lines,
    String source, {
    required bool sms,
  }) {
    // Checked before any is added, so the records are read once.
    final chosen = <String>{};
    final ready = [
      for (final (line, account) in lines)
        if (sms
            ? _canUseSmsAccount(line, account) && !smsRecorded(line)
            : account.visibility == Visibility.private &&
                  _repo.accountsFor('me').any((a) => a.id == account.id) &&
                  recordedFromAlert(line, account) == null)
          if (line.entry('me', account, sms ? 'SMS' : source) case final record
              when !hasImportedRecord(record.id) && chosen.add(record.id))
            (line, record),
    ];
    _asOneChange(() {
      for (final (line, record) in ready) {
        if (sms) {
          _rememberSmsDelivery(line, record.id);
        } else {
          _rememberStatementEvidence(line, record.id, record.id);
          final capture = _closeWaitingCapture(line, record.id);
          if (capture != null && capture.status == CaptureStatus.skipped) {
            _skippedBeforeImport[record.id] = capture.id;
          }
        }
        addTransaction(record);
      }
    });
    return [for (final (_, record) in ready) record.id];
  }

  /// Takes back what [addImportLines] added, so the rows can be added again.
  /// Returns how many stayed because something else depends on them now.
  int undoImport(List<String> ids) => _asOneChange(() {
    final wanted = ids.toSet();
    var kept = 0;
    for (final record in [
      for (final t in _repo.transactionsFor('me'))
        if (wanted.contains(t.id)) t,
    ]) {
      try {
        final skipped = _skippedBeforeImport[record.id];
        final restoreSkip =
            skipped != null &&
            captureQueue[skipped]?.transactionId == record.id;
        revise(record, null);
        _skippedBeforeImport.remove(record.id);
        if (restoreSkip) captureQueue.skip(skipped);
      } on StateError {
        kept++;
      }
    }
    return kept;
  });

  /// Imports a positive credit statement line directly as a `Repayment` linked
  /// to an open `DebtKind.lent` debt.
  bool addStatementLineAsDebtRepayment(
    StatementLine line,
    LedgerAccount account,
    String source,
    Debt debt,
  ) {
    if (line.signed <= 0 ||
        debt.kind != DebtKind.lent ||
        debt.workspaceId != 'me' ||
        !(this as AppController).canRepay(debt, line.signed) ||
        account.visibility != Visibility.private ||
        !_repo.accountsFor('me').any((a) => a.id == account.id)) {
      return false;
    }
    final base = line.entry('me', account, source);
    if (hasImportedRecord(base.id) ||
        recordedFromAlert(line, account) != null) {
      return false;
    }
    final record = base.revised(
      kind: TransactionKind.repayment,
      category: 'Debt repayment',
      settlesDebtId: debt.id,
      postings: [
        Posting(account.id, line.signed),
        Posting('equity', -line.signed),
      ],
    );
    _rememberStatementEvidence(line, record.id, record.id);
    _closeWaitingCapture(line, record.id);
    addTransaction(record, categoryChosen: true);
    return (this as AppController).applyDebtRepaymentProgress(
      debt.id,
      line.signed,
      date: record.date,
    );
  }

  /// Imports a positive credit statement line as a `Repayment` settled against
  /// a Split list member owing money to `Me`.
  bool addStatementLineAsSplitRepayment(
    StatementLine line,
    LedgerAccount account,
    String source, {
    required AppList list,
    required ListMember fromMember,
    required ListMember toMe,
  }) {
    if (line.signed <= 0 ||
        !list.isSplit ||
        list.isLocked ||
        !toMe.isMe ||
        fromMember.id == toMe.id ||
        account.visibility != Visibility.private ||
        !_repo.accountsFor('me').any((a) => a.id == account.id)) {
      return false;
    }
    final base = line.entry('me', account, source);
    if (hasImportedRecord(base.id) ||
        recordedFromAlert(line, account) != null) {
      return false;
    }
    _rememberStatementEvidence(line, base.id, base.id);
    _closeWaitingCapture(line, base.id);
    final record = base.revised(
      kind: TransactionKind.repayment,
      category: 'Repayment',
      postings: [
        Posting(account.id, line.signed),
        Posting('equity', -line.signed),
      ],
    );
    addTransaction(record, categoryChosen: true);
    final payment = (this as AppController).recordSplitPayment(
      listId: list.id,
      fromMemberId: fromMember.id,
      toMemberId: toMe.id,
      amountPaise: line.signed,
      date: line.date,
      note: line.description,
      matchTransaction: record,
    );
    return payment != null;
  }

  // Warn about identical rows from different exports where at least one row
  // lacks a reference; two different explicit references are disambiguated.
  bool hasStatementOverlap(StatementLine line, LedgerAccount account) {
    final signature = line.overlapSignature;
    if (signature == null) return false;
    final ownId = line.entry('me', account, '').id;
    final scope = 'import-${account.id}-';
    final reference = line.hasStatementReference;
    final ownFile = reference ? null : line.key.split(':')[2];
    final digest = reference ? null : statementOverlapDigest(signature);
    final records = _repo.transactionsFor('me');
    final recordedReferences = <String>{};
    final legacyReferences = <String>{};
    for (final id in <String>[
      ...matchedImports.keys,
      ...records.map((record) => record.id),
    ]) {
      if (id == ownId || !id.startsWith(scope)) continue;
      final key = id.substring(scope.length);
      if ((key.startsWith('statement-v2:file:') &&
              key.split(':')[2] != ownFile &&
              key.endsWith(':$signature')) ||
          key.startsWith('$signature-')) {
        return true;
      }
      if (!reference && key.startsWith('statement-v2:reference:')) {
        final evidence = id.indexOf(':evidence:');
        if (evidence < 0) {
          legacyReferences.add(id);
        } else {
          recordedReferences.add(id.substring(0, evidence));
          if (key.endsWith(':$digest')) return true;
        }
      }
    }
    for (final id in legacyReferences.difference(recordedReferences)) {
      final legacyEvidence = _legacyStatementEvidence(
        id,
        account.id,
      ).firstOrNull;
      if (legacyEvidence != null) {
        if (statementFingerprint(
              legacyEvidence.date,
              legacyEvidence.title,
              legacyEvidence.amount,
            ) ==
            signature) {
          return true;
        }
        continue;
      }
      // A directly imported row may still have its bank date, description
      // and amount. Legacy matched rows without original bank evidence
      // cannot be inferred safely.
      final record = records.where((t) => t.id == id).firstOrNull;
      if (record != null &&
          record.postings.any(
            (p) =>
                p.accountId == account.id &&
                statementFingerprint(
                      record.date,
                      record.matchName,
                      p.amountPaise,
                    ) ==
                    signature,
          )) {
        return true;
      }
    }
    return false;
  }

  bool matchImportLine(
    StatementLine line,
    LedgerAccount account,
    LedgerTransaction record,
    String source, {
    required bool sms,
  }) {
    if ((sms && (!_canUseSmsAccount(line, account) || smsRecorded(line))) ||
        !exactImportCandidates(line, account, sms: sms).contains(record)) {
      return false;
    }
    return _matchImport(
      line.entry('me', account, source).id,
      record,
      source,
      accountId: account.id,
      sms: sms,
      line: line,
    );
  }

  bool matchImport(String key, LedgerTransaction record, String source) {
    final accountId = record.postings
        .where((p) => _repo.accountsFor('me').any((a) => a.id == p.accountId))
        .map((p) => p.accountId)
        .firstWhere(
          (id) => key.startsWith('import-$id-'),
          orElse: () => record.postings.first.accountId,
        );
    return _matchImport(
      key,
      record,
      source,
      accountId: accountId,
      sms: _importKey(key, accountId).startsWith('sms-'),
    );
  }

  bool _matchImport(
    String key,
    LedgerTransaction record,
    String source, {
    required String accountId,
    required bool sms,
    StatementLine? line,
  }) {
    if (!_eligibleImportRecord(record, accountId, sms: sms) ||
        !_repo.transactionsFor('me').contains(record) ||
        hasImportedRecord(key)) {
      return false;
    }
    matchedImports[key] = record.id;
    if (line != null) {
      if (sms) {
        _rememberSmsDelivery(line, record.id);
      } else {
        _rememberStatementEvidence(line, key, record.id);
        _closeWaitingCapture(line, record.id);
      }
    }
    audit('me', 'Matched $source', record);
    if (record.status != RecordStatus.verified) {
      revise(record, record.revised(status: RecordStatus.verified));
    } else {
      _notifyDurable();
    }
    return true;
  }

  bool hasImportedRecord(String key) =>
      matchedImports.containsKey(key) ||
      _repo.transactionsFor('me').any((record) => record.id == key);

  /// Offer only same-day expenses with SMS evidence in the private account.
  /// SMS records do not carry a merchant label, so the user must choose.
  List<LedgerTransaction> statementCorrectionCandidates(
    StatementLine line,
    LedgerAccount account,
  ) {
    if (line.signed >= 0 ||
        account.visibility != Visibility.private ||
        !_repo.accountsFor('me').any((a) => a.id == account.id) ||
        hasImportedRecord(line.entry('me', account, '').id)) {
      return const [];
    }
    return _repo.transactionsFor('me').where((record) {
      final date = record.date.toLocal();
      return !_isPledgeRecord(record) &&
          _hasEvidence(record, account.id, sms: true) &&
          record.visibility == Visibility.private &&
          record.kind == TransactionKind.expense &&
          record.split == null &&
          record.refundOf == null &&
          record.postings.length == 2 &&
          record.postings.first.accountId == account.id &&
          record.postings.first.amountPaise < 0 &&
          record.postings.first.amountPaise != line.signed &&
          record.postings.last.accountId == 'expense' &&
          date.year == line.date.year &&
          date.month == line.date.month &&
          date.day == line.date.day &&
          !_hasEvidence(record, account.id, sms: false) &&
          refundable(record) == record.amountPaise;
    }).toList();
  }

  /// Updates the original expense and remembers this statement row's key.
  /// Both the original postings and the approved statement row are audited.
  bool correctStatementExpense(
    StatementLine line,
    LedgerAccount account,
    LedgerTransaction record,
    String source,
  ) {
    if (!statementCorrectionCandidates(line, account).contains(record)) {
      return false;
    }
    final imported = line.entry('me', account, source);
    final corrected = record.revised(
      amount: -line.signed,
      status: RecordStatus.verified,
    );
    matchedImports[imported.id] = record.id;
    _rememberStatementEvidence(line, imported.id, record.id);
    audit('me', 'Statement evidence · $source', imported);
    revise(record, corrected);
    return true;
  }

  // Session-only account choices, private to this book. Never guess from an
  // account name or default to Cash when a bank alert requires a mapping.
  final Map<String, String> _hdfcSmsAccounts = {};

  @override
  void _clearSmsAccountSelection(String accountId) =>
      _hdfcSmsAccounts.removeWhere((_, selected) => selected == accountId);
  List<LedgerAccount> get smsBankAccounts => activeAccountsFor('me')
      .where(
        (a) =>
            a.visibility == Visibility.private &&
            a.kind == AccountKind.asset &&
            a.icon == 'bank',
      )
      .toList();

  LedgerAccount? hdfcSmsAccount(String suffix) => smsBankAccounts
      .where((a) => a.id == _hdfcSmsAccounts[suffix])
      .firstOrNull;

  void chooseHdfcSmsAccount(String suffix, String accountId) {
    if (!smsBankAccounts.any((a) => a.id == accountId)) return;
    _hdfcSmsAccounts[suffix] = accountId;
    _notifyListeners();
  }

  bool _canUseSmsAccount(StatementLine line, LedgerAccount account) {
    final suffix = line.hdfcLastFour;
    return account.visibility == Visibility.private &&
        activeAccountsFor('me').any((a) => a.id == account.id) &&
        (suffix == null || hdfcSmsAccount(suffix)?.id == account.id);
  }

  bool addSmsLine(StatementLine line, LedgerAccount account) {
    if (!_canUseSmsAccount(line, account) || smsRecorded(line)) return false;
    final record = line.entry('me', account, 'SMS');
    _rememberSmsDelivery(line, record.id);
    addTransaction(record);
    return true;
  }

  // Record only a one-way digest, never the original bank reference.
  bool _rememberSmsDelivery(StatementLine line, String recordId) {
    final key = line.smsDeliveryKey;
    if (key == null || matchedImports.containsKey(key)) return false;
    matchedImports[key] = recordId;
    return true;
  }

  String? _recordForSmsKey(String key) =>
      _repo
          .transactionsFor('me')
          .where((t) => t.id.endsWith('-$key'))
          .firstOrNull
          ?.id ??
      matchedImports.entries
          .where((e) => e.key.endsWith('-$key'))
          .firstOrNull
          ?.value;

  void setSmsReview(bool enabled, List<StatementLine> candidates) {
    var durableChanged = autoSms != enabled;
    autoSms = enabled;
    // Upgrade old matches before grouping. The older Android row might be
    // behind a duplicate delivered later in the inbox.
    for (final line in candidates) {
      if (line.smsDeliveryKey == null) continue;
      final existing = _recordForSmsKey(line.key);
      if (existing != null && _rememberSmsDelivery(line, existing)) {
        durableChanged = true;
      }
    }
    final seen = <String>{};
    smsCandidates = [
      for (final line in candidates)
        if (seen.add(line.smsDeliveryKey ?? line.key)) line,
    ];
    if (durableChanged) {
      _notifyDurable();
    } else {
      _notifyListeners();
    }
  }

  bool smsRecorded(StatementLine line) =>
      matchedImports.containsKey(line.smsDeliveryKey) ||
      _recordForSmsKey(line.key) != null;
  int get pendingReviewCount =>
      needsReview.length +
      smsCandidates.where((line) => !smsRecorded(line)).length;
}
