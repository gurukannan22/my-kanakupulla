import 'package:flutter/widgets.dart' hide Visibility;

import 'data/demo_repository.dart';
import 'domain/couple_link.dart';
import 'domain/ledger.dart';
import 'domain/budget.dart';

/// App-wide state: the personal ledger, the opt-in couple link and which
/// space is in view. 'together' is only reachable while linked.
class AppController extends ChangeNotifier {
  AppController({LedgerRepository? repo, DemoPairingService? pairing})
    : repo = repo ?? DemoRepository(),
      pairing = pairing ?? DemoPairingService();

  final LedgerRepository repo;
  final DemoPairingService pairing;
  String _workspace = 'me';
  bool showBalance = true;
  final List<Budget> _budgets = [];
  List<Budget> get budgets =>
      List.unmodifiable(_budgets.where((b) => b.workspaceId == workspace));
  void saveBudget(Budget budget) {
    if (budget.workspaceId == 'together' && !linked) return;
    _budgets.removeWhere((existing) => existing.id == budget.id);
    _budgets.add(budget);
    notifyListeners();
  }

  void deleteBudget(String id) {
    _budgets.removeWhere((b) => b.id == id && b.workspaceId == workspace);
    notifyListeners();
  }

  /// Illustrative profile name for the demo.
  final String profileName = 'Ananya';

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
    final d = tx.isEmpty ? DateTime.now() : tx.first.date;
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

  void addTransaction(LedgerTransaction t) {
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

  void settleUp() {
    final net = sharedBalance;
    if (net == 0) return;
    repo.addSettlement(
      Settlement(amountPaise: net.abs(), fromMe: net < 0, date: DateTime.now()),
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
