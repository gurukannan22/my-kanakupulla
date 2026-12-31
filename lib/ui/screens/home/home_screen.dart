import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../planner/payment_shortfall.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../../../application/app_controller.dart';
import '../../../application/cloud_backup.dart';
import '../../../application/dues.dart';
import '../../../domain/dues.dart';
import '../dues/dues_screen.dart';
import '../dues/payday_line.dart';
import '../../../domain/month_money.dart';
import '../../../domain/account_credit.dart' show paymentNetworkKey;
import '../../../domain/budget.dart';
import '../../../domain/debt.dart';
import '../../../domain/gold_loan.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/account_identity.dart';
import '../../common/animated_money.dart';
import '../../common/app_update_state.dart';
import '../../common/eye_button.dart';
import '../../common/account_tile_color.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/chosen_account.dart';
import '../../common/header_block.dart';
import '../../common/page_tint.dart';
import '../../shell/tab_page.dart';
import '../entry_form/entry_form_screen.dart';
import '../../common/card_brand.dart';
import '../../common/budget_line.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/control_animation.dart';
import '../../common/demo_footer.dart';
import '../../common/glass_press.dart';
import '../../common/goal_card.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/push_page.dart';
import '../../common/reveal.dart';
import '../../common/sub_page.dart';
import '../../common/record_presentation.dart' show listedRecords;
import '../../common/tx_row.dart';
import '../../common/workspace_switch.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../backup_file/add_old_records.dart';
import '../accounts/accounts_screen.dart';
import '../add_account/add_account_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../budget_editor/budget_editor.dart';
import '../budgets/budgets_screen.dart';
import '../capture_inbox/capture_inbox_screen.dart';
import '../debts/debts_screen.dart';
import '../explore/app_features.dart';
import '../explore/feature_tile.dart';
import '../explore/find_screen.dart';
import '../import_review/import_review.dart';
import '../setup/setup_screen.dart';
import '../../../domain/first_setup.dart';
import '../../../domain/month_plan.dart' show monthName;
import '../../common/row_chevron.dart';
import '../../common/row_inset.dart';
import '../../common/section_title.dart';
import '../../common/tick_mark.dart';
import '../month_plan/month_plan_screen.dart';
import '../planner/plan_hub.dart';
import '../planner/planner_screen.dart';
import '../planner/upcoming_bill.dart';
import '../reports/reports_screen.dart';
import 'home_layout.dart';
import 'money_review_row.dart';
import 'month_card.dart';
import 'net_worth_card.dart';
import 'spending_card.dart';
import '../../common/press_scale.dart';
import '../../common/segment_gap.dart';
import '../../common/pop_in.dart';

part 'account_home.dart';
part 'account_tile.dart';
part 'dash_card.dart';
part 'customise_home_sheet.dart';
part 'home_investments.dart';
part 'home_loans.dart';
part 'promo_card.dart';
part 'section_header.dart';
part 'action_notice.dart';
part 'balance_hero.dart';
part 'shortcuts.dart';
part 'start_card.dart';
part 'upcoming_bills_card.dart';
part 'wallet_accounts_grid.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key, required this.onTab, required this.onAdd});
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  void _push(Widget page) => pushPage(context, page);

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final backup = ref.watch(cloudBackupProvider);
    final tx = app.transactions, current = recordsToday(tx);
    final review = app.together ? 0 : app.pendingReviewCount;
    final today = DateTime.now();
    final monthMoney = app.showBalance ? app.personalMonthMoney(today) : null;
    final nonInvestment = app.activeAccounts
        .where((a) => !app.isMatured(a) && !app.isInvestmentHolding(a))
        .toList();
    final everydayAccounts = app.bankAndCashAccounts;
    final creditCards = nonInvestment.where(isCreditCardAccount).toList();
    final everydayBalance = everydayAccounts.fold<int>(
      0,
      (sum, a) => sum + accountBalance(a, current),
    );
    final cardsOwed = creditCards.fold<int>(0, (sum, c) {
      final bal = accountBalance(c, current);
      return sum + (bal < 0 ? -bal : 0);
    });
    bool shown(String key) => !app.hiddenSections.contains(key);

    final chosen = chosenAccount(app, ref.watch(chosenAccountProvider));
    final comingUp =
        chosen == null &&
        shown('Upcoming planned payments') &&
        comingDues(app, limit: 1).isNotEmpty;
    final warnings = comingUp
        ? app.paymentShortfalls()
        : const <PaymentShortfall>[];
    final sections = chosen != null
        ? const <(String, Widget)>[]
        : [
            for (final key in orderedHomeSections(app.homeOrder))
              if (shown(key))
                if (_section(
                      key,
                      app: app,
                      tx: tx,
                      everydayCount: everydayAccounts.length,
                      creditCardCount: creditCards.length,
                      cardsOwed: cardsOwed,
                      today: today,
                      monthMoney: monthMoney,
                      comingUp: comingUp,
                      warnings: warnings,
                    )
                    case final section?)
                  (key, section),
          ];

    return TabPage(
      top: const AccountPills(),
      body: AccountSwipe(
        child: RefreshIndicator(
          onRefresh: () async {
            app.recordDueBills(DateTime.now());
            await app.cloudBackup?.sync();
          },
          child: RevealGroup(
            child: ListView(
              // Each account opens at its top.
              key: ValueKey(chosen?.id),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: K.s8),
              children: chosen != null
                  ? [
                      _AccountHome(account: chosen, onTab: widget.onTab),
                      const _Footer(),
                    ]
                  : revealAll([
                      _BalanceHero(
                        balance: everydayBalance,
                        warning: warnings.firstOrNull,
                        onAccounts: () => _push(const AccountsScreen()),
                        onStatistics: () => _push(const ReportsScreen()),
                        onDues: () => _push(const DuesScreen()),
                      ),
                      if (app.linked)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
                          child: WorkspaceSwitch(),
                        ),
                      if (!app.together) const MoneyReviewRow(),
                      if (!app.together && shown(_startKey))
                        if (firstSteps(app.activeAccounts, tx) case final steps
                            when needsFirstSteps(steps, tx.length))
                          _StartCard(
                            steps: steps,
                            onHide: () => app.setHidden(_startKey, true),
                          ),
                      if (!app.together &&
                          backup?.status == BackupStatus.outdated)
                        _ActionNotice(
                          icon: Icons.system_update_outlined,
                          tone: K.noticeWarn,
                          title: 'Update the app',
                          message: 'Another phone uses a newer version, so changes can\'t be shared yet.',
                          onTap: () =>
                              updateForBackup(context, ref, backup!.backup),
                        ),
                      if (!app.together && backup?.backup.late == true)
                        _ActionNotice(
                          icon: Icons.cloud_off_outlined,
                          tone: K.noticeWarn,
                          title: 'Not backed up yet',
                          message: 'Your latest changes are only on this phone. Connect to the internet and tap to try again.',
                          onTap: () => unawaited(backup!.backup.sync()),
                        ),
                      if (!app.together && !(app.transfer?.leftOut ?? true))
                        if (app.transfer?.beforeSignIn case final old?)
                          _ActionNotice(
                            icon: Icons.phone_android_rounded,
                            tone: K.notice,
                            title: 'Add your earlier records',
                            message: '${bookSize(old)} are only on this phone.',
                            onTap: () => offerOldRecords(context, app),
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
                          icon: kindIcon(TransactionKind.repayment),
                          tone: K.notice,
                          title: debtNotice.needsReview == 1
                              ? '1 possible debt repayment needs review'
                              : '${debtNotice.needsReview} possible debt repayments need review',
                          message: 'Open Records to mark them as repayments or keep as income.',
                          // Records shows it too, with the records to review.
                          onTap: () => widget.onTab(1),
                        ),
                      if (app.goldLoans.any((l) {
                        final balance = l.balance(DateTime.now());
                        return balance.principal + balance.interest > 0 &&
                            !l.terms.last.renewal.isAfter(
                              DateTime.now().add(const Duration(days: 30)),
                            );
                      }))
                        _ActionNotice(
                          icon: Icons.diamond_rounded,
                          tone: K.noticeWarn,
                          title: 'Gold pledge renewal due',
                          message: 'Review your renewal dates and interest.',
                          onTap: () => _push(const GoldLoansScreen()),
                        ),
                      // Stays until the plan is finished.
                      if (!app.together)
                        if (app.monthPlans.waiting(today) case final month?)
                          _ActionNotice(
                            icon: AppFeature.monthPlan.icon,
                            tone: K.notice,
                            title: 'Plan ${monthName(month.month)}',
                            message: 'Set what comes in, what to pay and what to save.',
                            onTap: () => _push(MonthPlanScreen(month: month)),
                          ),
                      for (final (i, (key, section)) in sections.indexed)
                        _HomeSection(
                          // Cards read as one block with the accounts above.
                          band:
                              i > 0 &&
                              !(key == 'Credit cards' &&
                                  sections[i - 1].$1 == 'Accounts'),
                          child: section,
                        ),
                      if (shown('Warranty promo'))
                        _PromoCard(
                          onAdd: () =>
                              _push(const PlannerScreen(PlanType.warranty)),
                          onClose: () => app.setHidden('Warranty promo', true),
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          K.pad,
                          K.s2,
                          K.pad,
                          0,
                        ),
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(52),
                            side: BorderSide(color: K.border),
                          ),
                          onPressed: () => _manageCards(context),
                          icon: const Icon(
                            Icons.dashboard_customize_outlined,
                            size: 20,
                          ),
                          label: const Text('Customise Home'),
                        ),
                      ),
                      const _Footer(),
                    ]),
            ),
          ),
        ),
      ),
    );
  }

  /// One reorderable Home section, or null when it has nothing to show.
  Widget? _section(
    String key, {
    required AppController app,
    required List<LedgerTransaction> tx,
    required int everydayCount,
    required int creditCardCount,
    required int cardsOwed,
    required DateTime today,
    required MonthMoney? monthMoney,
    required bool comingUp,
    required List<PaymentShortfall> warnings,
  }) {
    final recent = key == 'Recent transactions'
        ? tx.where((t) => !t.isValuation && !t.offRecords).take(5).toList()
        : const <LedgerTransaction>[];
    final goals = app.goals.where((g) => g.active).take(2).toList();
    String amount(int paise) => app.showBalance ? money(paise) : K.masked;
    return switch (key) {
      'Accounts' => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            'My accounts',
            summary: everydayCount == 0 ? null : '$everydayCount active',
            action: 'See all',
            tooltip: 'View accounts',
            onAction: () => _push(const AccountsScreen()),
          ),
          const _WalletAccountsGrid(),
        ],
      ),
      'Credit cards' when creditCardCount > 0 => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            'Credit cards',
            summary:
                'Owed ${amount(cardsOwed)} · $creditCardCount ${creditCardCount == 1 ? 'card' : 'cards'}',
            action: 'Add',
            tooltip: 'Add credit card',
            onAction: () => openAddAccount(context, initialType: 'card'),
          ),
          const _CreditCardsGrid(),
        ],
      ),
      'Budgets' => _DashCard(
        title: homeCardTitles[key]!,
        onMore: () => _push(const BudgetsScreen()),
        padChild: app.budgets.isEmpty,
        child: app.budgets.isEmpty
            ? _EmptyPrompt(
                icon: Icons.pie_chart_outline_rounded,
                tone: K.blue,
                text: 'Set a limit for a category or your overall spending.',
                action: 'Add budget',
                onAction: () => _push(const BudgetEditor()),
              )
            : Column(
                children: [
                  for (final budget in app.budgets.take(3))
                    BudgetLine(
                      budget: budget,
                      spent: budgetSpent(
                        budget,
                        tx,
                        app.month,
                        through: DateTime.now(),
                        budgets: app.budgets,
                      ),
                      notSetSpent: budgetNotSetSpent(
                        budget,
                        tx,
                        app.month,
                        through: DateTime.now(),
                        budgets: app.budgets,
                      ),
                      hidden: !app.showBalance,
                    ),
                ],
              ),
      ),
      'Goals' => _DashCard(
        title: homeCardTitles[key]!,
        onMore: () => openGoals(context),
        padChild: goals.isEmpty,
        child: goals.isEmpty
            ? _EmptyPrompt(
                icon: Icons.flag_outlined,
                tone: K.sage,
                text: 'Set a target and track your progress.',
                action: 'Create goal',
                onAction: () => openAddGoal(context),
              )
            : Column(
                children: [
                  for (final (i, goal) in goals.indexed) ...[
                    if (i > 0) const SizedBox(height: K.s2),
                    GoalCard(goal),
                  ],
                ],
              ),
      ),
      'Loans' => const _HomeLoans(),
      'Investments' when app.investmentAccountsFor(app.workspace).isNotEmpty =>
        const _HomeInvestments(),
      'Quick actions' => const _ShortcutsSection(),
      'Spending breakdown' => _DashCard(
        title: homeCardTitles[key]!,
        onMore: () => _push(
          const SubPage(
            title: 'Spending breakdown',
            children: [SpendingCard()],
          ),
        ),
        padChild: false,
        child: const SpendingCard(most: 4),
      ),
      'Recent transactions' => _DashCard(
        title: homeCardTitles[key]!,
        onMore: recent.isEmpty ? null : () => widget.onTab(1),
        padChild: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final t in recent) TxRow(t),
            if (recent.isEmpty)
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
        onMore: () => _push(const ReportsScreen(tab: StatTab.assets)),
        child: const NetWorthCard(),
      ),
      'Upcoming planned payments' when comingUp => _UpcomingBillsCard(
        warnings: warnings,
      ),
      'Monthly summary' when app.together || monthMoney != null => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SectionHeader(
            homeCardTitles[key]!,
            summary: '${monthYear(app.together ? app.month : today)} so far',
            action: 'See all',
            tooltip: 'See all, ${homeCardTitles[key]!}',
            onAction: () => _push(const ReportsScreen()),
          ),
          MonthCard(moneySoFar: monthMoney),
        ],
      ),
      _ => null,
    };
  }

  Future<void> _manageCards(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (context) => const _CustomiseHomeSheet(),
  );
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.fromLTRB(K.s5, 28, K.s5, 0),
    child: DemoFooter(),
  );
}

/// What an empty section is for, with the one step that starts it underneath.
class _EmptyPrompt extends StatelessWidget {
  const _EmptyPrompt({
    required this.icon,
    required this.tone,
    required this.text,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final Tone tone;
  final String text, action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconSquare(icon, tone: tone, size: 36),
        const SizedBox(width: K.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text, style: K.body),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: K.s2),
                ),
                onPressed: onAction,
                child: Text(action),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
