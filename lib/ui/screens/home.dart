import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../data/personal_sync.dart';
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
    final review = app.together ? 0 : app.pendingReviewCount;
    return RefreshIndicator(
      onRefresh: () async {
        app.recordDueBills(DateTime.now());
        final sync = SyncScope.of(context);
        if (sync != null && sync.enabled && !sync.busy) {
          await sync.sync();
        }
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 108),
        children: [
          PageHeading(title: '${_greeting()}, ${app.profileName}'),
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
          if (!app.hiddenSections.contains('Net worth')) ...[
            const NetWorthCard(),
            const SizedBox(height: 14),
          ],
          if (!app.hiddenSections.contains('Monthly summary'))
            const MonthCard(),
          _UpcomingBillsCard(),
          if (review > 0) ...[
            const SizedBox(height: 14),
            KCard(
              color: const Color(0xffeef2e7),
              borderColor: const Color(0xffe2e8d8),
              radius: 11,
              padding: const EdgeInsets.all(14),
              onTap: () => Navigator.of(
                context,
              ).push(MaterialPageRoute(builder: (_) => const ReviewScreen())),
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
            EmptyState(
              title: 'A fresh start for your plans',
              message: 'Create a goal to see your progress here.',
              actionLabel: 'Create goal',
              onAction: () => openAddGoal(context),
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
                  child: const Eyebrow('Latest activity'),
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
          if (!app.hiddenSections.contains('Spending breakdown')) ...[
            const SizedBox(height: 30),
            const SectionTitle(
              'Where it went',
              subtitle: 'Your share of this month’s spending.',
            ),
            const SizedBox(height: 14),
            const SpendingCard(),
          ],
          const SizedBox(height: 28),
          const DemoFooter(),
        ],
      ),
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
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff143b2c), K.netWorth, Color(0xff28674c)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.24),
          width: 1.1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x30143b2c),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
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
              Expanded(
                child: Text(
                  app.together ? 'Shared net worth' : 'Net worth',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xffd3e0cc),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                onPressed: app.toggleBalance,
                tooltip: hidden ? 'Show balances' : 'Hide balances',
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
              child: RepaintBoundary(
                child: SizedBox(
                  height: 64,
                  width: double.infinity,
                  child: CustomPaint(painter: _SparklinePainter(trend)),
                ),
              ),
            ),
          const SizedBox(height: 6),
          if (!hidden)
            ExcludeSemantics(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final labelWidth =
                      MediaQuery.textScalerOf(context).scale(11) * 3.5;
                  final labels =
                      constraints.maxWidth >= labelWidth * months.length
                      ? months
                      : [months.first, months.last];
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final label in labels)
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 11,
                            letterSpacing: .6,
                            color: Color(0xffa3b89b),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          const SizedBox(height: 10),
          const Divider(color: Color(0x10ffffff)),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Text(
                'Assets minus liabilities',
                style: TextStyle(fontSize: 11.5, color: Color(0xffa3b89b)),
              ),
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
    final transactions = app.transactions;
    final shares = expenseShares(transactions);
    final byCategory = <String, int>{};
    for (final t in transactions) {
      if (t.kind != TransactionKind.expense) continue;
      if (t.date.year != app.month.year || t.date.month != app.month.month) {
        continue;
      }
      byCategory.update(
        t.category,
        (v) => v + (shares[t] ?? 0),
        ifAbsent: () => (shares[t] ?? 0),
      );
    }
    final net = byCategory.values.fold<int>(0, (sum, amount) => sum + amount);
    final entries = byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sliceTotal = entries.fold<int>(0, (sum, e) => sum + e.value);
    if (byCategory.isEmpty) {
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
              'Other categories',
              entries.skip(4).fold<int>(0, (s, e) => s + e.value),
            ),
          ];
    final prevMonth = DateTime(app.month.year, app.month.month - 1);
    final prevTotal = transactions
        .where(
          (t) =>
              t.kind == TransactionKind.expense &&
              t.date.year == prevMonth.year &&
              t.date.month == prevMonth.month,
        )
        .fold<int>(0, (sum, t) => sum + (shares[t] ?? 0));
    final deltaPct = !app.showBalance || prevTotal <= 0
        ? null
        : ((net - prevTotal) * 100 / prevTotal).round();
    const palette = [
      Color(0xff3b6c54),
      Color(0xff557a9a),
      Color(0xffa67648),
      Color(0xff80668f),
      Color(0xff82934f),
    ];
    final colors = palette.take(topEntries.length).toList();

    final legend = Column(
      children: [
        for (final (i, entry) in topEntries.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: colors[i],
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.key.isEmpty ? 'Other' : entry.key,
                    style: K.label.copyWith(color: K.text),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${(entry.value * 100 / sliceTotal).round()}%',
                  style: K.small,
                ),
              ],
            ),
          ),
      ],
    );
    final chart = ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: 104,
          child: CustomPaint(
            painter: _DonutPainter([
              for (final entry in topEntries) entry.value / sliceTotal,
            ], colors),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdaptivePair(
            primary: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Net spending'),
                const SizedBox(height: 4),
                MoneyLabel(
                  app.showBalance ? money(net, showPaise: true) : '₹ ••••',
                  style: K.h2,
                ),
              ],
            ),
            secondary: deltaPct == null
                ? const SizedBox.shrink()
                : Text(
                    '${deltaPct > 0
                        ? '+'
                        : deltaPct < 0
                        ? '−'
                        : ''}'
                    '${deltaPct.abs()}% vs prior month',
                    style: K.small.copyWith(
                      color: deltaPct > 0
                          ? K.destructive
                          : deltaPct < 0
                          ? K.positive
                          : K.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
          const SizedBox(height: 12),
          if (topEntries.isEmpty)
            Text(
              net < 0
                  ? 'Refunds exceeded spending this month.'
                  : 'No net spending to chart this month.',
              style: K.small,
            )
          else ...[
            LayoutBuilder(
              builder: (context, limits) {
                if (limits.maxWidth < 300 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: chart),
                      const SizedBox(height: 10),
                      legend,
                    ],
                  );
                }
                return Row(
                  children: [
                    chart,
                    const SizedBox(width: 16),
                    Expanded(child: legend),
                  ],
                );
              },
            ),
            if (net != sliceTotal) ...[
              const SizedBox(height: 8),
              Text(
                'Refunds reduce the total. Only categories with net spending are charted.',
                style: K.small,
              ),
            ],
          ],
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
    final accounts = app.activeAccounts;
    final workspaceId = app.workspace;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (MediaQuery.textScalerOf(context).scale(14) > 19) ...[
          const SectionTitle('My Accounts'),
          TextButton(onPressed: onRecords, child: const Text('Records')),
        ] else
          SectionTitle('My Accounts', action: 'Records', onAction: onRecords),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 8.0;
            final scaler = MediaQuery.textScalerOf(context);
            final minWidth = (scaler.scale(12) * 7 + 16).clamp(99.0, 160.0);
            final columns = ((constraints.maxWidth + gap) / (minWidth + gap))
                .floor()
                .clamp(1, 3);
            final tileWidth =
                (constraints.maxWidth - gap * (columns - 1)) / columns;
            final tiles = <Widget>[
              for (final (i, account) in accounts.indexed)
                _AccountTile(
                  width: tileWidth,
                  icon: accountIcon(account.icon),
                  label: account.name,
                  background: Color.alphaBlend(
                    Colors.black.withValues(alpha: .22),
                    accountTileColor(account, i),
                  ),
                  foreground: Colors.white,
                  balance: app.showBalance
                      ? money(accountBalance(account, app.transactions))
                      : '₹ ••••',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AccountDetailScreen(
                        accountId: account.id,
                        workspaceId: workspaceId,
                      ),
                    ),
                  ),
                ),
              _AccountTile(
                width: tileWidth,
                icon: Icons.add,
                label: 'Add account',
                background: K.surface,
                foreground: K.green,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddAccountScreen()),
                ),
              ),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var r = 0; r < tiles.length; r += columns) ...[
                  if (r > 0) const SizedBox(height: gap),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (
                          var c = 0;
                          c < columns && r + c < tiles.length;
                          c++
                        ) ...[
                          if (c > 0) const SizedBox(width: gap),
                          tiles[r + c],
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.width,
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.onTap,
    this.balance,
  });

  final double width;
  final IconData icon;
  final String label;
  final Color background, foreground;
  final String? balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GlassPress(
    haptic: true,
    onTap: onTap,
    child: SizedBox(
      width: width,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: balance == null
              ? null
              : [
                  BoxShadow(
                    color: background.withValues(alpha: 0.24),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: balance == null
                  ? Colors.white.withValues(alpha: 0.85)
                  : Colors.white.withValues(alpha: 0.34),
              width: 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(
              color: balance == null
                  ? Colors.white.withValues(alpha: 0.72)
                  : null,
              gradient: balance == null
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color.lerp(background, Colors.white, 0.16) ??
                            background,
                        background,
                      ],
                    ),
            ),
            child: InkWell(
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 74),
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 10,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: balance == null
                              ? EdgeInsets.zero
                              : const EdgeInsets.all(4),
                          decoration: balance == null
                              ? null
                              : BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.22),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                          child: Icon(icon, size: 15, color: foreground),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: foreground,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (balance != null) ...[
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          balance!,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _QuickPills extends StatelessWidget {
  const _QuickPills({required this.onSpending});
  final VoidCallback onSpending;

  @override
  Widget build(BuildContext context) {
    Widget pill(IconData icon, String label, VoidCallback onTap) => ActionChip(
      avatar: Icon(icon, size: 16, color: K.green),
      label: Text(label),
      backgroundColor: Colors.white.withValues(alpha: 0.8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(99)),
      side: BorderSide(color: Colors.white.withValues(alpha: 0.9), width: 1),
      onPressed: onTap,
    );

    final activeDebts = AppScope.of(context).debts
        .where((d) => !d.isClosed)
        .length;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          pill(
            Icons.handshake_outlined,
            activeDebts > 0 ? 'Debts ($activeDebts)' : 'Debts',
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
              SectionTitle(
                'Upcoming planned payments',
                action: 'Show more',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PlannerScreen(PlanType.bill),
                  ),
                ),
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
                  subtitle: AdaptivePair(
                    primary: Text(
                      '${dayMonth(b.date!)} · ${b.note.isEmpty ? 'Scheduled bill' : b.note}',
                      style: K.small,
                    ),
                    secondary: MoneyLabel(
                      app.showBalance ? '-${money(b.amount)}' : '₹ ••••',
                      style: K.amount.copyWith(color: K.destructive),
                    ),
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
