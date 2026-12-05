import 'package:flutter/widgets.dart' hide Visibility;

import 'data/demo_repository.dart';
import 'domain/account_credit.dart';
import 'domain/bank_details.dart';
import 'domain/couple_link.dart';
import 'domain/debt.dart';
import 'domain/ledger.dart';
import 'domain/budget.dart';
import 'domain/planner.dart';
import 'data/statements.dart';

/// App-wide state: the personal ledger, the opt-in couple link and which
/// space is in view. 'together' is only reachable while linked.
class AppController extends ChangeNotifier {
  AppController({
    LedgerRepository? repo,
    DemoPairingService? pairing,
    this.profileName = 'Ananya',
    this.local = false,
  }) : _repo = repo ?? DemoRepository(),
       pairing = pairing ?? DemoPairingService();

  LedgerRepository _repo;
  LedgerRepository get repo => _repo;
  int _durableRevision = 0;

  /// Monotonically incremented only when persisted book state changes, allowing
  /// persistence layers to skip redundant serialization and DB writes.
  int get durableRevision => _durableRevision;

  void _notifyDurable() {
    _durableRevision++;
    notifyListeners();
  }

  final List<Map<String, dynamic>> history = [];
  void audit(String space, String action, LedgerTransaction t) {
    history.add({
      'workspace': space,
      'action': action,
      'time': DateTime.now().toIso8601String(),
      'id': t.id,
      'title': t.title,
      'category': t.category,
      'date': t.date.toIso8601String(),
      'labels': [...t.labels],
      'postings': [
        for (final p in t.postings) [p.accountId, p.amountPaise],
      ],
    });
    if (history.length > 500) {
      history.removeRange(0, history.length - 500);
    }
  }

  final Map<String, String> matchedImports = {};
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
      !record.postings.any((posting) => posting.accountId == 'equity') &&
      record.postings.any((posting) => posting.accountId == accountId) &&
      !_hasEvidence(record, accountId, sms: sms);

  List<LedgerTransaction> exactImportCandidates(
    StatementLine line,
    LedgerAccount account, {
    required bool sms,
  }) {
    final date = line.date.toLocal();
    return repo.transactionsFor('me').where((record) {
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
    final record = repo
        .transactionsFor('me')
        .where((t) => t.id == recordId)
        .firstOrNull;
    if (record == null) return false;
    return !record.postings.any(
      (p) => p.accountId == account.id && p.amountPaise == line.signed,
    );
  }

  bool addStatementLine(
    StatementLine line,
    LedgerAccount account,
    String source,
  ) {
    if (account.visibility != Visibility.private ||
        !repo.accountsFor('me').any((a) => a.id == account.id)) {
      return false;
    }
    final record = line.entry('me', account, source);
    if (hasImportedRecord(record.id)) return false;
    _rememberStatementEvidence(line, record.id, record.id);
    addTransaction(record);
    return true;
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
    final records = repo.transactionsFor('me');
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
                      record.title,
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
        .where((p) => repo.accountsFor('me').any((a) => a.id == p.accountId))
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
        !repo.transactionsFor('me').contains(record) ||
        hasImportedRecord(key)) {
      return false;
    }
    matchedImports[key] = record.id;
    if (line != null) {
      if (sms) {
        _rememberSmsDelivery(line, record.id);
      } else {
        _rememberStatementEvidence(line, key, record.id);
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
      repo.transactionsFor('me').any((record) => record.id == key);

  /// Offer only same-day expenses with SMS evidence in the private account.
  /// SMS records do not carry a merchant label, so the user must choose.
  List<LedgerTransaction> statementCorrectionCandidates(
    StatementLine line,
    LedgerAccount account,
  ) {
    if (line.signed >= 0 ||
        account.visibility != Visibility.private ||
        !repo.accountsFor('me').any((a) => a.id == account.id) ||
        hasImportedRecord(line.entry('me', account, '').id)) {
      return const [];
    }
    return repo.transactionsFor('me').where((record) {
      final date = record.date.toLocal();
      return _hasEvidence(record, account.id, sms: true) &&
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

  bool autoSms = false;
  List<StatementLine> smsCandidates = [];
  // Session-only account choices, private to this book. Never guess from an
  // account name or default to Cash when a bank alert requires a mapping.
  final Map<String, String> _hdfcSmsAccounts = {};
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
    notifyListeners();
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
      repo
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
      notifyListeners();
    }
  }

  bool smsRecorded(StatementLine line) =>
      matchedImports.containsKey(line.smsDeliveryKey) ||
      _recordForSmsKey(line.key) != null;
  int get pendingReviewCount =>
      needsReview.length +
      smsCandidates.where((line) => !smsRecorded(line)).length;
  bool lockEnabled = false;
  Set<String> hiddenSections = {};
  void setHidden(String name, bool hidden) {
    if (hidden) {
      hiddenSections.add(name);
    } else {
      hiddenSections.remove(name);
    }
    _notifyDurable();
  }

  void setLock(bool value) {
    lockEnabled = value;
    _notifyDurable();
  }

  /// Populates cached state from the database in O(n) without triggering per-row
  /// listener notifications during initial load.
  void hydrateFromDb({
    required bool visible,
    required bool lock,
    required bool smsEnabled,
    required Set<String> hidden,
    required Iterable<Budget> loadedBudgets,
    required Iterable<PlannerItem> loadedItems,
    required Iterable<Debt> loadedDebts,
    required Map<String, String> loadedMatched,
    required Iterable<Map<String, dynamic>> loadedHistory,
    String? theme,
  }) {
    showBalance = visible;
    if (theme != null) appearance = normalizeAppearance(theme);
    lockEnabled = lock;
    autoSms = smsEnabled;
    hiddenSections = {...hidden};
    _budgets
      ..clear()
      ..addAll(loadedBudgets);
    _items
      ..clear()
      ..addAll(loadedItems);
    _debts
      ..clear()
      ..addAll(loadedDebts);
    matchedImports
      ..clear()
      ..addAll(loadedMatched);
    history
      ..clear()
      ..addAll(loadedHistory);
  }

  void restorePersonal(AppController restored) {
    if (!local || !restored.local) {
      throw StateError('Personal book required');
    }
    _repo = restored.repo;
    matchedImports
      ..clear()
      ..addAll(restored.matchedImports);
    _budgets
      ..removeWhere((b) => b.workspaceId == 'me')
      ..addAll(restored._budgets.where((b) => b.workspaceId == 'me'));
    _items
      ..removeWhere((i) => i.workspace == 'me')
      ..addAll(restored._items.where((i) => i.workspace == 'me'));
    _debts
      ..removeWhere((d) => d.workspaceId == 'me')
      ..addAll(restored._debts.where((d) => d.workspaceId == 'me'));
    history
      ..clear()
      ..addAll(restored.history);
    showBalance = restored.showBalance;
    appearance = restored.appearance;
    autoSms = restored.autoSms;
    hiddenSections = {...restored.hiddenSections};
    _notifyDurable();
  }

  final DemoPairingService pairing;
  String _workspace = 'me';
  bool showBalance = true;

  /// Colour scheme choice: 'system' follows the phone, or 'light' / 'dark'.
  String appearance = 'system';
  static String normalizeAppearance(Object? value) =>
      value == 'light' || value == 'dark' ? value as String : 'system';
  void setAppearance(String value) {
    final next = normalizeAppearance(value);
    if (next == appearance) return;
    appearance = next;
    _notifyDurable();
  }

  final List<Budget> _budgets = [];
  List<Budget> budgetsFor(String space) =>
      List.unmodifiable(_budgets.where((b) => b.workspaceId == space));
  List<Budget> get budgets => budgetsFor(workspace);
  void saveBudget(Budget budget) {
    if (budget.workspaceId == 'together' && !linked) return;
    _budgets.removeWhere(
      (existing) =>
          existing.id == budget.id &&
          existing.workspaceId == budget.workspaceId,
    );
    _budgets.add(budget);
    _notifyDurable();
  }

  void deleteBudget(String id) {
    _budgets.removeWhere((b) => b.id == id && b.workspaceId == workspace);
    _notifyDurable();
  }

  /// Illustrative profile name for the demo.
  final String profileName;
  final bool local;
  final List<PlannerItem> _items = [];
  List<PlannerItem> itemsFor(String space) =>
      List.unmodifiable(_items.where((i) => i.workspace == space));
  List<PlannerItem> get items => itemsFor(workspace);

  final List<Debt> _debts = [];
  List<Debt> debtsFor(String space) =>
      List.unmodifiable(_debts.where((d) => d.workspaceId == space));
  List<Debt> get debts => debtsFor(workspace);

  bool hasDebtForRecord(LedgerTransaction record) => _debts.any(
    (debt) =>
        debt.workspaceId == record.workspaceId && debt.id == 'rec-${record.id}',
  );

  /// Links an existing ledger record without posting new money movements.
  /// Restore uses [addDebt] separately, even if the original record is gone.
  bool addDebtFromRecord(Debt debt, LedgerTransaction record) {
    if (debt.id != 'rec-${record.id}' ||
        debt.workspaceId != record.workspaceId ||
        record.workspaceId != workspace ||
        (workspace == 'together' && !linked) ||
        hasDebtForRecord(record) ||
        !transactions.any((entry) => entry.id == record.id)) {
      return false;
    }
    addDebt(debt);
    return true;
  }

  void addDebt(Debt debt, {bool postToAccount = false}) {
    if (debt.workspaceId == 'together' && !linked) return;
    if (postToAccount &&
        debt.accountId != null &&
        !activeAccountsFor(debt.workspaceId)
            .any((a) => a.id == debt.accountId)) {
      return;
    }
    _debts.removeWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    _debts.add(debt);
    if (postToAccount && debt.accountId != null) {
      final acct = repo
          .accountsFor(debt.workspaceId)
          .where((a) => a.id == debt.accountId)
          .firstOrNull;
      if (acct != null) {
        final isLent = debt.kind == DebtKind.lent;
        addTransaction(
          LedgerTransaction(
            id: 'debt-${debt.id}',
            workspaceId: debt.workspaceId,
            title: isLent
                ? 'Lent to ${debt.person}'
                : 'Borrowed from ${debt.person}',
            date: debt.date,
            kind: TransactionKind.transfer,
            category: 'Debt',
            accountLabel: acct.name,
            status: RecordStatus.verified,
            postings: [
              Posting(acct.id, isLent ? -debt.amountPaise : debt.amountPaise),
              Posting('equity', isLent ? debt.amountPaise : -debt.amountPaise),
            ],
          ),
        );
        return;
      }
    }
    _notifyDurable();
  }

  bool repayDebt(Debt debt, int amountPaise, {String? accountId}) {
    if (amountPaise <= 0) return false;
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0 || !identical(_debts[idx], debt) || debt.isClosed) return false;
    if (amountPaise > debt.remainingPaise) return false;
    final acct = accountId == null
        ? null
        : activeAccountsFor(debt.workspaceId)
              .where((a) => a.id == accountId)
              .firstOrNull;
    if (accountId != null && acct == null) return false;
    final applied = amountPaise;
    final nextRepaid = debt.repaidPaise + applied;
    final done = nextRepaid >= debt.amountPaise;
    _debts[idx] = debt.copyWith(
      repaidPaise: nextRepaid,
      status: done ? DebtStatus.repaid : DebtStatus.active,
      closedDate: done ? DateTime.now() : null,
    );
    if (acct != null) {
      final isLent = debt.kind == DebtKind.lent;
      addTransaction(
        LedgerTransaction(
          id: 'debt-repay-${debt.id}-${DateTime.now().microsecondsSinceEpoch}',
          workspaceId: debt.workspaceId,
          title: isLent
              ? 'Repaid by ${debt.person}'
              : 'Repaid to ${debt.person}',
          date: DateTime.now(),
          kind: TransactionKind.transfer,
          category: 'Debt repayment',
          accountLabel: acct.name,
          status: RecordStatus.verified,
          postings: [
            Posting(acct.id, isLent ? applied : -applied),
            Posting('equity', isLent ? -applied : applied),
          ],
        ),
      );
      return true;
    }
    _notifyDurable();
    return true;
  }

  void forgiveDebt(Debt debt) {
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0 || debt.isClosed) return;
    _debts[idx] = debt.copyWith(
      status: DebtStatus.forgiven,
      closedDate: DateTime.now(),
    );
    _notifyDurable();
  }

  /// Moves a repaid or forgiven debt back to the active list.
  void reopenDebt(Debt debt) {
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0 || !debt.isClosed) return;
    _debts[idx] = Debt(
      id: debt.id,
      workspaceId: debt.workspaceId,
      kind: debt.kind,
      person: debt.person,
      amountPaise: debt.amountPaise,
      repaidPaise: debt.repaidPaise,
      date: debt.date,
      dueDate: debt.dueDate,
      note: debt.note,
      accountId: debt.accountId,
    );
    _notifyDurable();
  }

  static final _debtRepaymentId = RegExp(r'^debt-repay-(.+)-\d+$');

  // Legacy IDs contain only a timestamp, not a debt ID.
  String? _repaymentDebtId(LedgerTransaction record) =>
      _debtRepaymentId.firstMatch(record.id)?.group(1);

  /// Records that belong to a debt: the record it was made from (or the
  /// one posted when it was added) and every repayment posted against it.
  List<LedgerTransaction> recordsForDebt(Debt debt) {
    final source = debt.id.startsWith('rec-') ? debt.id.substring(4) : null;
    return repo.transactionsFor(debt.workspaceId).where((t) {
      return t.id == 'debt-${debt.id}' ||
          t.id == source ||
          _repaymentDebtId(t) == debt.id;
    }).toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  void deleteDebt(Debt debt) {
    _debts.removeWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    _notifyDurable();
  }

  void saveItem(PlannerItem item) {
    _storeItem(item);
    _notifyDurable();
  }

  void _storeItem(PlannerItem item) {
    if (item.workspace != workspace) throw StateError('Workspace changed');
    _items.removeWhere((i) => i.workspace == workspace && i.id == item.id);
    _items.add(item);
  }

  void removeItem(String id) {
    _items.removeWhere((i) => i.workspace == workspace && i.id == id);
    _notifyDurable();
  }

  void revise(LedgerTransaction old, LedgerTransaction? replacement) {
    if (old.workspaceId == 'together' && !linked) return;
    if (!repo.transactionsFor(old.workspaceId).contains(old)) {
      throw StateError('Record changed');
    }
    if (replacement != null &&
        (replacement.id != old.id ||
            replacement.workspaceId != old.workspaceId)) {
      throw StateError('Invalid revision');
    }
    if (old.refundOf == null &&
        refundable(old) < old.amountPaise &&
        (replacement == null ||
            replacement.amountPaise < old.amountPaise - refundable(old))) {
      throw StateError('Remove or reduce the linked refunds first.');
    }
    if (old.refundOf != null &&
        replacement != null &&
        replacement.amountPaise != old.amountPaise) {
      throw StateError('Delete and re-enter this refund to change its amount.');
    }
    final debtId = _repaymentDebtId(old);
    final debtIndex = debtId == null
        ? -1
        : _debts.indexWhere(
            (debt) => debt.id == debtId && debt.workspaceId == old.workspaceId,
          );
    Debt? revisedDebt;
    final delta = (replacement?.amountPaise ?? 0) - old.amountPaise;
    if (debtIndex >= 0 && delta != 0) {
      final debt = _debts[debtIndex];
      // Apply only the edited transfer's delta. Other installments may have
      // been tracked without an account posting.
      final newRepaid = debt.repaidPaise + delta;
      if (newRepaid < 0) {
        throw StateError('This repayment no longer matches the debt total.');
      }
      if (newRepaid > debt.amountPaise) {
        throw StateError('This would repay more than the debt amount.');
      }
      final status = debt.status == DebtStatus.forgiven
          ? DebtStatus.forgiven
          : newRepaid == debt.amountPaise
          ? DebtStatus.repaid
          : DebtStatus.active;
      revisedDebt = debt.copyWith(
        repaidPaise: newRepaid,
        status: status,
        closedDate: status == DebtStatus.repaid
            ? debt.closedDate ?? DateTime.now()
            : null,
        clearClosedDate: status == DebtStatus.active,
      );
    }
    audit(
      old.workspaceId,
      replacement == null ? 'Deleted' : 'Before edit',
      old,
    );
    if (replacement == null) {
      matchedImports.removeWhere((k, id) => id == old.id);
    }
    repo.removeTransaction(old.workspaceId, old.id);
    if (replacement != null) repo.addTransaction(replacement);
    if (revisedDebt != null) _debts[debtIndex] = revisedDebt;
    _notifyDurable();
  }

  void editAccount(
    LedgerAccount a,
    String name,
    int opening, {
    String? icon,
    int? colorValue,
    CardDetails? cardDetails,
    BankDetails? bankDetails,
    bool? archived,
  }) {
    if (a.visibility == Visibility.shared && !linked) return;
    final space = a.visibility == Visibility.shared ? 'together' : 'me';
    final current = repo
        .accountsFor(space)
        .where((x) => x.id == a.id)
        .firstOrNull;
    if (name.trim().isEmpty || current == null) return;
    repo.updateAccount(
      LedgerAccount(
        id: a.id,
        name: name.trim(),
        kind: a.kind,
        ownerId: a.ownerId,
        visibility: a.visibility,
        openingPaise: opening,
        icon: icon ?? a.icon,
        colorValue: colorValue ?? a.colorValue,
        cardDetails: cardDetails ?? current.cardDetails,
        // An empty draft clears the details.
        bankDetails: bankDetails == null
            ? current.bankDetails
            : bankDetails.isEmpty
            ? null
            : bankDetails,
        archived: archived ?? current.archived,
      ),
    );
    _notifyDurable();
  }

  /// Applies the exact change previewed on Account Detail. If the ledger or
  /// account changed while the dialog was open, require a fresh preview.
  bool reconcileAccountBalance(
    LedgerAccount account, {
    required int expectedBalance,
    required int targetPaise,
    required BalanceAdjustmentMode mode,
  }) {
    final space = account.visibility == Visibility.shared ? 'together' : 'me';
    final latest = repo
        .accountsFor(space)
        .where((a) => a.id == account.id)
        .firstOrNull;
    if ((space == 'together' && !linked) ||
        latest != account ||
        accountBalance(account, repo.transactionsFor(space)) !=
            expectedBalance) {
      throw StateError(
        'This account changed. Reopen Adjust balance to try again.',
      );
    }
    final delta = targetPaise - expectedBalance;
    if (delta == 0) return false;
    if (mode == BalanceAdjustmentMode.opening) {
      editAccount(account, account.name, account.openingPaise + delta);
    } else {
      final now = DateTime.now();
      addTransaction(
        LedgerTransaction(
          id: 'adj-${now.microsecondsSinceEpoch}',
          workspaceId: space,
          title: 'Balance adjustment',
          date: now,
          // Keep existing backup and sync enum values. The equity offset
          // distinguishes this from a transfer between tracked accounts.
          kind: TransactionKind.transfer,
          category: 'Adjustment',
          accountLabel: account.name,
          status: RecordStatus.verified,
          visibility: account.visibility,
          postings: [Posting(account.id, delta), Posting('equity', -delta)],
        ),
      );
    }
    return true;
  }

  int refundable(LedgerTransaction t) =>
      t.amountPaise -
      repo
          .transactionsFor(t.workspaceId)
          .where((r) => r.refundOf == t.id)
          .fold<int>(0, (s, r) => s + r.amountPaise);
  void refund(LedgerTransaction t, int amount) {
    if ((t.workspaceId == 'together' && !linked) ||
        t.kind != TransactionKind.expense ||
        t.refundOf != null ||
        amount <= 0 ||
        amount > refundable(t) ||
        !repo.transactionsFor(t.workspaceId).any((x) => x.id == t.id)) {
      throw StateError('Invalid refund');
    }
    final assetPosting = t.postings.firstWhere(
      (p) => p.accountId != 'expense',
      orElse: () => t.postings.first,
    );
    final refundTx = LedgerTransaction(
      id: 'refund-${DateTime.now().microsecondsSinceEpoch}',
      refundOf: t.id,
      workspaceId: t.workspaceId,
      title: 'Refund · ${t.title}',
      date: DateTime.now(),
      kind: t.kind,
      category: t.category,
      accountLabel: t.accountLabel,
      status: RecordStatus.verified,
      visibility: t.visibility,
      split: t.split,
      postings: [
        Posting(assetPosting.accountId, amount),
        Posting('expense', -amount),
      ],
    );
    repo.addTransaction(refundTx);
    audit(t.workspaceId, 'Refund', refundTx);
    _notifyDurable();
  }

  void contribute(Goal goal, int amount) {
    if (!goal.active || amount <= 0 || !allGoals.contains(goal)) return;
    final saved = goal.savedPaise + amount;
    repo.updateGoal(
      goal.withProgress(
        saved: saved,
        reachedDate: saved >= goal.targetPaise ? DateTime.now() : null,
      ),
    );
    _notifyDurable();
  }

  void setGoalPaused(Goal goal, bool paused) {
    if (goal.completed || goal.paused == paused || !allGoals.contains(goal)) {
      return;
    }
    repo.updateGoal(goal.withProgress(paused: paused));
    _notifyDurable();
  }

  void markGoalReached(Goal goal) {
    if (goal.completed || !allGoals.contains(goal)) return;
    repo.updateGoal(
      goal.withProgress(paused: false, reachedDate: DateTime.now()),
    );
    _notifyDurable();
  }

  CoupleLink get link => pairing.link;
  bool get linked => link.isLinked;
  String get workspace => linked ? _workspace : 'me';
  bool get together => workspace == 'together';

  List<LedgerTransaction> get transactions => repo.transactionsFor(workspace);
  List<LedgerAccount> get accounts =>
      repo.accountsFor(workspace).where((a) => a.isFinancialAccount).toList();
  List<LedgerAccount> activeAccountsFor(String space) => repo
      .accountsFor(space)
      .where((a) => a.isFinancialAccount && !a.archived)
      .toList();
  List<LedgerAccount> get activeAccounts => activeAccountsFor(workspace);
  List<Goal> get goals => repo.goalsFor(workspace);

  /// Personal goals, plus shared goals while linked.
  List<Goal> get allGoals => [
    ...repo.goalsFor('me'),
    if (linked) ...repo.goalsFor('together'),
  ];

  /// The month the dashboard summarises: the latest recorded activity.
  DateTime get month {
    final tx = transactions;
    final d = local || tx.isEmpty ? DateTime.now() : tx.first.date;
    return DateTime(d.year, d.month);
  }

  List<LedgerTransaction> get needsReview => repo
      .transactionsFor('me')
      .where((t) => t.status == RecordStatus.needsReview)
      .toList();
  List<LedgerTransaction> get sharedTransactions =>
      linked ? repo.transactionsFor('together') : const [];
  int get sharedBalance =>
      netSharedBalance(sharedTransactions, repo.settlements);

  void setWorkspace(String value) {
    if (value == 'together' && !linked) return;
    _workspace = value;
    notifyListeners();
  }

  void toggleBalance() {
    showBalance = !showBalance;
    _notifyDurable();
  }

  bool applyValuation(PlannerItem item) {
    final account = activeAccounts
        .where((a) => a.id == item.account && a.icon == 'invest')
        .firstOrNull;
    if (item.type != PlanType.investment ||
        !items.contains(item) ||
        account == null ||
        item.date == null) {
      return false;
    }
    final end = DateTime(item.date!.year, item.date!.month, item.date!.day + 1);
    final difference =
        item.amount -
        accountBalance(
          account,
          transactions.where((t) => t.date.isBefore(end)),
        );
    if (difference == 0) return false;
    final t = LedgerTransaction(
      id: 'value-${DateTime.now().microsecondsSinceEpoch}',
      workspaceId: workspace,
      title: item.title,
      date: item.date!,
      kind: TransactionKind.transfer,
      category: 'Valuation adjustment',
      accountLabel: account.name,
      status: RecordStatus.verified,
      postings: [
        Posting(account.id, difference),
        Posting('equity', -difference),
      ],
    );
    addTransaction(t);
    return true;
  }

  List<LedgerAccount> repaymentDestinations(PlanType type) => activeAccounts
      .where(
        (a) =>
            a.kind == AccountKind.liability &&
            (type != PlanType.card || a.icon == 'card'),
      )
      .toList();

  bool repay(PlannerItem item, int payment, String from, String to) {
    if (!items.contains(item) ||
        item.done ||
        ![PlanType.loan, PlanType.card].contains(item.type)) {
      return false;
    }
    final boundCardId = item.repaymentCardId;
    if (boundCardId != null && boundCardId != to) return false;
    if (!activeAccounts.any(
          (a) => a.id == from && a.kind == AccountKind.asset,
        ) ||
        !repaymentDestinations(item.type).any((a) => a.id == to)) {
      return false;
    }
    final interestDue = item.type == PlanType.loan && item.basis > 0
        ? item.basis
        : 0;
    if (payment <= 0 || payment > item.amount + interestDue) return false;
    final interest = payment.clamp(0, interestDue),
        principal = payment - interest;
    final id = DateTime.now().microsecondsSinceEpoch;
    void post(int p, String creditor, TransactionKind kind, String category) {
      if (p == 0) return;
      final tx = LedgerTransaction(
        id: 'payment-$id-$creditor',
        workspaceId: workspace,
        title: item.title,
        date: DateTime.now(),
        kind: kind,
        category: category,
        accountLabel: accounts.firstWhere((a) => a.id == from).name,
        status: RecordStatus.verified,
        postings: [Posting(from, -p), Posting(creditor, p)],
      );
      repo.addTransaction(tx);
      audit(workspace, 'Repayment', tx);
    }

    post(interest, 'expense', TransactionKind.expense, 'Interest');
    post(principal, to, TransactionKind.transfer, 'Repayment');
    saveItem(
      PlannerItem.fromJson({
        ...item.toJson(),
        'amount': item.amount - principal,
        'basis': interestDue - interest,
        'done': payment == item.amount + interestDue,
        if (item.type == PlanType.card) 'destinationAccount': to,
      }),
    );
    return true;
  }

  void recordDueBills(DateTime today) {
    var changed = false;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final spaces = ['me', if (linked) 'together'];
    for (final space in spaces) {
      final due = _items
          .where(
            (i) =>
                i.workspace == space && i.type == PlanType.bill && i.autoPost,
          )
          .toList();
      for (final initial in due) {
        var current = initial;
        var steps = 0;
        while (!current.done &&
            current.date != null &&
            current.date!.isBefore(tomorrow) &&
            steps < 120) {
          steps++;
          if (!_recordPlanInSpace(current, space)) break;
          changed = true;
          current = _items.firstWhere(
            (i) => i.workspace == space && i.id == current.id,
            orElse: () => current.advance(),
          );
        }
      }
    }
    if (changed) _notifyDurable();
  }

  bool recordPlan(PlannerItem item) {
    final recorded = _recordPlanInSpace(item, workspace);
    if (recorded) _notifyDurable();
    return recorded;
  }

  bool _recordPlanInSpace(PlannerItem item, String space) {
    final current = _items
        .where((i) => i.workspace == space && i.id == item.id)
        .firstOrNull;
    if (!identical(current, item) || item.done || item.amount <= 0) {
      return false;
    }
    final spaceAccounts = activeAccountsFor(space);
    final account = spaceAccounts
        .where((a) => a.id == item.account)
        .firstOrNull;
    if (account == null) return false;
    final destination = item.isTransfer
        ? spaceAccounts
              .where((a) => a.id == item.destinationAccount)
              .firstOrNull
        : null;
    if (item.isTransfer &&
        (space != 'me' ||
            destination == null ||
            destination.id == account.id)) {
      return false;
    }
    final bill = item.type == PlanType.bill;
    if (!bill && item.type != PlanType.template) return false;
    if (bill && item.date == null) return false;
    final date = bill ? item.date! : DateTime.now();
    final id = bill
        ? 'bill-${item.id}-${date.toIso8601String()}'
        : 'template-${DateTime.now().microsecondsSinceEpoch}';
    if (repo.transactionsFor(space).any((t) => t.id == id)) {
      if (bill) {
        final next = item.advance();
        _items.removeWhere((i) => i.workspace == space && i.id == item.id);
        _items.add(next);
      }
      return false;
    }
    final record = LedgerTransaction(
      id: id,
      workspaceId: space,
      title: item.title,
      date: date,
      kind: destination == null
          ? TransactionKind.expense
          : TransactionKind.transfer,
      category: destination == null
          ? (item.note.isEmpty ? 'Other' : item.note)
          : 'Transfer',
      accountLabel: destination == null
          ? account.name
          : '${account.name} → ${destination.name}',
      status: RecordStatus.verified,
      postings: [
        Posting(account.id, -item.amount),
        Posting(destination?.id ?? 'expense', item.amount),
      ],
    );
    repo.addTransaction(record);
    audit(
      space,
      destination != null
          ? 'Transfer recorded'
          : bill
          ? 'Bill recorded'
          : 'Template used',
      record,
    );
    if (bill) {
      final next = item.advance();
      _items.removeWhere((i) => i.workspace == space && i.id == item.id);
      _items.add(next);
    }
    return true;
  }

  void addTransaction(LedgerTransaction t) {
    final rule = _items
        .where(
          (i) =>
              i.workspace == t.workspaceId &&
              i.type == PlanType.rule &&
              i.title.trim().isNotEmpty &&
              t.title.toLowerCase().contains(i.title.trim().toLowerCase()),
        )
        .firstOrNull;
    if (rule != null && t.kind != TransactionKind.transfer) {
      t = t.revised(category: rule.note);
    }
    audit(t.workspaceId, 'Added', t);
    repo.addTransaction(t);
    _notifyDurable();
  }

  void addAccount(LedgerAccount a) {
    if (a.visibility == Visibility.shared && !linked) return;
    repo.addAccount(a);
    _notifyDurable();
  }

  void addGoal(Goal g) {
    if (g.workspaceId == 'together' && !linked) return;
    repo.addGoal(
      g.completed && g.reachedDate == null
          ? g.withProgress(reachedDate: DateTime.now())
          : g,
    );
    _notifyDurable();
  }

  void settleUp([int? amount]) {
    final net = sharedBalance;
    if (net == 0 ||
        !linked ||
        (amount != null && (amount <= 0 || amount > net.abs()))) {
      return;
    }
    repo.addSettlement(
      Settlement(
        amountPaise: amount ?? net.abs(),
        fromMe: net < 0,
        date: DateTime.now(),
      ),
    );
    notifyListeners();
  }

  CoupleLink generateCode() {
    final l = pairing.generateCode();
    notifyListeners();
    return l;
  }

  void cancelInvite() {
    pairing.cancelInvite();
    notifyListeners();
  }

  JoinResult joinWithCode(String code) {
    final r = pairing.joinWithCode(code);
    notifyListeners();
    return r;
  }

  void simulatePartnerJoined() {
    pairing.simulatePartnerJoined();
    notifyListeners();
  }

  /// Either person can opt out at any time. Personal data is untouched.
  void leaveCoupleMode() {
    pairing.leave();
    _workspace = 'me';
    notifyListeners();
  }
}

class AppScope extends InheritedNotifier<AppController> {
  const AppScope({
    super.key,
    required AppController controller,
    required super.child,
  }) : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
