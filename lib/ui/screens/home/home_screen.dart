import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../planner/payment_shortfall.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../../../domain/budget.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planned_payment.dart';
import '../../../domain/planner.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/adaptive_pair.dart';
import '../../common/app_services.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_brand.dart';
import '../../common/control_animation.dart';
import '../../common/demo_footer.dart';
import '../../common/eyebrow.dart';
import '../../common/glass_press.dart';
import '../../common/goal_card.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/k_progress.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/push_page.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../common/workspace_switch.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../accounts/accounts_screen.dart';
import '../add_account/add_account_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../budget_editor/budget_editor.dart';
import '../budgets/budgets_screen.dart';
import '../debts/debts_screen.dart';
import '../import_review/import_review.dart';
import '../planner/plan_hub.dart';
import '../planner/plan_presentation.dart';
import '../planner/planner_screen.dart';
import '../reports/reports_screen.dart';
import 'month_card.dart';
import 'net_worth_card.dart';
import 'spending_card.dart';

part 'account_tile.dart';
part 'box_icon_button.dart';
part 'budget_line.dart';
part 'dash_card.dart';
part 'home_investments.dart';
part 'promo_card.dart';
part 'upcoming_bills_card.dart';
part 'wallet_accounts_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, required this.onTab, required this.onAdd});
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

/// Stored hidden-section keys mapped to the titles shown on Home.
const homeCardTitles = {
  'Spending breakdown': 'Expenses structure',
  'Recent transactions': 'Last records overview',
  'Net worth': 'Balance Trend',
  'Upcoming planned payments': 'Upcoming Planned Payments',
  'Monthly summary': 'Cash flow',
};

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });

  bool get _planning => _tabs.index == 1;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _push(Widget page) => pushPage(context, page);

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final tx = app.transactions;
    final goals = app.goals.where((g) => g.active).take(2).toList();
    final review = app.together ? 0 : app.pendingReviewCount;
    final nonInvestment = app.activeAccounts
        .where((a) => !app.isMatured(a) && !app.isInvestmentHolding(a))
        .toList();
    final everydayAccounts = nonInvestment
        .where((a) => !_isCreditCardAccount(a))
        .toList();
    final creditCards = nonInvestment.where(_isCreditCardAccount).toList();
    final everydayBalance = everydayAccounts.fold<int>(
      0,
      (sum, a) => sum + accountBalance(a, tx),
    );
    final cardsOwed = creditCards.fold<int>(0, (sum, c) {
      final bal = accountBalance(c, tx);
      return sum + (bal < 0 ? -bal : 0);
    });
    bool shown(String key) => !app.hiddenSections.contains(key);
    VoidCallback hide(String key) =>
        () => app.setHidden(key, true);

    return Column(
      children: [
        Container(
          decoration: BoxDecoration(
            color: K.appBar,
            border: Border(bottom: BorderSide(color: K.divider)),
          ),
          child: TabBar(
            controller: _tabs,
            onTap: (_) => HapticFeedback.selectionClick(),
            tabs: const [
              Tab(text: 'Accounts'),
              Tab(text: 'Budgets & Goals'),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              app.recordDueBills(DateTime.now());
              final sync = ref.read(personalSyncControlProvider);
              if (sync != null && sync.enabled && !sync.busy) {
                await sync.sync();
              }
            },
            child: SnappySwitcher(
              slideOffset: Offset(_planning ? .035 : -.035, 0),
              child: ListView(
                key: ValueKey(_planning),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(K.pad, 14, K.pad, 96),
                children: [
                  const WorkspaceSwitch(),
                if (_planning) ...[
                  _DashCard(
                    title: 'Budgets',
                    onMore: () => _push(const BudgetsScreen()),
                    child: app.budgets.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Set a limit for a category or your overall spending.',
                                    style: K.body,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => _push(const BudgetEditor()),
                                  child: const Text('Add budget'),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              for (final budget in app.budgets.take(3))
                                _BudgetLine(
                                  title: budget.title,
                                  spent: budgetSpent(budget, tx, app.month),
                                  limit: budget.limitPaise,
                                  hidden: !app.showBalance,
                                ),
                            ],
                          ),
                  ),
                  _DashCard(
                    title: 'Goals',
                    onMore: () => openGoals(context),
                    child: goals.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Set a target and track your progress.',
                                    style: K.body,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => openAddGoal(context),
                                  child: const Text('Create goal'),
                                ),
                              ],
                            ),
                          )
                        : Column(
                            children: [
                              for (final (i, goal) in goals.indexed) ...[
                                if (i > 0) const SizedBox(height: 10),
                                GoalCard(goal, toneIndex: i),
                              ],
                            ],
                          ),
                  ),
                ] else ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('My accounts', style: K.h2),
                            if (everydayAccounts.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              SnappySwitcher(
                                child: MoneyLabel(
                                  app.showBalance
                                      ? 'Total ${money(everydayBalance)} · ${everydayAccounts.length} active'
                                      : 'Total ₹ •••• · ${everydayAccounts.length} active',
                                  key: ValueKey((app.showBalance, everydayBalance, everydayAccounts.length)),
                                  style: K.small.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: K.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      _BoxIconButton(
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'View accounts',
                        onTap: () => _push(const AccountsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const _WalletAccountsGrid(),
                  if (creditCards.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Credit cards', style: K.h2),
                              const SizedBox(height: 2),
                              SnappySwitcher(
                                child: MoneyLabel(
                                  app.showBalance
                                      ? 'Owed ${money(cardsOwed)} · ${creditCards.length} ${creditCards.length == 1 ? 'card' : 'cards'}'
                                      : 'Owed ₹ •••• · ${creditCards.length} ${creditCards.length == 1 ? 'card' : 'cards'}',
                                  key: ValueKey((
                                    app.showBalance,
                                    cardsOwed,
                                    creditCards.length,
                                  )),
                                  style: K.small.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: K.muted,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _BoxIconButton(
                          icon: Icons.add_rounded,
                          tooltip: 'Add credit card',
                          onTap: () =>
                              openAddAccount(context, initialType: 'card'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const _CreditCardsGrid(),
                  ],
                  const _HomeInvestments(),
                  const SizedBox(height: 16),
                  const Padding(
                    padding: EdgeInsets.only(left: 2, bottom: 8),
                    child: Eyebrow('QUICK ACTIONS'),
                  ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _shortcut(
                          'Records',
                          Icons.receipt_long_outlined,
                          onTap: () => widget.onTab(1),
                        ),
                        _shortcut(
                          'Debts',
                          Icons.handshake_outlined,
                          page: const DebtsScreen(),
                        ),
                        _shortcut(
                          'Spending',
                          Icons.pie_chart_outline_rounded,
                          page: const SubPage(
                            title: 'Spending breakdown',
                            children: [SpendingCard()],
                          ),
                        ),
                        _shortcut(
                          'Shopping lists',
                          Icons.shopping_cart_outlined,
                          page: const PlannerScreen(PlanType.shopping),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (shown('Warranty promo'))
                    _PromoCard(
                      onAdd: () =>
                          _push(const PlannerScreen(PlanType.warranty)),
                      onClose: hide('Warranty promo'),
                    ),
                  if (review > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: KCard(
                        borderColor: K.border,
                        padding: const EdgeInsets.all(14),
                        onTap: () => _push(const ImportReview(sms: true)),
                        child: Row(
                          children: [
                            IconSquare(
                              Icons.mark_email_unread_outlined,
                              tone: K.notice,
                              size: 40,
                              radius: 10,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    review == 1
                                        ? '1 transaction needs a look'
                                        : '$review transactions need a look',
                                    style: K.title,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Detected from SMS. Nothing counts until you confirm.',
                                    style: K.small,
                                  ),
                                ],
                              ),
                            ),
                            Icon(Icons.chevron_right_rounded, color: K.muted),
                          ],
                        ),
                      ),
                    ),
                  if (shown('Spending breakdown'))
                    _DashCard(
                      title: homeCardTitles['Spending breakdown']!,
                      onHide: hide('Spending breakdown'),
                      onMore: () => _push(
                        const SubPage(
                          title: 'Spending breakdown',
                          children: [SpendingCard()],
                        ),
                      ),
                      child: const SpendingCard(framed: false),
                    ),
                  if (shown('Recent transactions'))
                    _DashCard(
                      title: homeCardTitles['Recent transactions']!,
                      onHide: hide('Recent transactions'),
                      onMore: tx.isEmpty ? null : () => widget.onTab(1),
                      padChild: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, t) in tx.take(5).indexed)
                            TxRow(t, showDivider: i < 4 && i < tx.length - 1),
                          if (tx.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(10),
                              child: TextButton.icon(
                                onPressed: widget.onAdd,
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('Add a transaction'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (shown('Net worth'))
                    _DashCard(
                      title: homeCardTitles['Net worth']!,
                      onHide: hide('Net worth'),
                      onMore: () => _push(const ReportsScreen()),
                      child: const NetWorthCard(),
                    ),
                    if (shown('Upcoming planned payments') &&
                        app.goldLoans.any((l) {
                          final balance = l.balance(DateTime.now());
                          return balance.principal + balance.interest > 0 &&
                              !l.terms.last.renewal.isAfter(
                                DateTime.now().add(const Duration(days: 30)),
                              );
                        }))
                      ListTile(
                        leading: ProductBadge.forType('gold', size: 36),
                        title: const Text('Gold pledge renewal due'),
                        subtitle: const Text(
                          'Review your renewal dates and interest.',
                        ),
                        onTap: () => _push(const GoldLoansScreen()),
                      ),
                  if (shown('Upcoming planned payments'))
                    _UpcomingBillsCard(
                      onHide: hide('Upcoming planned payments'),
                    ),
                  if (shown('Monthly summary'))
                    _DashCard(
                      title: homeCardTitles['Monthly summary']!,
                      onHide: hide('Monthly summary'),
                      padChild: false,
                      child: const MonthCard(framed: false),
                    ),
                  const SizedBox(height: 4),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      backgroundColor: K.surface,
                      side: BorderSide(color: K.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: () => _manageCards(context),
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Add more cards'),
                  ),
                ],
                const SizedBox(height: 28),
                const DemoFooter(),
              ],
            ),
          ),
          ),
        ),
      ],
    );
  }

  Widget _shortcut(
    String label,
    IconData icon, {
    Widget? page,
    VoidCallback? onTap,
  }) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: GlassPress(
      haptic: true,
      onTap: onTap ?? () => _push(page!),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: K.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: K.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: K.button),
            const SizedBox(width: 7),
            Text(label, style: K.bodyStrong.copyWith(fontSize: 13)),
          ],
        ),
      ),
    ),
  );

  Future<void> _manageCards(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : kSheetAnimationStyle,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final app = ref.watch(bookStateProvider).controller;
        return SafeArea(
          top: false,
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              ListTile(title: Text('Dashboard cards', style: K.h2)),
              for (final card in homeCardTitles.entries)
                SwitchListTile(
                  title: Text(card.value),
                  value: !app.hiddenSections.contains(card.key),
                  onChanged: (visible) => app.setHidden(card.key, !visible),
                ),
              SwitchListTile(
                title: const Text('Warranty tip'),
                value: !app.hiddenSections.contains('Warranty promo'),
                onChanged: (visible) =>
                    app.setHidden('Warranty promo', !visible),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      },
    ),
  );
}
