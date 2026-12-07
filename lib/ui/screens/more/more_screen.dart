import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/couple_link.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/demo_footer.dart';
import '../../common/k_card.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/page_heading.dart';
import '../../common/push_page.dart';
import '../../common/app_services.dart';
import '../../theme.dart';
import '../accounts/accounts_screen.dart';
import '../budgets/budgets_screen.dart';
import '../couple/couple_mode_screen.dart';
import '../debts/debts_screen.dart';
import '../online_couple/online_couple_screen.dart';
import '../planner/plan_presentation.dart';
import '../planner/planner_screen.dart';
import '../reports/reports_screen.dart';
import '../review/review_screen.dart';
import '../settings/settings_screen.dart';
import '../shared_expenses/shared_expenses_screen.dart';
import '../statement_review/statement_review_screen.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final togetherRepository = ref.watch(togetherRepositoryProvider);
    final app = ref.watch(bookStateProvider).controller;
    final link = app.link;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 92),
      children: [
        const PageHeading(title: 'More'),
        const SizedBox(height: 16),
        KCard(
          onTap: () => pushPage(context, const SettingsScreen()),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: K.sage.bg,
                child: Text(
                  app.profileName.trim().isNotEmpty
                      ? app.profileName.trim()[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: K.sage.fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(app.profileName, style: K.h3),
                    Text('Settings', style: K.small),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: K.faint),
            ],
          ),
        ),
        const SizedBox(height: 24),
        MenuGroup(
          title: 'Your money',
          children: [
            MenuRow(
              icon: Icons.account_balance_outlined,
              color: const Color(0xff4a7fd4),
              title: 'Accounts',
              onTap: () => pushPage(context, const AccountsScreen()),
            ),
            MenuRow(
              icon: Icons.pie_chart_outline,
              color: const Color(0xffe8833a),
              title: 'Budgets',
              subtitle: 'Monthly, quarterly and annual limits',
              onTap: () => pushPage(context, const BudgetsScreen()),
            ),
            MenuRow(
              icon: Icons.event_repeat_outlined,
              tone: K.blue,
              color: const Color(0xff8e6bd8),
              title: 'Planned payments',
              subtitle: 'Bills, subscriptions and transfers',
              onTap: () =>
                  pushPage(context, const PlannerScreen(PlanType.bill)),
            ),
          ],
        ),
        const SizedBox(height: 22),
        MenuGroup(
          title: 'Review',
          children: [
            MenuRow(
              icon: Icons.mark_email_unread_outlined,
              tone: K.sand,
              color: const Color(0xffd4a23a),
              title: 'SMS review',
              subtitle: app.pendingReviewCount == 0
                  ? 'All caught up'
                  : '${app.pendingReviewCount} waiting for you',
              onTap: () => pushPage(context, const ReviewScreen()),
            ),
            MenuRow(
              icon: Icons.description_outlined,
              tone: K.peach,
              color: const Color(0xff2f9e9a),
              title: 'Import bank statement',
              subtitle: 'Review transactions before adding them',
              onTap: () => pushPage(context, const StatementReviewScreen()),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (app.local && togetherRepository != null)
          MenuGroup(
            title: 'Together',
            children: [
              MenuRow(
                icon: Icons.group_outlined,
                color: const Color(0xffd9577f),
                title: 'Couple mode',
                subtitle: 'Invite a partner and manage shared expenses',
                onTap: () => pushPage(
                  context,
                  OnlineCoupleScreen(repository: togetherRepository),
                ),
              ),
            ],
          ),
        if (!app.local)
          MenuGroup(
            title: 'Together',
            children: [
              MenuRow(
                icon: Icons.favorite_border_rounded,
                tone: K.lilac,
                color: const Color(0xffd9577f),
                title: 'Couple mode',
                subtitle: switch (link.status) {
                  CoupleStatus.solo => 'Off',
                  CoupleStatus.inviting => 'Code waiting to be entered',
                  CoupleStatus.linked => 'Linked with ${link.partnerName}',
                },
                onTap: () => pushPage(context, const CoupleModeScreen()),
              ),
              if (app.linked)
                MenuRow(
                  icon: Icons.handshake_outlined,
                  tone: K.peach,
                  color: const Color(0xffe8833a),
                  title: 'Shared expenses',
                  subtitle: 'Who paid, who owes',
                  onTap: () => pushPage(context, const SharedExpensesScreen()),
                ),
            ],
          ),
        const SizedBox(height: 22),
        MenuGroup(
          title: 'Planning tools',
          children: [
            MenuRow(
              icon: Icons.handshake_outlined,
              color: const Color(0xff3fa66a),
              title: 'Debts',
              subtitle: 'Track what you lent and borrowed',
              onTap: () => pushPage(context, const DebtsScreen()),
            ),
            MenuRow(
              icon: Icons.bar_chart,
              color: const Color(0xff4a7fd4),
              title: 'Reports',
              subtitle: 'Monthly cash flow and categories',
              onTap: () => pushPage(context, const ReportsScreen()),
            ),
            for (final e in planLabels.entries.where(
              (e) => e.key != PlanType.bill,
            ))
              MenuRow(
                icon: planIcons[e.key]!,
                color: _planColors[e.key],
                title: e.value,
                onTap: () => pushPage(context, PlannerScreen(e.key)),
              ),
          ],
        ),
        const SizedBox(height: 24),
        const DemoFooter(),
      ],
    );
  }
}

/// Solid tile colours for the planning tools listed in More.
const _planColors = {
  PlanType.shopping: Color(0xffd9577f),
  PlanType.warranty: Color(0xff2f9e9a),
  PlanType.investment: Color(0xff3fa66a),
  PlanType.loan: Color(0xffc9604a),
  PlanType.card: Color(0xff4a7fd4),
  PlanType.template: Color(0xff8e6bd8),
  PlanType.rule: Color(0xffd4a23a),
  PlanType.receipt: Color(0xffe8833a),
};
