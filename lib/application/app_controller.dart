import 'dart:async';
import 'dart:math' as math;

import '../domain/account_credit.dart';
import '../domain/bank_details.dart';
import '../domain/budget.dart';
import '../domain/categories.dart';
import '../domain/couple_link.dart';
import '../domain/debt.dart';
import '../domain/debt_plan.dart';
import '../domain/dues.dart' show cardDues;
import '../domain/gold_investment.dart';
import '../domain/gold_price.dart';
import '../domain/gold_loan.dart';
import '../domain/home_board.dart';
import '../domain/insights.dart';
import '../domain/investment_funding.dart';
import '../domain/investment_worth.dart';
import '../domain/ledger.dart';
import '../domain/list_pdf_model.dart';
import '../domain/list_split_engine.dart';
import '../domain/lists.dart';
import '../domain/loan_type.dart';
import '../domain/money.dart';
import '../domain/month_money.dart' as monthly;
import '../domain/month_plan.dart';
import '../domain/money_message.dart';
import '../domain/payment_capture.dart';
import '../domain/payment_capture_rules.dart';
import '../domain/planner.dart';
import '../domain/tracked_plan.dart';
import '../domain/record_tags.dart';
import '../domain/spent_for.dart' as recipient;
import '../domain/savings_planning.dart';
import '../domain/earlier_instalments.dart';
import '../domain/shared_finances.dart';
import '../domain/statement_line.dart';
import '../domain/statistics_period.dart';
import '../domain/term_deposit.dart';
import '../domain/together_budget_spending.dart';
import 'capture_queue.dart';
import 'cloud_backup.dart';
import 'book_transfer.dart';
import 'earlier_copies.dart';
import 'device_services.dart';
import 'local_pairing.dart';
import 'statement_identity.dart';
import 'together_repository.dart';

part 'import_review.dart';
part 'debt_workflow.dart';
part 'planning_workflow.dart';
part 'savings_workflow.dart';
part 'gold_loan_workflow.dart';
part 'debt_plan_workflow.dart';
part 'month_plan_workflow.dart';
part 'lists_workflow.dart';
part 'tag_workflow.dart';
part 'capture_workflow.dart';

final _debtRepaymentId = RegExp(r'^debt-repay-(.+)-\d+$');

// Legacy IDs contain only a timestamp, not a debt ID.
String? _repaymentDebtId(LedgerTransaction record) =>
    _debtRepaymentId.firstMatch(record.id)?.group(1);

/// The interest part of a repayment has a record of its own.
final _debtInterestId = RegExp(r'^debt-interest-(.+)-\d+$');

String? _interestDebtId(LedgerTransaction record) =>
    _debtInterestId.firstMatch(record.id)?.group(1);

/// The debt [record] pays, whether the amount itself or its interest.
String? _debtPaidBy(LedgerTransaction record) =>
    record.settlesDebtId ?? _repaymentDebtId(record) ?? _interestDebtId(record);

/// The starting values the Quick log form takes from a capture.
typedef CaptureDraft = ({
  String captureId,
  String payee,
  TransactionKind kind,
  int amountPaise,
  DateTime date,
  String category,
  bool categoryPicked,
  List<String> categories,
  String? accountId,
  String? toAccountId,
  String? refundOf,
  bool always,
});

/// App-wide state: the personal ledger, the opt-in couple link and which
/// space is in view. 'together' is only reachable while linked.
class AppController extends _BookState
    with
        _ImportReview,
        _DebtWorkflow,
        _SavingsWorkflow,
        _PlanningWorkflow,
        _GoldLoanWorkflow,
        _DebtPlanWorkflow,
        _MonthPlanWorkflow,
        _ListsWorkflow,
        _CaptureWorkflow,
        _TagWorkflow {
  AppController({
    required super.repo,
    super.pairing,
    super.profileName,
    super.local,
  });

  monthly.MonthMoney? personalMonthMoney(DateTime today) {
    if (together) return null;
    final privateAccounts = accounts;
    final investments = privateAccounts
        .where(isInvestmentHolding)
        .map((a) => a.id)
        .toSet();
    return monthly.monthMoney(
      records: transactions,
      today: today,
      cashAccounts: {
        for (final a in privateAccounts)
          if (a.kind == AccountKind.asset && !investments.contains(a.id)) a.id,
      },
      loanAccounts: {
        for (final a in privateAccounts)
          if (a.kind == AccountKind.liability &&
              a.icon != 'card' &&
              a.cardDetails == null)
            a.id,
      },
      investments: investments,
      goalDestination: (record) {
        final link = _savings.fundingByTransfer[record.id];
        return link != null &&
                _isTransferBetween(record, link.fromAccountId, link.toAccountId)
            ? link.toAccountId
            : null;
      },
      repaidBorrowing: (record) =>
          record.postings.any(
            (p) => p.accountId == 'equity' && p.amountPaise > 0,
          ) &&
          (debtRepaidBy(record)?.kind == DebtKind.borrowed ||
              record.id.startsWith('debt-repay-')),
    );
  }

  static String normalizeAppearance(Object? value) =>
      value == 'light' || value == 'dark' ? value as String : 'system';
}

abstract class _BookState {
  _BookState({
    required this._repo,
    LocalPairingService? pairing,
    this.profileName = 'Ananya',
    this.local = false,
  }) : pairing = pairing ?? LocalPairingService();

  final _listeners = <void Function()>{};

  void addListener(void Function() listener) => _listeners.add(listener);

  void removeListener(void Function() listener) => _listeners.remove(listener);

  void _notifyListeners() {
    for (final listener in _listeners.toList()) {
      if (_listeners.contains(listener)) listener();
    }
  }

  void dispose() => _listeners.clear();

  LedgerRepository _repo;
  LedgerReader get ledger => _repo;
  int _durableRevision = 0;

  /// Monotonically incremented only when persisted book state changes, allowing
  /// persistence layers to skip redundant serialization and DB writes.
  int get durableRevision => _durableRevision;

  void _notifyDurable() {
    if (_together > 0) {
      _changedTogether = true;
      return;
    }
    _durableRevision++;
    _notifyListeners();
  }

  int _together = 0;
  bool _changedTogether = false;

  /// Makes many changes and then saves and redraws once.
  T _asOneChange<T>(T Function() change) {
    _together++;
    try {
      return change();
    } finally {
      _together--;
      if (_together == 0 && _changedTogether) {
        _changedTogether = false;
        _notifyDurable();
      }
    }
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

  /// Keeps the signed-in owner's cloud copy. Null when there is no cloud.
  CloudBackup? cloudBackup;

  /// Earlier copies of this book. Null when the phone cannot keep them.
  EarlierCopies? earlierCopies;

  /// Backup files, and records kept before signing in was required.
  BookTransfer? transfer;

  /// What [transfer] offers has changed. The records have not.
  void transferChanged() => _notifyListeners();

  /// Whether the private book is still the blank one a new phone starts with:
  /// one empty Cash account and nothing else.
  bool get personalBookUntouched {
    final accounts = [
      for (final a in _repo.accountsFor('me'))
        if (a.isFinancialAccount) a,
    ];
    return accounts.length == 1 &&
        accounts.single.id == 'cash' &&
        accounts.single.openingPaise == 0 &&
        !accounts.single.archived &&
        _repo.transactionsFor('me').isEmpty &&
        _repo.goalsFor('me').isEmpty &&
        !_budgets.any((b) => b.workspaceId == 'me') &&
        !_items.any((i) => i.workspace == 'me') &&
        !_debts.any((d) => d.workspaceId == 'me') &&
        !_lists.any((l) => l.workspaceId == 'me') &&
        _goldLoans.isEmpty;
  }

  /// Payments seen on this device (KANA-19). Parsed fields only: raw message
  /// text stays in the device database and never enters the book.
  CaptureQueue captureQueue = CaptureQueue();

  /// Raw text of captured messages waiting for device-only storage. Never
  /// part of the book, its backup or sync.
  final List<({String captureId, CapturedMessage message})> _captureTexts = [];

  List<({String captureId, CapturedMessage message})> get pendingCaptureTexts =>
      List.unmodifiable(_captureTexts);

  /// Which capture each native prompt key fed, for the prompt's Add details.
  final Map<String, String> _captureByPromptKey = {};
  static const _promptKeysKept = 200;

  /// The capture whose details the owner asked to add from a prompt. The
  /// add sheet takes it with [takeCaptureRequest].
  String? get captureRequest => _captureRequest;
  String? _captureRequest;

  /// Opens the capture behind a prompt. Returns false for an unknown key or
  /// a capture that is no longer waiting.
  bool requestCaptureFromPrompt(String key) {
    final id = _captureByPromptKey[key];
    if (id == null) return false;
    final waiting = captureQueue.captures.any(
      (c) => c.id == id && c.status == CaptureStatus.pending,
    );
    if (!waiting) return false;
    _captureRequest = id;
    _notifyListeners();
    return true;
  }

  String? takeCaptureRequest() {
    final id = _captureRequest;
    _captureRequest = null;
    return id;
  }

  /// The icon shortcut waiting to open its page. The shell takes it with
  /// [takeShortcutRequest].
  AppShortcut? get shortcutRequest => _shortcutRequest;
  AppShortcut? _shortcutRequest;

  void requestShortcut(AppShortcut shortcut) {
    _shortcutRequest = shortcut;
    _notifyListeners();
  }

  AppShortcut? takeShortcutRequest() {
    final shortcut = _shortcutRequest;
    _shortcutRequest = null;
    return shortcut;
  }

  /// What was tapped on a home screen widget, waiting to open its page.
  WidgetRequest? get widgetRequest => _widgetRequest;
  WidgetRequest? _widgetRequest;

  void requestWidget(WidgetRequest request) {
    _widgetRequest = request;
    _notifyListeners();
  }

  WidgetRequest? takeWidgetRequest() {
    final request = _widgetRequest;
    _widgetRequest = null;
    return request;
  }

  /// The statement another app shared, waiting to open its page.
  SharedFile? get sharedStatement => _sharedStatement;
  SharedFile? _sharedStatement;

  void requestSharedStatement(SharedFile file) {
    _sharedStatement = file;
    _notifyListeners();
  }

  SharedFile? takeSharedStatement() {
    final file = _sharedStatement;
    _sharedStatement = null;
    return file;
  }

  /// The payment reminder waiting to open its page. The shell takes it with
  /// [takeReminderRequest].
  OpenedReminder? get reminderRequest => _reminderRequest;
  OpenedReminder? _reminderRequest;

  void requestReminder(OpenedReminder reminder) {
    _reminderRequest = reminder;
    _notifyListeners();
  }

  OpenedReminder? takeReminderRequest() {
    final reminder = _reminderRequest;
    _reminderRequest = null;
    return reminder;
  }

  /// Drops raw texts that storage has kept (or could not keep).
  void clearCaptureTexts(int count) =>
      _captureTexts.removeRange(0, count.clamp(0, _captureTexts.length));

  /// Categories picked on a payment pop-up, until the payment is saved.
  final Map<String, String> _pickedCategories = {};

  /// Learned category and account per payee, keyed by [payeeKey].
  final Map<String, PayeeRule> payeeRules = {};

  /// Replaces the capture queue and payee rules from storage or a backup.
  void loadCaptures({
    Iterable<PaymentCapture> captures = const [],
    Map<String, String> appLinkedAccounts = const {},
    Iterable<PayeeRule> rules = const [],
  }) {
    captureQueue = CaptureQueue(
      captures: captures,
      appLinkedAccounts: appLinkedAccounts,
    );
    payeeRules
      ..clear()
      ..addAll({for (final r in rules) r.payeeKey: r});
  }

  /// Parses and queues payment messages drained from the device. Messages
  /// that do not parse are dropped with their text. Returns how many
  /// captures were added or merged.
  int ingestCapturedMessages(Iterable<CapturedMessage> messages) {
    var changed = 0;
    for (final message in messages) {
      final parsed = parseMoneyMessage(
        source: message.source,
        sender: message.sender,
        text: message.text,
        receivedAt: message.receivedAt,
      );
      if (parsed == null) continue;
      final outcome = captureQueue.ingest(
        parsed,
        possibleRepost: message.possibleDuplicate,
      );
      final capture = outcome.capture;
      if (capture == null) continue;
      changed++;
      // The bank's message can bring the reference after the payment was
      // saved. A statement row with it is then known too.
      if ((capture.upiRef, capture.transactionId) case (
        final ref?,
        final record?,
      )) {
        matchedImports.putIfAbsent('upi-ref:$ref', () => record);
      }
      _captureTexts.add((captureId: capture.id, message: message));
      if (message.key.isNotEmpty) {
        _captureByPromptKey.remove(message.key);
        _captureByPromptKey[message.key] = capture.id;
        if (_captureByPromptKey.length > _promptKeysKept) {
          _captureByPromptKey.remove(_captureByPromptKey.keys.first);
        }
      }
    }
    if (changed > 0) _notifyDurable();
    return changed;
  }

  final Map<String, GoldLoan> _goldLoans = {};

  /// Pledges are private, so Together shows none.
  List<GoldLoan> get ownGoldLoans => List.unmodifiable(_goldLoans.values);
  List<GoldLoan> get goldLoans =>
      workspace == 'me' ? List.unmodifiable(_goldLoans.values) : const [];
  List<Map<String, dynamic>> get personalGoldLoanData => [
    for (final loan in _goldLoans.values) loan.toJson(),
  ];
  void loadGoldLoans(Object? raw) {
    _goldLoans.clear();
    if (raw is List) {
      for (final row in raw.whereType<Map>()) {
        final loan = GoldLoan.fromJson(row);
        _goldLoans[loan.id] = loan;
      }
    }
  }

  SavingsPlanning _savings = SavingsPlanning();
  Map<String, Object> get savingsPlanning => _savings.toJson();

  /// Records made by paying a plan, so they are not everyday spending.
  Set<String> get plannedRecordIds => _savings.paymentOccurrences.keys.toSet();
  void loadSavingsPlanning(Object? raw) {
    _savings = SavingsPlanning.fromJson(raw);
  }

  /// The owner's own categories and labels, and new looks for ready-made ones.
  RecordTags tags = RecordTags();

  /// Custom private "For" names (e.g., "Mum", "Me + Anu"). Never shared.
  final List<String> _spentForChoices = [];
  List<String> get spentForChoices => List.unmodifiable(_spentForChoices);

  List<String> get availableSpentFor => recipient.spentForChoices(
    saved: _spentForChoices,
    transactions: _repo.transactionsFor('me'),
    items: _items.where((i) => i.workspace == 'me'),
  );

  bool get hasOtherSpentFor =>
      workspace == 'me' &&
      recipient.hasOtherSpentFor(
        _repo.transactionsFor('me'),
        _items.where((i) => i.workspace == 'me'),
      );

  void _rememberSpentFor(String? raw) {
    final clean = recipient.normalizeSpentFor(raw);
    if (clean == null) return;
    final key = recipient.spentForKey(clean);
    if (key == 'me' || key == 'household') return;
    if (_spentForChoices.any((c) => recipient.spentForKey(c) == key)) return;
    _spentForChoices.add(clean);
  }

  void addSpentForChoice(String name) {
    final before = _spentForChoices.length;
    _rememberSpentFor(name);
    if (_spentForChoices.length != before) _notifyDurable();
  }

  void loadSpentForChoices(Iterable<String> choices) {
    _spentForChoices.clear();
    for (final name in choices) {
      _rememberSpentFor(name);
    }
  }

  bool autoSms = false;
  int? _captureAutoSaveLimit;
  List<StatementLine> smsCandidates = [];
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

  /// Home section keys in the owner's chosen order; unknown keys are ignored
  /// and missing ones fall back to the default order. Kept on this device.
  List<String> homeOrder = const [];
  void setHomeOrder(List<String> order) {
    homeOrder = List.unmodifiable(order);
    _notifyDurable();
  }

  void setLock(bool value) {
    lockEnabled = value;
    _notifyDurable();
  }

  /// Carries over from [device] what an older cloud copy could not hold, so
  /// restoring one does not erase it. Lists are kept only when the copy came
  /// from a server without them ([keepLists]).
  void keepFromDevice(AppController device, {required bool keepLists}) {
    appearance = device.appearance;
    homeOrder = device.homeOrder;
    tags = device.tags;
    _captureAutoSaveLimit = device._captureAutoSaveLimit;
    history
      ..clear()
      ..addAll(device.history);
    final accounts = {for (final a in _repo.accountsFor('me')) a.id};
    loadGoldLoans([
      for (final loan in device.personalGoldLoanData)
        if (accounts.contains(loan['id'])) loan,
    ]);
    if (!keepLists) return;
    _lists.addAll(device._lists);
    _listItems.addAll(device._listItems);
    _listMembers.addAll(device._listMembers);
    _listEntries.addAll(device._listEntries);
    _listEntryItems.addAll(device._listEntryItems);
    _listEntryShares.addAll(device._listEntryShares);
    _listPayments.addAll(device._listPayments);
  }

  /// Populates cached state from the database in O(n) without triggering per-row
  /// listener notifications during initial load.
  void hydrateFromDb({
    required bool visible,
    required bool lock,
    required bool smsEnabled,
    int? captureAutoSave,
    required Set<String> hidden,
    List<String> order = const [],
    required Iterable<Budget> loadedBudgets,
    required Iterable<PlannerItem> loadedItems,
    required Iterable<Debt> loadedDebts,
    required Map<String, String> loadedMatched,
    required Iterable<Map<String, dynamic>> loadedHistory,
    Iterable<AppList> loadedLists = const [],
    Iterable<ListItem> loadedListItems = const [],
    Iterable<ListMember> loadedListMembers = const [],
    Iterable<ListEntry> loadedListEntries = const [],
    Iterable<ListEntryItem> loadedListEntryItems = const [],
    Iterable<ListEntryShare> loadedListEntryShares = const [],
    Iterable<ListPayment> loadedListPayments = const [],
    bool debtMigratedV1 = false,
    ({int converted, int needsReview, bool dismissed})? debtNotice,
    String? theme,
    Object? savingsPlanning,
    Object? goldLoanData,
    Object? togetherLists,
  }) {
    showBalance = visible;
    if (theme != null) appearance = AppController.normalizeAppearance(theme);
    lockEnabled = lock;
    autoSms = smsEnabled;
    _captureAutoSaveLimit = captureAutoSave;
    loadSavingsPlanning(savingsPlanning);
    loadGoldLoans(goldLoanData);
    hiddenSections = {...hidden};
    homeOrder = List.unmodifiable(order);
    debtRepaymentsMigratedV1 = debtMigratedV1;
    debtRepaymentMigrationNotice = debtNotice;
    _budgets
      ..clear()
      ..addAll(loadedBudgets);
    _items
      ..clear()
      ..addAll(loadedItems);
    _debts
      ..clear()
      ..addAll(loadedDebts);
    _lists
      ..clear()
      ..addAll(loadedLists);
    _listItems
      ..clear()
      ..addAll(loadedListItems);
    _listMembers
      ..clear()
      ..addAll([
        // Lists made before a name was known saved the 'there' placeholder.
        for (final member in loadedListMembers)
          member.isMe && member.name == 'there'
              ? member.copyWith(name: ListMember.unnamedMe)
              : member,
      ]);
    _listEntries
      ..clear()
      ..addAll(loadedListEntries);
    _listEntryItems
      ..clear()
      ..addAll(loadedListEntryItems);
    _listEntryShares
      ..clear()
      ..addAll(loadedListEntryShares);
    _listPayments
      ..clear()
      ..addAll(loadedListPayments);
    (this as AppController)._loadTogetherLists(togetherLists);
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
    _repo = restored._repo;
    loadGoldLoans(restored.personalGoldLoanData);
    _savings = SavingsPlanning.fromJson(restored.savingsPlanning);
    matchedImports
      ..clear()
      ..addAll(restored.matchedImports);
    loadCaptures(
      captures: restored.captureQueue.captures,
      appLinkedAccounts: restored.captureQueue.appLinkedAccounts,
      rules: restored.payeeRules.values,
    );
    _budgets
      ..removeWhere((b) => b.workspaceId == 'me')
      ..addAll(restored._budgets.where((b) => b.workspaceId == 'me'));
    _items
      ..removeWhere((i) => i.workspace == 'me')
      ..addAll(restored._items.where((i) => i.workspace == 'me'));
    _debts
      ..removeWhere((d) => d.workspaceId == 'me')
      ..addAll(restored._debts.where((d) => d.workspaceId == 'me'));
    // Children go with their list, including a list both books hold, so no
    // row is kept twice.
    final oldLists = {
      for (final l in _lists)
        if (l.workspaceId == 'me') l.id,
    };
    final newLists = {
      for (final l in restored._lists)
        if (l.workspaceId == 'me') l.id,
    };
    final replacedLists = {...oldLists, ...newLists};
    final newEntries = {
      for (final e in restored._listEntries)
        if (newLists.contains(e.listId)) e.id,
    };
    final replacedEntries = {
      for (final e in _listEntries)
        if (replacedLists.contains(e.listId)) e.id,
      ...newEntries,
    };
    _lists
      ..removeWhere((l) => replacedLists.contains(l.id))
      ..addAll(restored._lists.where((l) => newLists.contains(l.id)));
    _listItems
      ..removeWhere((i) => replacedLists.contains(i.listId))
      ..addAll(restored._listItems.where((i) => newLists.contains(i.listId)));
    _listMembers
      ..removeWhere((m) => replacedLists.contains(m.listId))
      ..addAll(restored._listMembers.where((m) => newLists.contains(m.listId)));
    _listEntries
      ..removeWhere((e) => replacedLists.contains(e.listId))
      ..addAll(restored._listEntries.where((e) => newLists.contains(e.listId)));
    _listEntryItems
      ..removeWhere((i) => replacedEntries.contains(i.entryId))
      ..addAll(
        restored._listEntryItems.where((i) => newEntries.contains(i.entryId)),
      );
    _listEntryShares
      ..removeWhere((s) => replacedEntries.contains(s.entryId))
      ..addAll(
        restored._listEntryShares.where((s) => newEntries.contains(s.entryId)),
      );
    _listPayments
      ..removeWhere((p) => replacedLists.contains(p.listId))
      ..addAll(
        restored._listPayments.where((p) => newLists.contains(p.listId)),
      );
    history
      ..clear()
      ..addAll(restored.history);
    showBalance = restored.showBalance;
    appearance = restored.appearance;
    autoSms = restored.autoSms;
    _captureAutoSaveLimit = restored._captureAutoSaveLimit;
    hiddenSections = {...restored.hiddenSections};
    homeOrder = restored.homeOrder;
    tags = restored.tags;
    loadSpentForChoices(restored.spentForChoices);
    debtRepaymentsMigratedV1 = restored.debtRepaymentsMigratedV1;
    debtRepaymentMigrationNotice = restored.debtRepaymentMigrationNotice;
    (this as AppController).migrateLegacyShoppingPlans();
    (this as AppController).migrateLegacyDebtRepayments();
    _notifyDurable();
  }

  final LocalPairingService pairing;
  String _workspace = 'me';
  bool showBalance = true;

  /// Colour scheme choice: 'system' follows the phone, or 'light' / 'dark'.
  String appearance = 'system';
  void setAppearance(String value) {
    final next = AppController.normalizeAppearance(value);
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
    // Together budgets always count everyone.
    final stored = budget.workspaceId == 'together' && !budget.everyone
        ? Budget(
            id: budget.id,
            workspaceId: budget.workspaceId,
            title: budget.title,
            limitPaise: budget.limitPaise,
            category: budget.category,
            periodMonths: budget.periodMonths,
            startDate: budget.startDate,
            endDate: budget.endDate,
            everyone: true,
          )
        : budget;
    _budgets.removeWhere(
      (existing) =>
          existing.id == stored.id &&
          existing.workspaceId == stored.workspaceId,
    );
    _budgets.add(stored);
    _notifyDurable();
  }

  void deleteBudget(String id) {
    _budgets.removeWhere((b) => b.id == id && b.workspaceId == workspace);
    _notifyDurable();
  }

  /// Illustrative profile name for the demo.
  final String profileName;

  /// The owner's name, or null when nobody has given one. An offline book is
  /// opened with the placeholder 'there'.
  String? get ownName {
    final name = profileName.trim();
    return name.isEmpty || name == 'there' ? null : name;
  }

  final bool local;
  final List<PlannerItem> _items = [];
  List<PlannerItem> itemsFor(String space) =>
      List.unmodifiable(_items.where((i) => i.workspace == space));
  List<PlannerItem> get items => itemsFor(workspace);

  final List<Debt> _debts = [];
  List<Debt> debtsFor(String space) =>
      List.unmodifiable(_debts.where((d) => d.workspaceId == space));
  List<Debt> get debts => debtsFor(workspace);

  final List<AppList> _lists = [];
  final List<ListItem> _listItems = [];
  final List<ListMember> _listMembers = [];
  final List<ListEntry> _listEntries = [];
  final List<ListEntryItem> _listEntryItems = [];
  final List<ListEntryShare> _listEntryShares = [];
  final List<ListPayment> _listPayments = [];
  bool debtRepaymentsMigratedV1 = false;
  ({int converted, int needsReview, bool dismissed})?
  debtRepaymentMigrationNotice;

  bool _isPledgeRecord(LedgerTransaction t) =>
      t.workspaceId == 'me' &&
      _goldLoans.values.any(
        (l) =>
            l.payments.any(
              (p) =>
                  t.id == p.matchId ||
                  t.id == '${p.id}-${l.id}' ||
                  t.id == '${p.id}-expense',
            ) ||
            l.terms.any(
              (term) =>
                  term.paidFee > 0 &&
                  t.id ==
                      'pledge-fee-${l.id}-${term.start.microsecondsSinceEpoch}',
            ),
      );

  /// [debt] with the payment [old] records changed to [replacement], or taken
  /// back when that is null.
  Debt _withPaymentRevised(
    Debt debt,
    LedgerTransaction old,
    LedgerTransaction? replacement,
  ) {
    final id = _DebtWorkflow._paymentStamp.firstMatch(old.id)?.group(1);
    final interest = _interestDebtId(old) != null;
    final paise = replacement?.amountPaise ?? 0;
    return debt.copyWith(
      payments: [
        for (final p in debt.payments)
          if (p.id != (id ?? old.id))
            p
          else if (DebtPayment(
                id: p.id,
                date: replacement != null && (!interest || p.principal == 0)
                    ? replacement.date
                    : p.date,
                principal: interest ? p.principal : paise,
                interest: interest ? paise : p.interest,
              )
              case final next when next.principal + next.interest > 0)
            next,
      ],
    );
  }

  void revise(LedgerTransaction old, LedgerTransaction? replacement) {
    if (old.workspaceId == 'together' && !linked) return;
    if (!_repo.transactionsFor(old.workspaceId).contains(old)) {
      throw StateError('Record changed');
    }
    if (replacement != null &&
        (replacement.id != old.id ||
            replacement.workspaceId != old.workspaceId)) {
      throw StateError('Invalid revision');
    }
    if (_isPledgeRecord(old)) {
      throw StateError('This record belongs to a gold loan receipt.');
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
    final debtId = old.settlesDebtId ?? _repaymentDebtId(old);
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
            ? debt.closedDate ?? replacement!.date
            : null,
        clearClosedDate: status == DebtStatus.active,
      );
    }
    if (debtIndex >= 0 && replacement != null) {
      final debt = revisedDebt ?? _debts[debtIndex];
      final closed = debt.closedDate;
      // The record that closed the debt moved, so the latest repayment left
      // now closes it.
      if (debt.status == DebtStatus.repaid &&
          closed != null &&
          savingsDay(closed) == savingsDay(old.date) &&
          savingsDay(old.date) != savingsDay(replacement.date)) {
        var latest = replacement.date;
        for (final record in _repo.transactionsFor(old.workspaceId)) {
          if (record.id != old.id &&
              (record.settlesDebtId ?? _repaymentDebtId(record)) == debt.id &&
              record.date.isAfter(latest)) {
            latest = record.date;
          }
        }
        revisedDebt = debt.copyWith(
          closedDate: DateTime(latest.year, latest.month, latest.day),
        );
      }
    }
    final paidIndex = switch (_debtPaidBy(old)) {
      null => -1,
      final id => _debts.indexWhere(
        (debt) => debt.id == id && debt.workspaceId == old.workspaceId,
      ),
    };
    if (paidIndex >= 0) {
      final debt = revisedDebt ?? _debts[paidIndex];
      if (debt.payments.isNotEmpty) {
        revisedDebt = _withPaymentRevised(debt, old, replacement);
      }
    }
    final lists = this as AppController;
    final resized =
        replacement != null && replacement.amountPaise != old.amountPaise
        ? lists._splitEntryPaidWith(old)
        : null;
    final settled =
        replacement != null && replacement.amountPaise != old.amountPaise
        ? lists._splitPaymentRecordedBy(old)
        : null;
    final listId = resized?.listId ?? settled?.listId;
    if (listId != null && (lists.listById(listId)?.isLocked ?? false)) {
      throw StateError('Unlock its split list first to change the amount.');
    }
    audit(
      old.workspaceId,
      replacement == null ? 'Deleted' : 'Before edit',
      old,
    );
    if (replacement == null) {
      matchedImports.removeWhere((k, id) => id == old.id);
      (this as AppController)._unlinkDeletedTransactionFromLists(old.id);
      if (old.workspaceId == 'me') {
        captureQueue.onTransactionDeleted(old.id);
        _savings.fundingByTransfer.remove(old.id);
        _savings.goalByPurchase.remove(old.id);
        _savings.paymentOccurrences.remove(old.id);
      }
    } else if (old.settlesListPaymentId != null &&
        replacement.kind != TransactionKind.repayment) {
      (this as AppController)._unlinkDeletedTransactionFromLists(old.id);
    }
    _repo.removeTransaction(old.workspaceId, old.id);
    if (replacement != null) {
      var next = replacement;
      if (next.payee != null &&
          (next.workspaceId == 'together' ||
              next.visibility == Visibility.shared)) {
        next = next.revised(clearPayee: true);
      }
      if (next.workspaceId == 'together' ||
          next.visibility == Visibility.shared ||
          next.kind != TransactionKind.expense) {
        if (next.spentFor != null) next = next.revised(clearSpentFor: true);
      } else {
        final clean = recipient.normalizeSpentFor(next.spentFor);
        if (clean != next.spentFor) {
          next = next.revised(spentFor: clean, clearSpentFor: clean == null);
        }
        _rememberSpentFor(clean);
      }
      _repo.addTransaction(next);
    }
    if (revisedDebt != null) _debts[paidIndex] = revisedDebt;
    if (resized != null) lists._resizeSplitEntry(resized, replacement!);
    if (settled != null) lists._resizeSplitPayment(settled, replacement!);
    _notifyDurable();
  }

  LedgerTransaction _valuationPosting(
    LedgerAccount account, {
    required String workspace,
    required String title,
    required DateTime date,
    required int difference,
    String? id,
  }) => LedgerTransaction(
    id: id ?? 'value-${DateTime.now().microsecondsSinceEpoch}',
    workspaceId: workspace,
    title: title,
    date: date,
    kind: TransactionKind.transfer,
    category: 'Valuation adjustment',
    accountLabel: account.name,
    visibility: account.visibility,
    status: RecordStatus.verified,
    postings: [Posting(account.id, difference), Posting('equity', -difference)],
  );

  /// Takes [change] into the first valuation of its account after [date], so
  /// what the investment was worth on that later day stays as it was checked.
  bool _shiftNextValuation(
    Posting change,
    DateTime date, {
    String workspaceId = 'me',
  }) {
    final end = DateTime(date.year, date.month, date.day + 1);
    LedgerTransaction? next;
    for (final t in _repo.transactionsFor(workspaceId)) {
      if (t.isValuation &&
          !t.date.isBefore(end) &&
          t.postings.any((p) => p.accountId == change.accountId) &&
          (next == null || t.date.isBefore(next.date))) {
        next = t;
      }
    }
    // An explicitly applied valuation can have no posting when its amount
    // already matched the balance. It still fixes the value on its day.
    final anchors =
        itemsFor(workspaceId)
            .where(
              (item) =>
                  item.tracksValuationApplication &&
                  item.done &&
                  item.account == change.accountId &&
                  item.date != null &&
                  !item.date!.isBefore(end),
            )
            .toList()
          ..sort((a, b) => a.date!.compareTo(b.date!));
    final anchor = anchors.firstOrNull;
    if (anchor != null &&
        (next == null ||
            paymentDay(anchor.date!).isBefore(paymentDay(next.date)))) {
      final account = _repo
          .accountsFor(workspaceId)
          .firstWhere((a) => a.id == change.accountId);
      addTransaction(
        _valuationPosting(
          account,
          workspace: workspaceId,
          title: anchor.title,
          date: anchor.date!,
          difference: change.amountPaise,
          id: 'value-${anchor.id}',
        ),
      );
      return true;
    }
    if (next == null) return false;
    final paise = next.balanceAdjustmentPaise! + change.amountPaise;
    revise(
      next,
      paise == 0
          ? null
          : next.revised(
              postings: [
                Posting(change.accountId, paise),
                Posting('equity', -paise),
              ],
            ),
    );
    return true;
  }

  /// Deletes [record]. Returns a way to put it back, or null when deleting it
  /// also changed a debt, list, goal, bill, refund or captured payment.
  /// A legacy valuation that shifted a later value has no undo.
  void Function()? deleteRecord(LedgerTransaction record) {
    final id = record.id;
    final alone =
        record.refundOf == null &&
        record.settlesDebtId == null &&
        _debtPaidBy(record) == null &&
        record.settlesListPaymentId == null &&
        record.linkedListId == null &&
        !_lists.any((l) => l.linkedTransactionIds.contains(id)) &&
        !_listEntries.any((e) => e.linkedTransactionId == id) &&
        !_listPayments.any((p) => p.linkedTransactionId == id) &&
        captureQueue.forTransaction(id) == null &&
        !_savings.fundingByTransfer.containsKey(id) &&
        !_savings.goalByPurchase.containsKey(id) &&
        !_savings.paymentOccurrences.containsKey(id);
    final imports = {
      for (final e in matchedImports.entries)
        if (e.value == id) e.key: id,
    };
    Set<String> held() => {
      for (final a in _repo.accountsFor(record.workspaceId))
        if (record.postings.any((p) => p.accountId == a.id)) a.id,
    };
    final before = held();
    final applied = record.isValuation
        ? itemsFor(record.workspaceId)
              .where(
                (item) =>
                    item.tracksValuationApplication &&
                    item.done &&
                    'value-${item.id}' == id,
              )
              .firstOrNull
        : null;
    if (applied != null && alone) {
      return _deleteAppliedValuation(record, applied);
    }
    final shifted = _asOneChange(() {
      revise(record, null);
      if (!record.isValuation) return false;
      final posting = record.postings.firstWhere(
        (p) => p.accountId != 'equity',
      );
      return _shiftNextValuation(
        posting,
        record.date,
        workspaceId: record.workspaceId,
      );
    });
    if (shifted || !alone) return null;
    return () {
      final space = record.workspaceId;
      if (_repo.transactionsFor(space).any((t) => t.id == id) ||
          imports.keys.any(matchedImports.containsKey) ||
          !held().containsAll(before)) {
        return;
      }
      _repo.addTransaction(record);
      matchedImports.addAll(imports);
      audit(space, 'Restored', record);
      _notifyDurable();
    };
  }

  /// Undo restores both the dated posting and any later valuation it shifted.
  void Function() _deleteAppliedValuation(
    LedgerTransaction record,
    PlannerItem applied,
  ) {
    final space = record.workspaceId;
    final accountId = applied.account;
    Map<String, LedgerTransaction> adjustments() => {
      for (final t in _repo.transactionsFor(space))
        if (t.isValuation && t.postings.any((p) => p.accountId == accountId))
          t.id: t,
    };
    final before = adjustments();
    final pending = PlannerItem.fromJson({...applied.toJson(), 'done': false});
    final posting = record.postings.firstWhere((p) => p.accountId == accountId);
    _asOneChange(() {
      revise(record, null);
      _items[_items.indexOf(applied)] = pending;
      _shiftNextValuation(posting, record.date, workspaceId: space);
      _notifyDurable();
    });
    final after = adjustments();
    final affected = {
      for (final id in {...before.keys, ...after.keys})
        if (before[id] != after[id]) id,
    };
    return () {
      final index = _items.indexOf(pending);
      if (index < 0 ||
          (space == 'together' && !linked) ||
          !_repo.accountsFor(space).any((a) => a.id == accountId)) {
        return;
      }
      final current = adjustments();
      if (current.length != after.length ||
          after.entries.any((e) => current[e.key] != e.value) ||
          _repo.transactionsFor(space).any((t) => t.id == record.id)) {
        return;
      }
      _asOneChange(() {
        for (final id in affected) {
          if (after.containsKey(id)) _repo.removeTransaction(space, id);
          if (before[id] case final t?) _repo.addTransaction(t);
        }
        _items[index] = applied;
        audit(space, 'Restored', record);
        _notifyDurable();
      });
    };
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
    DepositTerms? depositTerms,
    OfflineGoldPlanDetails? offlineGoldPlan,
    EarlierInstalments? earlierInstalments,
    GoldHolding? goldHolding,
    bool forgetGoldWeight = false,
  }) {
    if (a.visibility == Visibility.shared && !linked) return;
    final space = a.visibility == Visibility.shared ? 'together' : 'me';
    final current = _repo
        .accountsFor(space)
        .where((x) => x.id == a.id)
        .firstOrNull;
    if (name.trim().isEmpty ||
        current == null ||
        _goldLoans.containsKey(a.id)) {
      return;
    }
    final requestedIcon = icon ?? current.icon;
    final nextType = TermDepositType.fromIcon(requestedIcon);
    if (nextType != null &&
        (space != 'me' || current.kind != AccountKind.asset)) {
      return;
    }
    if (current.termDepositType != null && nextType == null) return;
    final nextGoldType = GoldInvestmentType.fromIcon(requestedIcon);
    const offline = GoldInvestmentType.offlinePlan;
    if ((current.goldInvestmentType == offline && nextGoldType != offline) ||
        (nextGoldType == offline &&
            (space != 'me' || current.kind != AccountKind.asset)) ||
        (offlineGoldPlan != null && nextGoldType != offline)) {
      return;
    }
    if (depositTerms != null && nextType == null) return;
    final weighed = LedgerAccount(
      id: current.id,
      name: current.name,
      kind: current.kind,
      ownerId: current.ownerId,
      visibility: current.visibility,
      icon: requestedIcon,
    ).hasGoldWeight;
    if (!weighed || forgetGoldWeight) {
      _savings.goldHoldings.remove(current.id);
    } else if (goldHolding != null) {
      final old = _savings.goldHoldings[current.id];
      if (old?.weightMg != goldHolding.weightMg ||
          old?.purity != goldHolding.purity) {
        _storeGoldHolding(current.id, goldHolding);
      }
    }
    if (offlineGoldPlan != null) {
      _storeOfflineGoldPlan(current.id, offlineGoldPlan);
    }
    if (depositTerms != null) {
      _storeDepositTerms(
        current.id,
        depositTerms,
        preserveMaturity: _hasDepositPayout(current),
      );
    }
    if (nextType != TermDepositType.recurring) {
      _savings.earlierInstalments.remove(current.id);
    } else if (earlierInstalments != null) {
      _storeEarlierInstalments(current, earlierInstalments);
    }
    _repo.updateAccount(
      LedgerAccount(
        id: a.id,
        name: name.trim(),
        kind: a.kind,
        ownerId: a.ownerId,
        visibility: a.visibility,
        openingPaise: opening,
        icon: requestedIcon,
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

  List<PlannerItem> _accountPlanLinks(LedgerAccount account) => _items
      .where(
        (item) =>
            item.workspace == 'me' &&
            (item.account == account.id ||
                item.destinationAccount == account.id),
      )
      .toList();

  /// Only the investment's own pending funding plans can be removed with
  /// it. Other account references and anything recorded still require archive.
  List<PlannerItem> pendingFundingPlansForDeletion(LedgerAccount account) =>
      _accountPlanLinks(account)
          .where(
            (item) =>
                isInvestmentHolding(account) &&
                item.isTransfer &&
                !item.done &&
                item.destinationAccount == account.id &&
                item.account != account.id,
          )
          .toList();

  String? accountDeletionBlock(LedgerAccount account) {
    if (!account.isFinancialAccount ||
        account.visibility != Visibility.private ||
        account.id == 'cash') {
      return 'This account cannot be deleted.';
    }
    if (!_repo.accountsFor('me').contains(account)) {
      return 'This account has changed. Reopen it to delete.';
    }
    if (_goldLoans.containsKey(account.id)) {
      return 'This account tracks a gold pledge.';
    }
    return _linkedDeletionBlock(account);
  }

  String? _linkedDeletionBlock(LedgerAccount account) {
    final id = account.id;
    if (_repo
            .transactionsFor('me')
            .any(
              (record) =>
                  record.postings.any((posting) => posting.accountId == id),
            ) ||
        _debts.any(
          (debt) => debt.workspaceId == 'me' && debt.accountId == id,
        ) ||
        _savings.fundingByTransfer.values.any(
          (link) => link.fromAccountId == id || link.toAccountId == id,
        )) {
      return 'This account has recorded activity. Archive it to keep its history.';
    }
    final pending = pendingFundingPlansForDeletion(account);
    if (_accountPlanLinks(account).any((item) => !pending.contains(item))) {
      return 'This account is linked to other plans. Update those plans or archive the account.';
    }
    return null;
  }

  bool deleteAccount(
    LedgerAccount account, {
    List<PlannerItem> confirmedFundingPlans = const [],
  }) {
    if (accountDeletionBlock(account) != null) return false;
    final pending = pendingFundingPlansForDeletion(account);
    if (pending.length != confirmedFundingPlans.length ||
        !pending.every(confirmedFundingPlans.contains)) {
      return false;
    }
    for (final item in pending) {
      _items.remove(item);
      _savings.goalByPlan.remove(item.id);
    }
    _removeAccount(account);
    _notifyDurable();
    return true;
  }

  void _removeAccount(LedgerAccount account) {
    _repo.removeAccount(account);
    _savings.goalByFundedDeposit.remove(account.id);
    _savings.maturityByAccount.remove(account.id);
    _savings.annualRateByAccount.remove(account.id);
    _savings.offlineGoldPlans.remove(account.id);
    _savings.goldHoldings.remove(account.id);
    _savings.earlierInstalments.remove(account.id);
    _savings.debtPlan = _savings.debtPlan.without(account.id);
    _clearSmsAccountSelection(account.id);
  }

  void _clearSmsAccountSelection(String accountId);

  // A real balance supplied by the owner, kept only on this device.
  final _balanceChecks = <String, ({DateTime day, int amount})>{};

  bool canCheckBalance(LedgerAccount account) =>
      account.visibility == Visibility.private &&
      account.kind == AccountKind.asset &&
      !account.archived &&
      !isInvestmentHolding(account);

  Map<String, Object> get deviceBalanceChecks => {
    for (final entry in _balanceChecks.entries)
      entry.key: {
        'day': entry.value.day.toIso8601String(),
        'amount': entry.value.amount,
      },
  };

  void loadDeviceBalanceChecks(Object? raw) {
    _balanceChecks.clear();
    if (raw is! Map) return;
    for (final entry in raw.entries) {
      final value = entry.value;
      if (value is! Map || entry.key is! String || value['amount'] is! int) {
        continue;
      }
      final day = DateTime.tryParse('${value['day']}');
      if (day != null) {
        _balanceChecks[entry.key as String] = (
          day: day,
          amount: value['amount'] as int,
        );
      }
    }
  }

  LedgerAccount? get openBalanceGap {
    if (workspace != 'me' || _balanceChecks.isEmpty) return null;
    final records = _repo.transactionsFor('me');
    return activeAccounts.where((a) {
      final check = _balanceChecks[a.id];
      return check != null &&
          canCheckBalance(a) &&
          accountBalanceOn(a, records, check.day) != check.amount;
    }).firstOrNull;
  }

  /// Saves the observation beside the book without posting a record.
  bool saveBalanceCheck(
    LedgerAccount account, {
    required int expectedBalance,
    required int targetPaise,
  }) {
    if (!canCheckBalance(account)) return false;
    final now = DateTime.now();
    _verifyBalancePreview(account, 'me', expectedBalance, now);
    if (targetPaise == expectedBalance) {
      if (_balanceChecks.remove(account.id) != null) _notifyDurable();
    } else {
      _balanceChecks[account.id] = (
        day: DateTime(now.year, now.month, now.day),
        amount: targetPaise,
      );
      _notifyDurable();
    }
    return true;
  }

  void _verifyBalancePreview(
    LedgerAccount account,
    String space,
    int expectedBalance,
    DateTime now,
  ) {
    if (_goldLoans.containsKey(account.id)) {
      throw StateError('Record payments from Gold loans.');
    }
    final latest = _repo
        .accountsFor(space)
        .where((a) => a.id == account.id)
        .firstOrNull;
    if ((space == 'together' && !linked) ||
        latest != account ||
        accountBalanceOn(account, _repo.transactionsFor(space), now) !=
            expectedBalance) {
      throw StateError(
        'This account changed. Reopen Adjust balance to try again.',
      );
    }
  }

  /// Applies the previewed adjustment to the balance as of today.
  bool reconcileAccountBalance(
    LedgerAccount account, {
    required int expectedBalance,
    required int targetPaise,
    required BalanceAdjustmentMode mode,
  }) {
    final space = account.visibility == Visibility.shared ? 'together' : 'me';
    final now = DateTime.now();
    _verifyBalancePreview(account, space, expectedBalance, now);
    final delta = targetPaise - expectedBalance;
    if (delta == 0) return false;
    if (space == 'me') _balanceChecks.remove(account.id);
    if (mode == BalanceAdjustmentMode.opening) {
      editAccount(account, account.name, account.openingPaise + delta);
    } else {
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
        categoryChosen: true,
      );
    }
    return true;
  }

  int refundable(LedgerTransaction t) =>
      t.amountPaise -
      _repo
          .transactionsFor(t.workspaceId)
          .where((r) => r.refundOf == t.id)
          .fold<int>(0, (s, r) => s + r.amountPaise);
  void refund(LedgerTransaction t, int amount) {
    if ((t.workspaceId == 'together' && !linked) ||
        t.kind != TransactionKind.expense ||
        t.refundOf != null ||
        amount <= 0 ||
        amount > refundable(t) ||
        !_repo.transactionsFor(t.workspaceId).any((x) => x.id == t.id)) {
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
      spentFor: t.workspaceId == 'me' && t.visibility == Visibility.private
          ? t.spentFor
          : null,
      payee: t.payeeName.isEmpty ? null : t.payeeName,
      postings: [
        Posting(assetPosting.accountId, amount),
        Posting('expense', -amount),
      ],
    );
    _repo.addTransaction(refundTx);
    audit(t.workspaceId, 'Refund', refundTx);
    _notifyDurable();
  }

  void contribute(Goal goal, int amount) {
    final current = _editableGoal(goal);
    if (current == null || !goal.active || amount <= 0) return;
    final saved = current.savedUnits + amount;
    _updateGoal(
      current.withProgress(
        saved: saved,
        reachedDate: saved >= current.targetUnits ? DateTime.now() : null,
      ),
    );
    _notifyDurable();
  }

  List<Goal> _goalsFor(String space);
  Goal? _editableGoal(Goal requested);

  void _updateGoal(Goal goal) {
    if (goal.isGold) {
      _savings.goldGoals[goal.id] = goal;
    } else {
      _repo.updateGoal(goal);
    }
  }

  bool editGoal(
    Goal original, {
    required String title,
    required int target,
    required String note,
    required String icon,
    required DateTime? targetDate,
    int? saved,
  }) {
    final latest = allGoals
        .where(
          (goal) =>
              goal.id == original.id &&
              goal.workspaceId == original.workspaceId,
        )
        .firstOrNull;
    if (latest == null || title.trim().isEmpty || target <= 0) return false;
    if (latest.title != original.title ||
        latest.targetUnits != original.targetUnits ||
        latest.targetDate != original.targetDate ||
        latest.detail != original.detail ||
        latest.icon != original.icon ||
        latest.isGold != original.isGold) {
      return false;
    }
    final stored = _editableGoal(latest);
    if (stored == null || (saved != null && saved < 0)) return false;
    final own = saved ?? stored.savedUnits;
    final total = latest.savedUnits - stored.savedUnits + own;
    final reached = target == latest.targetUnits && own == stored.savedUnits
        ? stored.reachedDate
        : total >= target
        ? stored.reachedDate ?? DateTime.now()
        : null;
    _updateGoal(
      Goal(
        id: stored.id,
        workspaceId: stored.workspaceId,
        title: title.trim(),
        targetPaise: stored.isGold ? 0 : target,
        savedPaise: stored.isGold ? stored.savedPaise : own,
        targetGoldMg: stored.isGold ? target : null,
        savedGoldMg: stored.isGold ? own : stored.savedGoldMg,
        detail: note.trim(),
        icon: stored.isGold ? stored.icon : icon,
        targetDate: targetDate,
        paused: stored.paused,
        reachedDate: reached,
      ),
    );
    _notifyDurable();
    return true;
  }

  void setGoalPaused(Goal goal, bool paused) {
    final current = _editableGoal(goal);
    if (current == null || goal.completed || goal.paused == paused) {
      return;
    }
    _updateGoal(current.withProgress(paused: paused));
    _notifyDurable();
  }

  void markGoalReached(Goal goal) {
    final current = _editableGoal(goal);
    if (current == null || goal.completed) return;
    _updateGoal(
      current.withProgress(paused: false, reachedDate: DateTime.now()),
    );
    _notifyDurable();
  }

  CoupleLink get link => pairing.link;
  bool _onlineTogetherLinked = false;
  Future<void> Function(
    TogetherListsSnapshot snapshot,
    TogetherListsSnapshot shared,
  )?
  onSyncTogetherLists;

  /// The shared space the Together lists on this phone belong to.
  String? _listSpace;
  ({String memberId, String partnerId, String? partnerName})? _listHousehold;

  /// The Together lists as last shared with the partner.
  TogetherListsSnapshot _sharedLists = const TogetherListsSnapshot();
  int _listEdits = 0, _listEditsSent = 0;
  Future<void>? _sendingLists;

  void setOnlineTogetherLinked({required bool linked}) {
    if (_onlineTogetherLinked == linked) return;
    _onlineTogetherLinked = linked;
    if (!linked && _workspace == 'together') _workspace = 'me';
    _notifyListeners();
  }

  bool get linked => pairing.link.isLinked || _onlineTogetherLinked;
  String get workspace => linked ? _workspace : 'me';
  bool get together => workspace == 'together';

  List<LedgerTransaction> get transactions => _repo.transactionsFor(workspace);
  List<LedgerAccount> get accounts =>
      _repo.accountsFor(workspace).where((a) => a.isFinancialAccount).toList();
  List<LedgerAccount> activeAccountsFor(String space) => _repo
      .accountsFor(space)
      .where(
        (a) =>
            a.isFinancialAccount &&
            !a.archived &&
            !_goldLoans.containsKey(a.id),
      )
      .toList();

  /// Cash and bank accounts, plus credit cards when money is going out.
  Iterable<LedgerAccount> paymentAccountsFor(
    String space, {
    required bool paying,
  }) => activeAccountsFor(space).where(
    (account) =>
        account.kind == AccountKind.asset && !account.isInvestmentAccount ||
        paying &&
            account.icon == 'card' &&
            account.kind == AccountKind.liability,
  );

  List<LedgerAccount> get activeAccounts => activeAccountsFor(workspace);
  List<Goal> get goals => _goalsFor(workspace);

  /// Personal goals, plus shared goals while linked.
  List<Goal> get allGoals => [
    ..._goalsFor('me'),
    if (linked) ..._repo.goalsFor('together'),
  ];

  /// The month the dashboard summarises: the latest recorded activity.
  DateTime get month {
    final tx = transactions;
    final d = local || tx.isEmpty ? DateTime.now() : tx.first.date;
    return DateTime(d.year, d.month);
  }

  List<LedgerTransaction> get needsReview => _repo
      .transactionsFor('me')
      .where((t) => t.status == RecordStatus.needsReview)
      .toList();
  List<LedgerTransaction> get sharedTransactions =>
      linked ? _repo.transactionsFor('together') : const [];
  int get sharedBalance =>
      netSharedBalance(sharedTransactions, _repo.settlements);

  void setWorkspace(String value) {
    if (value == 'together' && !linked) return;
    _workspace = value;
    _notifyListeners();
  }

  void toggleBalance() {
    showBalance = !showBalance;
    _notifyDurable();
  }

  void addTransaction(LedgerTransaction t, {bool categoryChosen = false}) {
    if (t.payee != null &&
        (t.workspaceId == 'together' || t.visibility == Visibility.shared)) {
      t = t.revised(clearPayee: true);
    }
    if (t.workspaceId == 'together' ||
        t.visibility == Visibility.shared ||
        t.kind != TransactionKind.expense) {
      if (t.spentFor != null) t = t.revised(clearSpentFor: true);
    } else {
      final clean = recipient.normalizeSpentFor(t.spentFor);
      if (clean != t.spentFor) {
        t = t.revised(spentFor: clean, clearSpentFor: clean == null);
      }
      _rememberSpentFor(clean);
    }
    final rule = categoryChosen
        ? null
        : _items
              .where(
                (i) =>
                    i.workspace == t.workspaceId &&
                    i.type == PlanType.rule &&
                    i.title.trim().isNotEmpty &&
                    '${t.title}\n${t.payeeName}'.toLowerCase().contains(
                      i.title.trim().toLowerCase(),
                    ),
              )
              .firstOrNull;
    if (rule != null &&
        t.kind != TransactionKind.transfer &&
        t.kind != TransactionKind.repayment) {
      t = t.revised(category: rule.note);
    }
    audit(t.workspaceId, 'Added', t);
    _repo.addTransaction(t);
    _notifyDurable();
  }

  /// What the Quick log form starts from for a waiting capture: amount,
  /// time, payee, the suggested category and account, and for a refund of
  /// a recorded payment, that record. Null when the capture is not waiting.
  CaptureDraft? captureDraft(String id) {
    final capture = captureQueue[id];
    final amount = capture?.amountPaise;
    if (capture == null ||
        !(capture.isPromptable || capture.isPendingTopup) ||
        amount == null) {
      return null;
    }
    final match = matchAccount(
      capture,
      activeAccountsFor('me'),
      rules: payeeRules,
      appLinkedAccounts: captureQueue.appLinkedAccounts,
    );
    final history = _repo.transactionsFor('me');
    final suggestion = suggestCategory(capture, history, rules: payeeRules);
    final picked = _pickedCategories[id];
    final rule = ruleFor(capture, payeeRules);
    final topUp = capture.isPendingTopup;
    final refundTarget = capture.direction.isInflow
        ? captureQueue.refundTargetFor(id)
        : null;
    final original = refundTarget == null
        ? null
        : history
              .where((t) => t.id == refundTarget && refundable(t) >= amount)
              .firstOrNull;
    final self = this as AppController;
    final hasRepaymentMatch =
        capture.direction.isInflow &&
        original == null &&
        (self
                .lentDebtCandidatesForInflow(amount, title: capture.payeeName)
                .isNotEmpty ||
            self
                .openSplitRepaymentCandidates(amount, title: capture.payeeName)
                .isNotEmpty);
    final kind = switch (capture.direction) {
      _ when original != null => TransactionKind.expense,
      _ when hasRepaymentMatch => TransactionKind.repayment,
      final d when d.isInflow => TransactionKind.income,
      _ when topUp || match.transferToAccountId != null =>
        TransactionKind.transfer,
      _ => TransactionKind.expense,
    };
    final category = switch (kind) {
      TransactionKind.transfer => '',
      TransactionKind.repayment => 'Repayment',
      _ when original != null => original.category,
      TransactionKind.income => '',
      TransactionKind.expense => picked ?? suggestion.category ?? '',
    };
    return (
      captureId: id,
      payee: rule?.displayName ?? capture.payeeLabel,
      kind: kind,
      amountPaise: amount,
      date: capture.txnTime,
      category: category,
      categoryPicked:
          original != null ||
          (kind == TransactionKind.expense &&
              picked != null &&
              picked.trim().isNotEmpty),
      categories: kind == TransactionKind.expense && original == null
          ? {?picked, ?suggestion.category, ...suggestion.mostUsed}.toList()
          : const <String>[],
      accountId: match.accountId,
      toAccountId: kind == TransactionKind.transfer
          ? topUp
                ? upiLiteAccount(capture, activeAccountsFor('me'))?.id
                : match.transferToAccountId
          : null,
      refundOf: original?.id,
      always: rule?.preselectAlways ?? false,
    );
  }

  /// Saves [t] as the record of a waiting capture: links it by
  /// `capture:<id>` and `upi-ref:<ref>` so imports skip it, marks the
  /// capture recorded and learns the payee's category and account. Only the
  /// private book takes captures. Returns false when nothing was saved.
  bool recordCapture(
    String id,
    LedgerTransaction t, {
    bool always = false,
    bool categoryChosen = false,
  }) {
    final capture = captureQueue[id];
    if (capture == null ||
        capture.status != CaptureStatus.pending ||
        t.workspaceId != 'me') {
      return false;
    }
    final accountId = t.postings
        .where(
          (p) =>
              p.accountId != 'expense' &&
              p.accountId != 'income' &&
              p.accountId != 'equity',
        )
        .firstOrNull
        ?.accountId;
    matchedImports['capture:$id'] = t.id;
    if (capture.upiRef case final ref?) {
      matchedImports.putIfAbsent('upi-ref:$ref', () => t.id);
    }
    captureQueue.record(id, t.id, accountId: accountId);
    _pickedCategories.remove(id);
    if (t.kind != TransactionKind.transfer &&
        t.kind != TransactionKind.repayment &&
        t.refundOf == null &&
        t.category.trim().isNotEmpty) {
      final key =
          payeeKey(vpa: capture.payeeVpa) ?? payeeKey(name: capture.payeeName);
      final learned = learnPayeeRule(
        ruleFor(capture, payeeRules),
        key: key,
        choice: CaptureChoice(
          category: t.category.trim(),
          accountId: accountId,
        ),
        always: always,
        now: DateTime.now(),
      );
      if (learned != null) payeeRules[learned.payeeKey] = learned;
    }
    if (_captureRequest == id) _captureRequest = null;
    addTransaction(t, categoryChosen: categoryChosen);
    return true;
  }

  bool addAccount(
    LedgerAccount a, {
    DateTime? maturity,
    DepositTerms? depositTerms,
    OfflineGoldPlanDetails? offlineGoldPlan,
    InvestmentFunding? funding,
    GoldHolding? goldHolding,
  }) {
    if (a.visibility == Visibility.shared && !linked) return false;
    final supportsDeposit =
        a.visibility == Visibility.private && a.kind == AccountKind.asset;
    if (TermDepositType.fromIcon(a.icon) != null && !supportsDeposit) {
      return false;
    }
    if (depositTerms != null && a.termDepositType == null) return false;
    final offline = a.goldInvestmentType == GoldInvestmentType.offlinePlan;
    if (a.icon == GoldInvestmentType.offlinePlan.icon &&
        (!offline || !supportsDeposit)) {
      return false;
    }
    if (offlineGoldPlan != null && !offline) return false;
    if (goldHolding != null && !a.hasGoldWeight) return false;
    final preset = investmentFundingPreset(
      a.icon,
      product: a.investmentProduct,
    );
    final goalId = funding?.goalId;
    if (goalId != null &&
        !_goalsFor('me').any(
          (g) =>
              g.id == goalId && g.active && (!g.isGold || a.isGoldInvestment),
        )) {
      return false;
    }
    final fundingEnd = offline
        ? offlineGoldPlan?.maturity
        : depositTerms?.maturity ?? maturity;
    if (funding != null &&
        (!supportsDeposit ||
            preset == null ||
            funding.amountPaise <= 0 ||
            funding.intervalMonths < 0 ||
            funding.paidCount < 0 ||
            funding.paidCount >
                dueDatesThrough(
                  funding.dueDate,
                  DateTime.now(),
                  months: preset == PaymentPreset.fd
                      ? 0
                      : funding.intervalMonths,
                ) ||
            funding.sourceId == a.id ||
            !investmentFundingSources(
              preset,
              depositBank: a.bankDetails?.bankName,
            ).any(
              (source) =>
                  source.id == funding.sourceId &&
                  (goalId == null || source.kind == AccountKind.asset),
            ) ||
            (fundingEnd != null &&
                paymentDay(funding.dueDate).isAfter(paymentDay(fundingEnd))))) {
      return false;
    }
    _repo.addAccount(a);
    if (funding != null && preset != null) {
      final first = funding.dueDate;
      final due = dueDateAfter(
        first,
        funding.paidCount,
        months: funding.intervalMonths,
      );
      if (a.termDepositType == TermDepositType.recurring &&
          funding.paidCount > 0) {
        _savings.earlierInstalments[a.id] = EarlierInstalments(
          first: first,
          amountPaise: funding.amountPaise,
          count: funding.paidCount,
        );
      }
      // Nothing is left to plan once every payment up to maturity is made.
      if (fundingEnd == null ||
          !paymentDay(due).isAfter(paymentDay(fundingEnd))) {
        final planId = 'funding-${a.id}';
        if (goalId != null) _savings.goalByPlan[planId] = goalId;
        _items.add(
          PlannerItem(
            id: planId,
            workspace: 'me',
            type: PlanType.bill,
            title: a.name,
            date: due,
            anchorDay: first.day,
            amount: funding.amountPaise,
            account: funding.sourceId,
            destinationAccount: a.id,
            interval: preset == PaymentPreset.fd ? 0 : funding.intervalMonths,
            payment: PlannedPayment(preset: preset),
          ),
        );
      }
    }
    if (offlineGoldPlan != null) _storeOfflineGoldPlan(a.id, offlineGoldPlan);
    if (goldHolding != null) _storeGoldHolding(a.id, goldHolding);
    if (supportsDeposit) {
      _storeDepositTerms(
        a.id,
        depositTerms ?? DepositTerms(maturity: maturity),
      );
    }
    _notifyDurable();
    return true;
  }

  Iterable<LedgerAccount> investmentFundingSources(
    PaymentPreset preset, {
    String? depositBank,
  }) => activeAccountsFor('me').where(
    (a) =>
        !isInvestmentHolding(a) &&
        acceptsPaymentSource(a, preset, depositBank: depositBank),
  );

  bool isInvestmentHolding(LedgerAccount account);

  OfflineGoldPlanDetails? offlineGoldPlanDetails(LedgerAccount account) =>
      account.visibility == Visibility.private &&
          account.goldInvestmentType == GoldInvestmentType.offlinePlan
      ? _savings.offlineGoldPlans[account.id]
      : null;

  /// How much gold [account] holds, once the owner has said so.
  GoldHolding? goldHolding(LedgerAccount account) =>
      account.hasGoldWeight ? _savings.goldHoldings[account.id] : null;

  void _storeGoldHolding(String id, GoldHolding holding) =>
      _savings.goldHoldings[id] = GoldHolding(
        holding.weightMg,
        holding.purity,
        _goldMoneyMoved(id),
      );

  /// Money recorded in and out of an account, without changes in its value.
  int _goldMoneyMoved(String id) {
    var sum = 0;
    for (final t in _repo.transactionsFor('me')) {
      if (t.isValuation) continue;
      for (final p in t.postings) {
        if (p.accountId == id) sum += p.amountPaise;
      }
    }
    return sum;
  }

  /// Whether gold was bought or sold since the weight of [account] was saved.
  bool goldWeightOutdated(LedgerAccount account) {
    final holding = goldHolding(account);
    return holding != null && holding.movedPaise != _goldMoneyMoved(account.id);
  }

  void _storeOfflineGoldPlan(String id, OfflineGoldPlanDetails details) {
    if (details.isEmpty) {
      _savings.offlineGoldPlans.remove(id);
    } else {
      _savings.offlineGoldPlans[id] = details;
    }
  }

  bool _hasDepositPayout(LedgerAccount account);

  void _storeEarlierInstalments(
    LedgerAccount account,
    EarlierInstalments earlier,
  );

  void _storeDepositTerms(
    String id,
    DepositTerms terms, {
    bool preserveMaturity = false,
  }) {
    if (!preserveMaturity) {
      if (terms.maturity case final date?) {
        _savings.maturityByAccount[id] = DateTime(
          date.year,
          date.month,
          date.day,
        );
      } else {
        _savings.maturityByAccount.remove(id);
      }
    }
    final rate = terms.annualRateBasisPoints;
    if (rate != null && rate >= 0 && rate <= 10000) {
      _savings.annualRateByAccount[id] = rate;
    } else {
      _savings.annualRateByAccount.remove(id);
    }
  }

  void addGoal(Goal g) {
    if (g.isGold && g.workspaceId != 'me') return;
    if (g.workspaceId == 'together' && !linked) return;
    final goal = g.completed && g.reachedDate == null
        ? g.withProgress(reachedDate: DateTime.now())
        : g;
    if (goal.isGold) {
      _savings.goldGoals[goal.id] = goal;
    } else {
      _repo.addGoal(goal);
    }
    _notifyDurable();
  }

  void settleUp([int? amount]) {
    final net = sharedBalance;
    if (net == 0 ||
        !linked ||
        (amount != null && (amount <= 0 || amount > net.abs()))) {
      return;
    }
    _repo.addSettlement(
      Settlement(
        amountPaise: amount ?? net.abs(),
        fromMe: net < 0,
        date: DateTime.now(),
      ),
    );
    _notifyListeners();
  }

  CoupleLink generateCode() {
    final l = pairing.generateCode();
    _notifyListeners();
    return l;
  }

  void cancelInvite() {
    pairing.cancelInvite();
    _notifyListeners();
  }

  JoinResult joinWithCode(String code) {
    final r = pairing.joinWithCode(code);
    _notifyListeners();
    return r;
  }

  void simulatePartnerJoined() {
    pairing.simulatePartnerJoined();
    _notifyListeners();
  }

  /// Either person can opt out at any time. Personal data is untouched.
  void leaveCoupleMode() {
    pairing.leave();
    _workspace = 'me';
    _notifyListeners();
  }
}
