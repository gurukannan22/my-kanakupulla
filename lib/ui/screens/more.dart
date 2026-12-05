import 'package:flutter/material.dart' hide Split, Visibility;

import '../../application/app_controller.dart';
import '../app_scope.dart';
import '../../domain/couple_link.dart';
import '../../domain/ledger.dart';
import '../bank_logo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'couple.dart';
import 'budgets.dart';
import 'create_forms.dart';
import 'review.dart';
import 'account_detail.dart';
import 'debts.dart';
import 'planner.dart';
import 'data_controls.dart';
import 'online_couple.dart';
import '../../domain/planner.dart';
import 'sign_in.dart';
import '../together_scope.dart';

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final togetherRepository = TogetherScope.maybeOf(context);
    final app = AppScope.of(context);
    final link = app.link;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 92),
      children: [
        const PageHeading(title: 'More'),
        const SizedBox(height: 16),
        KCard(
          onTap: () => _push(context, const SettingsScreen()),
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
              onTap: () => _push(context, const AccountsScreen()),
            ),
            MenuRow(
              icon: Icons.pie_chart_outline,
              color: const Color(0xffe8833a),
              title: 'Budgets',
              subtitle: 'Monthly, quarterly and annual limits',
              onTap: () => _push(context, const BudgetsScreen()),
            ),
            MenuRow(
              icon: Icons.event_repeat_outlined,
              tone: K.blue,
              color: const Color(0xff8e6bd8),
              title: 'Bills & subscriptions',
              subtitle: 'Recurring bills and transfers',
              onTap: () => _push(context, const PlannerScreen(PlanType.bill)),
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
              onTap: () => _push(context, const ReviewScreen()),
            ),
            MenuRow(
              icon: Icons.description_outlined,
              tone: K.peach,
              color: const Color(0xff2f9e9a),
              title: 'Import bank statement',
              subtitle: 'Review transactions before adding them',
              onTap: () => _push(context, const StatementReviewScreen()),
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
                onTap: () => _push(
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
                onTap: () => _push(context, const CoupleModeScreen()),
              ),
              if (app.linked)
                MenuRow(
                  icon: Icons.handshake_outlined,
                  tone: K.peach,
                  color: const Color(0xffe8833a),
                  title: 'Shared expenses',
                  subtitle: 'Who paid, who owes',
                  onTap: () => _push(context, const SharedExpensesScreen()),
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
              onTap: () => _push(context, const DebtsScreen()),
            ),
            MenuRow(
              icon: Icons.bar_chart,
              color: const Color(0xff4a7fd4),
              title: 'Reports',
              subtitle: 'Monthly cash flow and categories',
              onTap: () => _push(context, const ReportsScreen()),
            ),
            for (final e in planLabels.entries.where(
              (e) => e.key != PlanType.bill,
            ))
              MenuRow(
                icon: planIcons[e.key]!,
                color: _planColors[e.key],
                title: e.value,
                onTap: () => _push(context, PlannerScreen(e.key)),
              ),
          ],
        ),
        const SizedBox(height: 24),
        const DemoFooter(),
      ],
    );
  }
}

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final groups = [
      (
        'Personal',
        'me',
        app.ledger.accountsFor('me'),
        app.ledger.transactionsFor('me'),
      ),
      if (app.linked)
        (
          'Together',
          'together',
          app.ledger.accountsFor('together'),
          app.ledger.transactionsFor('together'),
        ),
    ];
    return SubPage(
      title: 'Accounts',
      children: [
        for (final (name, workspaceId, accounts, tx) in groups)
          for (final archived in [false, true])
            if (!archived || accounts.any((a) => a.archived)) ...[
              MenuGroup(
                title: archived ? '$name · Archived' : name,
                children: [
                  for (final a in accounts.where((a) => a.archived == archived))
                    MenuRow(
                      icon: accountIcon(a.icon),
                      color: accountTileColor(a, accounts.indexOf(a)),
                      leading: switch (a.bankDetails?.bankName) {
                        final bank? => BankLogo(bank, size: 34, radius: 10),
                        null => null,
                      },
                      title: a.name,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AccountDetailScreen(
                            accountId: a.id,
                            workspaceId: workspaceId,
                          ),
                        ),
                      ),
                      value: MoneyLabel(
                        app.showBalance
                            ? money(accountBalance(a, tx))
                            : '₹ ••••',
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 20),
            ],
        OutlinedButton.icon(
          onPressed: () => openAddAccount(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add account'),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Balances come from what you enter. No bank is connected.',
          icon: Icons.link_off_rounded,
        ),
      ],
    );
  }
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return SubPage(
      title: 'Settings',
      children: [
        const AccountGroup(),
        ListTile(
          title: const Text('Data and display'),
          subtitle: const Text('Dashboard, app lock and CSV export'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(context, const DataControls()),
        ),
        MenuGroup(
          title: 'Display',
          children: [
            MenuRow(
              icon: Icons.contrast_rounded,
              title: 'Appearance',
              subtitle: appearanceLabel(app.appearance),
              color: const Color(0xff7e57c2),
              onTap: () => showAppearancePicker(context, app),
            ),
            MenuRow(
              icon: Icons.visibility_off_outlined,
              title: 'Hide balances',
              subtitle: 'Mask amounts on the dashboard',
              trailing: Switch(
                value: !app.showBalance,
                onChanged: (_) => app.toggleBalance(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (!app.local)
          MenuGroup(
            title: 'Sharing',
            children: [
              MenuRow(
                icon: Icons.favorite_border_rounded,
                tone: K.lilac,
                color: const Color(0xffd9577f),
                title: 'Couple mode',
                subtitle: app.linked
                    ? 'Linked with ${app.link.partnerName}'
                    : 'Off',
                onTap: () => _push(context, const CoupleModeScreen()),
              ),
            ],
          ),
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

String appearanceLabel(String value) => switch (value) {
  'light' => 'Light',
  'dark' => 'Dark',
  _ => 'Same as phone',
};

/// Bottom sheet to choose System, Light or Dark colours.
Future<void> showAppearancePicker(BuildContext context, AppController app) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Appearance', style: K.h2),
              ),
              for (final (value, icon) in const [
                ('system', Icons.brightness_auto_outlined),
                ('light', Icons.light_mode_outlined),
                ('dark', Icons.dark_mode_outlined),
              ])
                ListTile(
                  leading: Icon(icon, color: K.muted),
                  title: Text(appearanceLabel(value)),
                  trailing: app.appearance == value
                      ? Icon(Icons.check_rounded, color: K.green)
                      : null,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    app.setAppearance(value);
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
