import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../../domain/planner.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account_detail.dart';
import 'budgets.dart';
import 'create_forms.dart';
import 'debts.dart';
import 'online_couple.dart';
import 'planner.dart';
import 'review.dart';
import 'sign_in.dart';

/// Personal/Together selector. Only exists while couple mode is linked.
class WorkspaceSwitch extends StatelessWidget {
  const WorkspaceSwitch({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.linked) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented<String>(
          options: const {'me': 'Personal', 'together': 'Together'},
          value: app.workspace,
          onChanged: app.setWorkspace,
        ),
        if (app.together) ...[
          const SizedBox(height: 10),
          const Notice(
            'Together shows shared accounts and shared expenses only. '
            'Personal finances stay private to each of you.',
            icon: Icons.group_outlined,
          ),
        ],
        const SizedBox(height: 18),
      ],
    );
  }
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onTab, required this.onAdd});
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  String _greeting() {
    final h = DateTime.now().hour;
    return h < 12
        ? 'Good morning'
        : h < 17
        ? 'Good afternoon'
        : 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tx = app.transactions;
    final goals = app.goals.where((g) => !g.completed).take(2).toList();
    final review=app.together?0:app.pendingReviewCount;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        PageHeading(
          eyebrow: 'A little clarity, every day',
          title: '${_greeting()}, ${app.profileName}.',
          subtitle: "Make room for what matters. We'll help with the numbers.",
        ),
        const SizedBox(height: 22),
        if (app.local && (AuthScope.maybeOf(context)?.signedIn ?? false))
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              icon: const Icon(Icons.group_outlined),
              label: const Text('Together'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const OnlineCoupleScreen()),
              ),
            ),
          ),
        const WorkspaceSwitch(),
        _WalletAccountsGrid(onRecords: () => onTab(1)),
        const SizedBox(height: 12),
        _QuickPills(onSpending: () => onTab(1)),
        const SizedBox(height: 18),
        if (!app.hiddenSections.contains('Net worth')) const NetWorthCard(),
        const SizedBox(height: 14),
        if (!app.hiddenSections.contains('Monthly summary')) const MonthCard(),
        _UpcomingBillsCard(),
        if (review>0) ...[
          const SizedBox(height: 14),
          KCard(
            color: const Color(0xffeef2e7),
            borderColor: const Color(0xffe2e8d8),
            radius: 11,
            padding: const EdgeInsets.all(14),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
            child: Row(
              children: [
                const IconSquare(
                  Icons.mark_email_unread_outlined,
                  tone: Tone(Color(0xffe0e8d4), Color(0xff7a9265)),
                  size: 36,
                  radius: 9,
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
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xffa4ae9a),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 30),
        SectionTitle(
          'A little closer to your goals',
          subtitle: "For the life you're planning.",
          action: 'All goals',
          onAction: () => onTab(2),
        ),
        const SizedBox(height: 14),
        if (goals.isEmpty)
          const EmptyState(
            title: 'A fresh start for your plans',
            message: 'Create a goal to see your progress here.',
          )
        else
          for (final (i, g) in goals.indexed) ...[
            GoalCard(g, toneIndex: i),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 22),
        SectionTitle(
          'Recent transactions',
          subtitle: 'The everyday ins and outs.',
          action: 'View all',
          onAction: () => onTab(1),
        ),
        const SizedBox(height: 14),
        KCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                child: Row(
                  children: [
                    const Eyebrow('Latest activity'),
                    const Spacer(),
                    Text(monthYear(app.month), style: K.small),
                  ],
                ),
              ),
              for (final t in tx.take(5)) TxRow(t),
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add a transaction'),
                style: TextButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  shape: const RoundedRectangleBorder(),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        if (!app.hiddenSections.contains('Spending breakdown'))
          const SectionTitle(
            'Where it went',
            subtitle: 'Your share of this month’s spending.',
          ),
        const SizedBox(height: 14),
        if (!app.hiddenSections.contains('Spending breakdown'))
          const SpendingCard(),
        const SizedBox(height: 28),
        const DemoFooter(),
      ],
    );
  }
}

class NetWorthCard extends StatelessWidget {
  const NetWorthCard({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.accounts;
    final tx = app.transactions;
    final now = netWorth(accounts, tx);
    final before = netWorth(
      accounts,
      tx.where((t) => t.date.isBefore(app.month)),
    );
    final change = now - before;
    final lastDay = app.month.subtract(const Duration(days: 1));
    final months = [
      for (var i = 5; i >= 0; i--)
        monthShort(DateTime(app.month.year, app.month.month - i).month)
            .toUpperCase(),
    ];
    final balances = [
      for (var i = 5; i >= 0; i--)
        netWorth(
          accounts,
          tx.where(
            (t) => t.date.isBefore(
              DateTime(app.month.year, app.month.month - i + 1),
            ),
          ),
        ),
    ];
    final low = balances.reduce(math.min), high = balances.reduce(math.max);
    final trend = [
      for (final v in balances)
        high == low ? 0.5 : 0.15 + 0.7 * (v - low) / (high - low),
    ];
    final hidden = !app.showBalance;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 14),
      decoration: BoxDecoration(
        color: K.netWorth,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                size: 15,
                color: Color(0xffd3e0cc),
              ),
              const SizedBox(width: 7),
              Text(
                app.together ? 'Shared net worth' : 'Net worth',
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xffd3e0cc),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: app.toggleBalance,
                tooltip: hidden ? 'Show balances' : 'Hide balances',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  hidden
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                  color: const Color(0xff9eb598),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(hidden ? '₹ ••••••' : money(now), style: K.hero),
          ),
          const SizedBox(height: 8),
          if (!hidden)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '${change >= 0 ? '↗' : '↘'} ${money(change.abs())} ',
                    style: const TextStyle(
                      color: Color(0xffc4dcae),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  TextSpan(text: 'vs. ${dayMonth(lastDay)} ${lastDay.year}'),
                ],
              ),
              style: const TextStyle(fontSize: 11.5, color: Color(0xffa3b89b)),
            ),
          const SizedBox(height: 14),
          if (!hidden)
            ExcludeSemantics(
              child: SizedBox(
                height: 64,
                width: double.infinity,
                child: CustomPaint(painter: _SparklinePainter(trend)),
              ),
            ),
          const SizedBox(height: 6),
          if (!hidden)
            ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final m in months)
                    Text(
                      m,
                      style: const TextStyle(
                        fontSize: 9.5,
                        letterSpacing: .8,
                        color: Color(0xff8ba184),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          const Divider(color: Color(0x10ffffff)),
          Row(
            children: [
              const Expanded(
                child: Text(
                  '•  Assets minus liabilities',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: Color(0xffa3b89b)),
                ),
              ),
              const SizedBox(width: 8),
              if (!app.local)
                const Text(
                  'Monthly balances',
                  style: TextStyle(fontSize: 11.5, color: Color(0xffd2e0c5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = [
      for (var i = 0; i < values.length; i++)
        Offset(
          size.width * i / (values.length - 1),
          size.height * (1 - values[i]),
        ),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            const Color(0xffb7d7a4).withValues(alpha: .18),
            const Color(0xffb7d7a4).withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xffb4d39e)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(pts.last, 3.5, Paint()..color = const Color(0xffb4d39e));
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => old.values != values;
}

class MonthCard extends StatelessWidget {
  const MonthCard({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = summarize(app.transactions, app.month);
    final hidden = !app.showBalance;
    String v(int p) => hidden ? '₹ ••••' : money(p);
    Widget metric(
      IconData icon,
      Tone tone,
      String label,
      String value,
      String caption,
    ) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconSquare(icon, tone: tone, size: 25, radius: 6),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: K.label)),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: K.metric),
          ),
          const SizedBox(height: 4),
          Text(caption, style: K.small),
        ],
      ),
    );
    const line = BorderSide(color: K.border);
    return KCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Eyebrow('The month so far'),
                      const SizedBox(height: 6),
                      Text('Small steps. Clearer picture.', style: K.h3),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: K.soft,
                    border: Border.all(color: K.border),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(monthYear(app.month), style: K.label),
                ),
              ],
            ),
          ),
          Container(
            decoration: const BoxDecoration(border: Border(top: line)),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: metric(
                      Icons.south_west_rounded,
                      K.sage,
                      'Income',
                      v(s.incomePaise),
                      'Money earned',
                    ),
                  ),
                  const VerticalDivider(width: 1, color: K.border),
                  Expanded(
                    child: metric(
                      Icons.north_east_rounded,
                      K.peach,
                      'Expenses',
                      v(s.expensePaise),
                      'Money spent',
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            decoration: const BoxDecoration(border: Border(top: line)),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: metric(
                      Icons.account_balance_wallet_outlined,
                      K.blue,
                      'Savings',
                      v(s.savedPaise),
                      'Income − expenses',
                    ),
                  ),
                  const VerticalDivider(width: 1, color: K.border),
                  Expanded(
                    child: metric(
                      Icons.eco_outlined,
                      K.lilac,
                      'Savings rate',
                      s.incomePaise == 0
                          ? '—'
                          : '${(s.savingsRate * 100).round()}%',
                      "Of this month's income",
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            decoration: const BoxDecoration(border: Border(top: line)),
            child: Text(
              "Transfers and investment contributions aren't spending.",
              style: K.small,
            ),
          ),
        ],
      ),
    );
  }
}

class SpendingCard extends StatelessWidget {
  const SpendingCard({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final byCategory = <String, int>{};
    for (final t in app.transactions) {
      if (t.kind != TransactionKind.expense) continue;
      if (t.date.year != app.month.year || t.date.month != app.month.month) {
        continue;
      }
      byCategory.update(
        t.category,
        (v) => v + t.spendingPaise,
        ifAbsent: () => t.spendingPaise,
      );
    }
    final entries = byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<int>(0, (s, e) => s + e.value);
    if (total == 0) {
      return const EmptyState(
        title: 'Nothing spent yet',
        message: 'Expenses you add this month will show up here.',
      );
    }
    final topEntries = entries.length <= 5
        ? entries
        : [
            ...entries.take(4),
            MapEntry(
              'Other',
              entries.skip(4).fold<int>(0, (s, e) => s + e.value),
            ),
          ];
    final prevMonth = DateTime(app.month.year, app.month.month - 1);
    final prevTotal = app.transactions
        .where(
          (t) =>
              t.kind == TransactionKind.expense &&
              t.date.year == prevMonth.year &&
              t.date.month == prevMonth.month,
        )
        .fold<int>(0, (s, t) => s + t.spendingPaise);
    final deltaPct = prevTotal <= 0
        ? null
        : ((total - prevTotal) * 100 / prevTotal).round();
    final colors = [for (final e in topEntries) categoryTone(e.key).fg];
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (deltaPct != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('EXPENSES STRUCTURE', style: K.eyebrow),
                Text(
                  '${deltaPct >= 0 ? '+' : ''}$deltaPct% vs prior month',
                  style: K.small.copyWith(
                    color: deltaPct > 0 ? K.destructive : K.positive,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
          Semantics(
            label: 'Spending by category, total ${money(total)}',
            child: SizedBox(
              width: 112,
              height: 112,
              child: CustomPaint(
                painter: _DonutPainter([
                  for (final e in topEntries) e.value / total,
                ], colors),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Total', style: K.small),
                      Text(
                        app.showBalance ? money(total) : '₹ ••••',
                        style: K.title,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              children: [
                for (final (i, e) in topEntries.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: colors[i],
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            e.key.isEmpty ? 'Other' : e.key,
                            style: K.label.copyWith(color: K.text),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${(e.value * 100 / total).round()}%',
                          style: K.small,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.fractions, this.colors);
  final List<double> fractions;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 13.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    var start = -math.pi / 2;
    const gap = .04;
    for (var i = 0; i < fractions.length; i++) {
      final sweep = fractions[i] * 2 * math.pi;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0, sweep - gap),
        false,
        Paint()
          ..color = colors[i]
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.fractions.toString() != fractions.toString();
}

class _WalletAccountsGrid extends StatelessWidget {
  const _WalletAccountsGrid({required this.onRecords});
  final VoidCallback onRecords;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.accounts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('My Accounts', style: K.h3),
            TextButton.icon(
              onPressed: onRecords,
              icon: const Icon(Icons.list_alt_rounded, size: 18),
              label: const Text('Records'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final tileWidth = (constraints.maxWidth - 16) / 3;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < accounts.length; i++)
                  SizedBox(
                    width: tileWidth,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AccountDetailScreen(
                            accountId: accounts[i].id,
                            workspaceId: app.workspace,
                          ),
                        ),
                      ),
                      child: Container(
                        height: 64,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: accountTileColor(accounts[i], i),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  accountIcon(accounts[i].icon),
                                  size: 14,
                                  color: Colors.white.withValues(alpha: 0.9),
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Text(
                                    accounts[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              app.showBalance
                                  ? money(
                                      accountBalance(
                                        accounts[i],
                                        app.transactions,
                                      ),
                                    )
                                  : '₹ ••••',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  width: tileWidth,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AddAccountScreen(),
                      ),
                    ),
                    child: Container(
                      height: 64,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: K.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: K.border),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.add, size: 16, color: K.green),
                          SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Add account',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: K.text,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _QuickPills extends StatelessWidget {
  const _QuickPills({required this.onSpending});
  final VoidCallback onSpending;

  @override
  Widget build(BuildContext context) {
    Widget pill(IconData icon, String label, VoidCallback onTap) => ActionChip(
      avatar: Icon(icon, size: 16, color: K.green),
      label: Text(label),
      backgroundColor: K.surface,
      side: const BorderSide(color: K.border),
      onPressed: onTap,
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          pill(
            Icons.handshake_outlined,
            'Debts',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const DebtsScreen()),
            ),
          ),
          const SizedBox(width: 8),
          pill(Icons.pie_chart_outline, 'Spending', onSpending),
          const SizedBox(width: 8),
          pill(
            Icons.event_repeat_outlined,
            'Planned',
            () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const PlannerScreen(PlanType.bill),
              ),
            ),
          ),
          const SizedBox(width: 8),
          pill(
            Icons.account_balance_wallet_outlined,
            'Budgets',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BudgetsScreen()),
            ),
          ),
          const SizedBox(width: 8),
          pill(
            Icons.insights_outlined,
            'Reports',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReportsScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpcomingBillsCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final upcoming =
        app.items
            .where((i) => i.type == PlanType.bill && !i.done && i.date != null)
            .toList()
          ..sort((a, b) => a.date!.compareTo(b.date!));
    if (upcoming.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 14),
        KCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Upcoming Planned Payments', style: K.h3),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PlannerScreen(PlanType.bill),
                      ),
                    ),
                    child: const Text('Show more'),
                  ),
                ],
              ),
              for (final b in upcoming.take(4)) ...[
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const PlannerScreen(PlanType.bill),
                    ),
                  ),
                  leading: const IconSquare(
                    Icons.event_repeat_rounded,
                    tone: K.sage,
                  ),
                  title: Text(b.title, style: K.title),
                  subtitle: Text(
                    b.note.isEmpty ? 'Scheduled bill' : b.note,
                    style: K.small,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        app.showBalance ? '-${money(b.amount)}' : '₹ ••••',
                        style: K.amount.copyWith(color: K.destructive),
                      ),
                      Text(dayMonth(b.date!), style: K.small),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
