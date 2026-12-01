import 'package:flutter/material.dart' hide Split, Visibility;

import '../../app_state.dart';
import '../../domain/couple_link.dart';
import '../../domain/ledger.dart';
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

void _push(BuildContext context, Widget page) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final link = app.link;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 108),
      children: [
        const PageHeading(
          title: 'A home for everything else.',
          subtitle: 'Your plans, preferences and peace of mind.',
        ),
        const SizedBox(height: 22),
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
                    Text(
                      app.local
                          ? 'Private records on this device'
                          : 'Your personal space · Illustrative profile',
                      style: K.small,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: K.faint),
            ],
          ),
        ),
        const SizedBox(height: 24),
        MenuGroup(
          title: 'Your money',
          children: [
            MenuRow(
              icon: Icons.account_balance_outlined,
              title: 'Accounts',
              subtitle: 'All the places your money lives',
              onTap: () => _push(context, const AccountsScreen()),
            ),
            MenuRow(
              icon: Icons.pie_chart_outline,
              title: 'Budgets',
              subtitle: 'Monthly, quarterly and annual limits',
              onTap: () => _push(context, const BudgetsScreen()),
            ),
            MenuRow(
              icon: Icons.event_repeat_outlined,
              tone: K.blue,
              title: 'Bills & subscriptions',
              subtitle: 'What comes round every month',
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
              title: 'SMS review',
              subtitle: app.pendingReviewCount == 0
                  ? 'All caught up'
                  : '${app.pendingReviewCount} waiting for you',
              onTap: () => _push(context, const ReviewScreen()),
            ),
            MenuRow(
              icon: Icons.description_outlined,
              tone: K.peach,
              title: 'Statement review',
              subtitle: 'Check lines before they count',
              onTap: () => _push(context, const StatementReviewScreen()),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (app.local && (AuthScope.maybeOf(context)?.signedIn ?? false))
          MenuGroup(
            title: 'Together',
            children: [
              MenuRow(
                icon: Icons.group_outlined,
                title: 'Couple mode',
                subtitle: 'Invite a partner and manage shared expenses',
                onTap: () => _push(context, const OnlineCoupleScreen()),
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
                title: 'Couple mode',
                subtitle: switch (link.status) {
                  CoupleStatus.solo => 'Off · Personal only',
                  CoupleStatus.inviting => 'Code waiting to be entered',
                  CoupleStatus.linked => 'Linked with ${link.partnerName}',
                },
                onTap: () => _push(context, const CoupleModeScreen()),
              ),
              if (app.linked)
                MenuRow(
                  icon: Icons.handshake_outlined,
                  tone: K.peach,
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
              title: 'Debts',
              subtitle: 'Track what you lent and borrowed',
              onTap: () => _push(context, const DebtsScreen()),
            ),
            MenuRow(
              icon: Icons.bar_chart,
              title: 'Reports',
              subtitle: 'Monthly cash flow and categories',
              onTap: () => _push(context, const ReportsScreen()),
            ),
            for (final e in planLabels.entries.where(
              (e) => e.key != PlanType.bill,
            ))
              MenuRow(
                icon: planIcons[e.key]!,
                title: e.value,
                onTap: () => _push(context, PlannerScreen(e.key)),
              ),
          ],
        ),
        const SizedBox(height: 22),
        MenuGroup(
          title: 'Preferences',
          children: [
            MenuRow(
              icon: Icons.shield_outlined,
              tone: K.blue,
              title: 'Settings & privacy',
              subtitle: 'Balances, sharing and data',
              onTap: () => _push(context, const SettingsScreen()),
            ),
          ],
        ),
        const SizedBox(height: 28),
        Text(
          'Made for your money. On your terms.',
          style: K.label,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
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
        app.repo.accountsFor('me'),
        app.repo.transactionsFor('me'),
      ),
      if (app.linked)
        (
          'Together',
          'together',
          app.repo.accountsFor('together'),
          app.repo.transactionsFor('together'),
        ),
    ];
    return SubPage(
      eyebrow: 'Accounts',
      title: 'All the places your money lives.',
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
                      tone: a.kind == AccountKind.liability ? K.peach : K.sage,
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
                      subtitle: a.visibility == Visibility.shared
                          ? 'Shared'
                          : 'Only you',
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
      eyebrow: 'Settings',
      title: 'Your privacy, your rules.',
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
                title: 'Couple mode',
                subtitle: app.linked
                    ? 'Linked with ${app.link.partnerName}'
                    : 'Off · Nothing is shared',
                onTap: () => _push(context, const CoupleModeScreen()),
              ),
              const MenuRow(
                icon: Icons.lock_outline,
                tone: K.blue,
                title: 'New records are private',
                subtitle: 'Personal records are never shared automatically',
              ),
            ],
          ),
        const SizedBox(height: 22),
        if (app.local)
          const Notice(
            'All records are stored in the database and cached in memory.',
          )
        else
          const Notice(
            'Your data is kept in memory on this device for now and resets '
            'when the app restarts. Saving between launches is coming next.',
          ),
      ],
    );
  }
}
