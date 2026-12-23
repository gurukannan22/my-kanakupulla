import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../planner/payment_shortfall.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../../../application/app_controller.dart';
import '../../../application/cloud_backup.dart';
import '../../../domain/account_credit.dart' show paymentNetworkKey;
import '../../../domain/budget.dart';
import '../../../domain/debt.dart';
import '../../../domain/gold_loan.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/adaptive_pair.dart';
import '../../common/app_services.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_brand.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/control_animation.dart';
import '../../common/demo_footer.dart';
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
import '../../common/reveal.dart';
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
import '../capture_inbox/capture_inbox_screen.dart';
import '../debts/debts_screen.dart';
import '../import_review/import_review.dart';
import '../lists/lists_screen.dart';
import '../planner/plan_hub.dart';
import '../planner/plan_presentation.dart';
import '../planner/planner_screen.dart';
import '../reports/reports_screen.dart';
import 'home_layout.dart';
import 'month_card.dart';
import 'net_worth_card.dart';
import 'spending_card.dart';
import '../../common/press_scale.dart';

part 'account_tile.dart';
part 'box_icon_button.dart';
part 'budget_line.dart';
part 'dash_card.dart';
part 'customise_home_sheet.dart';
part 'home_investments.dart';
part 'home_loans.dart';
part 'promo_card.dart';
part 'section_header.dart';
part 'action_notice.dart';
part 'upcoming_bills_card.dart';
part 'wallet_accounts_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, required this.onTab, required this.onAdd});
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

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
    final backup = ref.watch(cloudBackupProvider);
    final tx = app.transactions;
    final goals = app.goals.where((g) => g.active).take(2).toList();
    final review = app.together ? 0 : app.pendingReviewCount;
    final nonInvestment = app.activeAccounts
        .where((a) => !app.isMatured(a) && !app.isInvestmentHolding(a))
        .toList();
    final everydayAccounts = nonInvestment
        .where((a) => !_isCreditCardAccount(a) && !_isLoanAccount(a))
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
              await app.cloudBackup?.sync();
            },
            // Outside the switcher, so the cards rise once and not on every tab.
            child: RevealGroup(
              child: SnappySwitcher(
                slideOffset: Offset(_planning ? .035 : -.035, 0),
                child: ListView(
                  key: ValueKey(_planning),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(K.pad, 14, K.pad, 96),
                  children: revealAll([
                    const WorkspaceSwitch(),
                    if (_planning) ...[
                      _DashCard(
                        title: 'Budgets',
                        onMore: () => _push(const BudgetsScreen()),
                        child: app.budgets.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    IconSquare(
                                      Icons.pie_chart_outline_rounded,
                                      tone: K.blue,
                                      size: 36,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        'Set a limit for a category or your overall spending.',
                                        style: K.body,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    TextButton(
                                      onPressed: () =>
                                          _push(const BudgetEditor()),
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                ),
                                child: Row(
                                  children: [
                                    IconSquare(
                                      Icons.flag_outlined,
                                      tone: K.sage,
                                      size: 36,
                                    ),
                                    const SizedBox(width: 12),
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
                      if (!app.together &&
                          backup?.status == BackupStatus.outdated)
                        _ActionNotice(
                          icon: Icons.system_update_outlined,
                          tone: K.noticeWarn,
                          title: 'Update the app',
                          message: 'Another phone uses a newer version, so changes can\'t be shared yet.',
                          onTap: () => unawaited(backup!.backup.sync()),
                        ),
                      if (!app.together && app.capturesToReview.isNotEmpty)
                        _ActionNotice(
                          icon: Icons.bolt_rounded,
                          tone: K.notice,
                          title: app.capturesToReview.length == 1
                              ? '1 payment to save'
                              : '${app.capturesToReview.length} payments to save',
                          message: 'Check the category and save in one tap.',
                          onTap: () => _push(const CaptureInboxScreen()),
                        ),
                      if (review > 0)
                        _ActionNotice(
                          icon: Icons.mark_email_unread_outlined,
                          tone: K.notice,
                          title: review == 1
                              ? '1 record needs a look'
                              : '$review records need a look',
                          message: 'Detected from SMS. Nothing counts until you confirm.',
                          onTap: () => _push(const ImportReview(sms: true)),
                        ),
                      if (app.debtRepaymentMigrationNotice
                          case final debtNotice?
                          when !app.together &&
                              !debtNotice.dismissed &&
                              debtNotice.needsReview > 0)
                        _ActionNotice(
                          icon: Icons.call_received_rounded,
                          tone: K.notice,
                          title: debtNotice.needsReview == 1
                              ? '1 possible debt repayment needs review'
                              : '${debtNotice.needsReview} possible debt repayments need review',
                          message: 'Open Activity to mark them as repayments or keep as income.',
                          onTap: () {
                            app.dismissDebtMigrationNotice();
                            widget.onTab(1);
                          },
                        ),
                      if (app.goldLoans.any((l) {
                        final balance = l.balance(DateTime.now());
                        return balance.principal + balance.interest > 0 &&
                            !l.terms.last.renewal.isAfter(
                              DateTime.now().add(const Duration(days: 30)),
                            );
                      }))
                        _ActionNotice(
                          leading: ProductBadge.forType('gold', size: 40),
                          tone: K.noticeWarn,
                          title: 'Gold pledge renewal due',
                          message: 'Review your renewal dates and interest.',
                          onTap: () => _push(const GoldLoansScreen()),
                        ),
                      for (final key in orderedHomeSections(app.homeOrder))
                        if (shown(key))
                          ?_section(
                            key,
                            app: app,
                            tx: tx,
                            everydayCount: everydayAccounts.length,
                            everydayBalance: everydayBalance,
                            creditCardCount: creditCards.length,
                            cardsOwed: cardsOwed,
                            hide: hide(key),
                          ),
                      if (shown('Warranty promo'))
                        _PromoCard(
                          onAdd: () =>
                              _push(const PlannerScreen(PlanType.warranty)),
                          onClose: hide('Warranty promo'),
                        ),
                      const SizedBox(height: 4),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          backgroundColor: K.surface,
                          side: BorderSide(color: K.border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(K.rMd),
                          ),
                        ),
                        onPressed: () => _manageCards(context),
                        icon: const Icon(Icons.tune_rounded, size: 18),
                        label: const Text('Customise Home'),
                      ),
                    ],
                    const SizedBox(height: 28),
                    const DemoFooter(),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// One reorderable Home section, or null when it has nothing to show.
  Widget? _section(
    String key, {
    required AppController app,
    required List<LedgerTransaction> tx,
    required int everydayCount,
    required int everydayBalance,
    required int creditCardCount,
    required int cardsOwed,
    required VoidCallback hide,
  }) {
    Widget spaced(Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: K.s6),
      child: child,
    );
    String amount(int paise) => app.showBalance ? money(paise) : K.masked;
    return switch (key) {
      'Accounts' => spaced(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(
              'My accounts',
              summary: everydayCount == 0
                  ? null
                  : 'Total ${amount(everydayBalance)} · $everydayCount active',
              action: _BoxIconButton(
                icon: Icons.chevron_right_rounded,
                tooltip: 'View accounts',
                onTap: () => _push(const AccountsScreen()),
              ),
            ),
            const _WalletAccountsGrid(),
          ],
        ),
      ),
      'Credit cards' when creditCardCount > 0 => spaced(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SectionHeader(
              'Credit cards',
              summary:
                  'Owed ${amount(cardsOwed)} · $creditCardCount ${creditCardCount == 1 ? 'card' : 'cards'}',
              action: _BoxIconButton(
                icon: Icons.add_rounded,
                tooltip: 'Add credit card',
                onTap: () => openAddAccount(context, initialType: 'card'),
              ),
            ),
            const _CreditCardsGrid(),
          ],
        ),
      ),
      'Loans' => const _HomeLoans(),
      'Investments' => const _HomeInvestments(),
      'Quick actions' => spaced(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _SectionHeader('Quick actions'),
            _quickActionsGrid([
              (
                'Records',
                Icons.receipt_long_outlined,
                K.blue,
                () => widget.onTab(1),
              ),
              (
                'Debts',
                Icons.handshake_outlined,
                K.lilac,
                () => _push(const DebtsScreen()),
              ),
              (
                'Spending',
                Icons.pie_chart_outline_rounded,
                K.peach,
                () => _push(
                  const SubPage(
                    title: 'Spending breakdown',
                    children: [SpendingCard()],
                  ),
                ),
              ),
              (
                'Lists',
                Icons.checklist_rounded,
                K.sage,
                () => _push(const ListsScreen()),
              ),
            ]),
          ],
        ),
      ),
      'Spending breakdown' => _DashCard(
        title: homeCardTitles[key]!,
        onHide: hide,
        onMore: () => _push(
          const SubPage(
            title: 'Spending breakdown',
            children: [SpendingCard()],
          ),
        ),
        child: const SpendingCard(framed: false),
      ),
      'Recent transactions' => _DashCard(
        title: homeCardTitles[key]!,
        onHide: hide,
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
                  label: const Text('Add a record'),
                ),
              ),
          ],
        ),
      ),
      'Net worth' => _DashCard(
        title: homeCardTitles[key]!,
        onHide: hide,
        onMore: () => _push(const ReportsScreen(tab: StatTab.assets)),
        child: const NetWorthCard(),
      ),
      'Upcoming planned payments' => _UpcomingBillsCard(onHide: hide),
      'Monthly summary' => _DashCard(
        title: homeCardTitles[key]!,
        onHide: hide,
        padChild: false,
        child: const MonthCard(framed: false),
      ),
      _ => null,
    };
  }

  Widget _quickActionsGrid(
    List<(String label, IconData icon, Tone tone, VoidCallback onTap)> actions,
  ) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final columns = (constraints.maxWidth >= 340 && scale <= 1.35) ? 4 : 2;
      final tileWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
      final compact = columns == 4;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (label, icon, tone, onTap) in actions)
            SizedBox(
              width: tileWidth,
              child: KCard(
                radius: K.rMd,
                borderColor: K.border,
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 8 : 12,
                  vertical: 11,
                ),
                haptic: true,
                onTap: onTap,
                child: compact
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconSquare(icon, tone: tone, size: 34),
                          const SizedBox(height: 7),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: K.label.copyWith(
                              color: K.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          IconSquare(icon, tone: tone, size: 32),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: K.bodyStrong.copyWith(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _manageCards(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (context) => const _CustomiseHomeSheet(),
  );
}
