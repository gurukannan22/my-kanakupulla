import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/budget.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/bank_logo.dart';
import '../../common/demo_footer.dart';
import '../../common/goal_card.dart';
import '../../common/k_card.dart';
import '../../common/k_progress.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/sub_page.dart';
import '../../common/app_services.dart';
import '../../common/tx_row.dart';
import '../../common/workspace_switch.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../accounts/accounts_screen.dart';
import '../add_account/add_account_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../budgets/budgets_screen.dart';
import '../debts/debts_screen.dart';
import '../online_couple/online_couple_screen.dart';
import '../planner/planner_screen.dart';
import '../reports/reports_screen.dart';
import '../review/review_screen.dart';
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

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final tx = app.transactions;
    final goals = app.goals.where((g) => g.active).take(2).toList();
    final togetherRepository = ref.watch(togetherRepositoryProvider);
    final review = app.together ? 0 : app.pendingReviewCount;
    bool shown(String key) => !app.hiddenSections.contains(key);
    VoidCallback hide(String key) =>
        () => app.setHidden(key, true);
    return Column(
      children: [
        Material(
          color: K.appBar,
          child: TabBar(
            controller: _tabs,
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
            child: ListView(
              key: PageStorageKey(_planning),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 96),
              children: [
                if (app.local && togetherRepository != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.group_outlined),
                      label: const Text('Together'),
                      onPressed: () => _push(
                        OnlineCoupleScreen(repository: togetherRepository),
                      ),
                    ),
                  ),
                const WorkspaceSwitch(),
                if (_planning) ...[
                  _DashCard(
                    title: 'Budgets',
                    onMore: () => _push(const BudgetsScreen()),
                    child: app.budgets.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Text(
                              'Set a limit for a category or your overall spending.',
                              style: K.body,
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
                    onMore: () => widget.onTab(2),
                    child: goals.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Set a target and track your progress.',
                                    style: K.body,
                                  ),
                                ),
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
                    children: [
                      Expanded(
                        child: Text(
                          'My accounts',
                          style: TextStyle(
                            color: K.text,
                            fontSize: 19,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ),
                      _BoxIconButton(
                        icon: Icons.chevron_right_rounded,
                        tooltip: 'View accounts',
                        onTap: () => _push(const AccountsScreen()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const _WalletAccountsGrid(),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: const StadiumBorder(),
                        foregroundColor: K.text,
                        side: BorderSide(color: K.outline),
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                      icon: const Icon(Icons.format_list_bulleted, size: 16),
                      label: const Text('Records'),
                      onPressed: () => widget.onTab(1),
                    ),
                  ),
                  const _HomeInvestments(),
                  const SizedBox(height: 12),
                  Divider(height: 1, color: K.divider),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _shortcut(
                          'Debts',
                          Icons.handshake_outlined,
                          const DebtsScreen(),
                        ),
                        _shortcut(
                          'Spending',
                          Icons.pie_chart_outline_rounded,
                          const SubPage(
                            title: 'Spending breakdown',
                            children: [SpendingCard()],
                          ),
                        ),
                        _shortcut(
                          'Shopping lists',
                          Icons.shopping_cart_outlined,
                          const PlannerScreen(PlanType.shopping),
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
                        padding: const EdgeInsets.all(14),
                        onTap: () => _push(const ReviewScreen()),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 20,
                              backgroundColor: K.notice.bg,
                              child: Icon(
                                Icons.mark_email_unread_outlined,
                                color: K.notice.fg,
                                size: 20,
                              ),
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
                              padding: const EdgeInsets.all(8),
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
                  if (shown('Upcoming planned payments'))
                    _UpcomingBillsCard(
                      onHide: hide('Upcoming planned payments'),
                    ),
                  if (shown('Monthly summary'))
                    _DashCard(
                      title: homeCardTitles['Monthly summary']!,
                      onHide: hide('Monthly summary'),
                      padChild: false,
                      child: const MonthCard(),
                    ),
                  const SizedBox(height: 4),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => _manageCards(context),
                    child: const Text('Add more cards'),
                  ),
                ],
                const SizedBox(height: 28),
                const DemoFooter(),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _shortcut(String label, IconData icon, Widget page) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.padded,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        foregroundColor: K.text,
        side: BorderSide(color: K.outline),
        textStyle: const TextStyle(fontSize: 13),
      ),
      icon: Icon(icon, size: 16, color: K.button),
      label: Text(label),
      onPressed: () => _push(page),
    ),
  );

  Future<void> _manageCards(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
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
