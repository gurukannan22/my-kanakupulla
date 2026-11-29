import 'package:flutter/widgets.dart' hide Visibility;

import 'data/demo_repository.dart';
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
  void matchImport(String key, LedgerTransaction record, String source) {
    if (record.workspaceId != 'me' ||
        !repo.transactionsFor('me').contains(record) ||
        matchedImports.containsKey(key)) {
      return;
    }
    matchedImports[key] = record.id;
    audit('me', 'Matched $source', record);
    if (record.status != RecordStatus.verified) {
      revise(record, record.revised(status: RecordStatus.verified));
    } else {
      notifyListeners();
    }
  }

  bool hasImportedRecord(String key) =>
      matchedImports.containsKey(key) ||
      repo.transactionsFor('me').any((record) => record.id == key);

  /// Offer only same-day SMS expenses in the chosen private account.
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
      return record.id.startsWith('import-${account.id}-sms-') &&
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
          !matchedImports.containsValue(record.id) &&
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
    audit('me', 'Statement evidence · $source', imported);
    revise(record, corrected);
    return true;
  }

  bool autoSms=false;
  List<StatementLine> smsCandidates=[];
  void setSmsReview(bool enabled,List<StatementLine> candidates){
    autoSms=enabled;smsCandidates=candidates;notifyListeners();
  }
  bool smsRecorded(StatementLine line)=>repo.transactionsFor('me').any((t)=>t.id.endsWith('-${line.key}'))||matchedImports.keys.any((k)=>k.endsWith('-${line.key}'));
  int get pendingReviewCount=>needsReview.length+smsCandidates.where((line)=>!smsRecorded(line)).length;
  bool lockEnabled = false;
  Set<String> hiddenSections = {};
  void setHidden(String name, bool hidden) {
    if (hidden) {
      hiddenSections.add(name);
    } else {
      hiddenSections.remove(name);
    }
    notifyListeners();
  }

  void setLock(bool value) {
    lockEnabled = value;
    notifyListeners();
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
    hiddenSections = {...restored.hiddenSections};
    notifyListeners();
  }

  final DemoPairingService pairing;
  String _workspace = 'me';
  bool showBalance = true;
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
    notifyListeners();
  }

  void deleteBudget(String id) {
    _budgets.removeWhere((b) => b.id == id && b.workspaceId == workspace);
    notifyListeners();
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

  void addDebt(Debt debt, {bool postToAccount = false}) {
    if (debt.workspaceId == 'together' && !linked) return;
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
    notifyListeners();
  }

  void repayDebt(Debt debt, int amountPaise, {String? accountId}) {
    if (amountPaise <= 0 || debt.isClosed) return;
    final idx = _debts.indexWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    if (idx < 0) return;
    final applied = amountPaise.clamp(0, debt.remainingPaise).toInt();
    if (applied == 0) return;
    final nextRepaid = debt.repaidPaise + applied;
    final done = nextRepaid >= debt.amountPaise;
    _debts[idx] = debt.copyWith(
      repaidPaise: nextRepaid,
      status: done ? DebtStatus.repaid : DebtStatus.active,
      closedDate: done ? DateTime.now() : null,
    );
    if (accountId != null) {
      final acct = repo
          .accountsFor(debt.workspaceId)
          .where((a) => a.id == accountId)
          .firstOrNull;
      if (acct != null) {
        final isLent = debt.kind == DebtKind.lent;
        addTransaction(
          LedgerTransaction(
            id: 'debt-repay-${DateTime.now().microsecondsSinceEpoch}',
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
        return;
      }
    }
    notifyListeners();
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
    notifyListeners();
  }

  void deleteDebt(Debt debt) {
    _debts.removeWhere(
      (d) => d.id == debt.id && d.workspaceId == debt.workspaceId,
    );
    notifyListeners();
  }
  void saveItem(PlannerItem item) {_storeItem(item);notifyListeners();}
  void _storeItem(PlannerItem item) {
    if (item.workspace != workspace) throw StateError('Workspace changed');
    _items.removeWhere((i) => i.workspace == workspace && i.id == item.id);
    _items.add(item);
  }

  void removeItem(String id) {
    _items.removeWhere((i) => i.workspace == workspace && i.id == id);
    notifyListeners();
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
    notifyListeners();
  }

  void editAccount(
    LedgerAccount a,
    String name,
    int opening, {
    String? icon,
    int? colorValue,
  }) {
    if (a.visibility == Visibility.shared && !linked) return;
    final space = a.visibility == Visibility.shared ? 'together' : 'me';
    if (name.trim().isEmpty ||
        !repo.accountsFor(space).any((existing) => existing.id == a.id)) {
      return;
    }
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
      ),
    );
    notifyListeners();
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
        accountBalance(account, repo.transactionsFor(space)) != expectedBalance) {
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
    notifyListeners();
  }

  void contribute(Goal goal, int amount) {
    if (amount <= 0 || !allGoals.contains(goal)) return;
    repo.updateGoal(
      Goal(
        id: goal.id,
        workspaceId: goal.workspaceId,
        title: goal.title,
        savedPaise: goal.savedPaise + amount,
        targetPaise: goal.targetPaise,
        detail: goal.detail,
        targetDate: goal.targetDate,
        icon: goal.icon,
      ),
    );
    notifyListeners();
  }

  CoupleLink get link => pairing.link;
  bool get linked => link.isLinked;
  String get workspace => linked ? _workspace : 'me';
  bool get together => workspace == 'together';

  List<LedgerTransaction> get transactions => repo.transactionsFor(workspace);
  List<LedgerAccount> get accounts => repo.accountsFor(workspace);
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
    notifyListeners();
  }

  bool applyValuation(PlannerItem item) {
    final account = accounts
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

  void repay(PlannerItem item, int payment, String from, String to) {
    if (!items.contains(item) ||
        item.done ||
        ![PlanType.loan, PlanType.card].contains(item.type)) {
      return;
    }
    if (!accounts.any((a) => a.id == from && a.kind == AccountKind.asset) ||
        !accounts.any((a) => a.id == to && a.kind == AccountKind.liability)) {
      return;
    }
    final interestDue = item.type == PlanType.loan && item.basis > 0
        ? item.basis
        : 0;
    if (payment <= 0 || payment > item.amount + interestDue) return;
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
      }),
    );
  }

  void recordDueBills(DateTime today) {
    var changed = false;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final spaces = ['me', if (linked) 'together'];
    for (final space in spaces) {
      final due = _items
          .where(
            (i) => i.workspace == space && i.type == PlanType.bill && i.autoPost,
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
    if (changed) notifyListeners();
  }

  bool recordPlan(PlannerItem item) {
    final recorded = _recordPlanInSpace(item, workspace);
    if (recorded) notifyListeners();
    return recorded;
  }

  bool _recordPlanInSpace(PlannerItem item, String space) {
    final spaceItems = _items.where((i) => i.workspace == space).toList();
    if (!spaceItems.any((i) => i.id == item.id) ||
        item.done ||
        item.amount <= 0) {
      return false;
    }
    final spaceAccounts = repo.accountsFor(space);
    final account = spaceAccounts.where((a) => a.id == item.account).firstOrNull;
    if (account == null) return false;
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
      kind: TransactionKind.expense,
      category: item.note.isEmpty ? 'Other' : item.note,
      accountLabel: account.name,
      status: RecordStatus.verified,
      postings: [
        Posting(account.id, -item.amount),
        Posting('expense', item.amount),
      ],
    );
    repo.addTransaction(record);
    audit(space, bill ? 'Bill recorded' : 'Template used', record);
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
    notifyListeners();
  }

  void addAccount(LedgerAccount a) {
    if (a.visibility == Visibility.shared && !linked) return;
    repo.addAccount(a);
    notifyListeners();
  }

  void addGoal(Goal g) {
    if (g.workspaceId == 'together' && !linked) return;
    repo.addGoal(g);
    notifyListeners();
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
