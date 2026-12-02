import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../data/personal_sync.dart';
import '../../domain/ledger.dart';
import '../../domain/budget.dart';
import '../../domain/planner.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account_detail.dart';
import 'budgets.dart';
import 'debts.dart';
import 'create_forms.dart';
import 'more.dart' show AccountsScreen;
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
        const SizedBox(height: 18),
      ],
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onTab, required this.onAdd});
  final ValueChanged<int> onTab;
  final VoidCallback onAdd;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Stored hidden-section keys mapped to the titles shown on Home.
const homeCardTitles = {
  'Spending breakdown': 'Expenses structure',
  'Recent transactions': 'Last records overview',
  'Net worth': 'Balance Trend',
  'Upcoming planned payments': 'Upcoming Planned Payments',
  'Monthly summary': 'Cash flow',
};

class _HomeScreenState extends State<HomeScreen>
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
    final app = AppScope.of(context);
    final tx = app.transactions;
    final goals = app.goals.where((g) => g.active).take(2).toList();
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
              final sync = SyncScope.of(context);
              if (sync != null && sync.enabled && !sync.busy) {
                await sync.sync();
              }
            },
            child: ListView(
              key: PageStorageKey(_planning),
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 96),
              children: [
                if (app.local &&
                    (AuthScope.maybeOf(context)?.signedIn ?? false))
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.group_outlined),
                      label: const Text('Together'),
                      onPressed: () => _push(const OnlineCoupleScreen()),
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
                          style: const TextStyle(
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
                        side: const BorderSide(color: Color(0xff555555)),
                        textStyle: const TextStyle(fontSize: 13),
                      ),
                      icon: const Icon(Icons.format_list_bulleted, size: 16),
                      label: const Text('Records'),
                      onPressed: () => widget.onTab(1),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Divider(height: 1, color: Color(0xff333333)),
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
                            const Icon(
                              Icons.chevron_right_rounded,
                              color: K.muted,
                            ),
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
        side: const BorderSide(color: Color(0xff555555)),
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
    builder: (context) {
      final app = AppScope.of(context);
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
              onChanged: (visible) => app.setHidden('Warranty promo', !visible),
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
  );
}

/// Small square outlined icon button, as beside "My accounts".
class _BoxIconButton extends StatelessWidget {
  const _BoxIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              border: Border.all(color: const Color(0xff555555)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: K.text),
          ),
        ),
      ),
    ),
  );
}

/// A Home dashboard card: title, overflow menu, content and "Show more".
class _DashCard extends StatelessWidget {
  const _DashCard({
    required this.title,
    required this.child,
    this.onHide,
    this.onMore,
    this.padChild = true,
  });
  final String title;
  final Widget child;
  final VoidCallback? onHide, onMore;
  final bool padChild;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: KCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, onHide == null ? 14 : 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: K.h3.copyWith(fontSize: 17)),
                ),
                if (onHide != null)
                  PopupMenuButton<void>(
                    tooltip: '$title options',
                    icon: const Icon(Icons.more_vert_rounded, color: K.muted),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        onTap: onHide,
                        child: const Text('Hide card'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Padding(
            padding: padChild
                ? const EdgeInsets.fromLTRB(16, 6, 16, 14)
                : const EdgeInsets.only(top: 6),
            child: child,
          ),
          if (onMore != null) ...[
            const Divider(height: 1),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TextButton(
                  onPressed: onMore,
                  child: const Text('Show more'),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.onAdd, required this.onClose});
  final VoidCallback onAdd, onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: KCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: CircleAvatar(
              radius: 22,
              backgroundColor: K.blue.bg,
              child: const Icon(
                Icons.verified_user_outlined,
                color: K.button,
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Keep track of warranties', style: K.title),
                const SizedBox(height: 4),
                Text(
                  'Save the purchase date and cover period so you know '
                  'what is still protected.',
                  style: K.small,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onAdd,
                    child: const Text('Add warranty'),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss warranty tip',
            onPressed: onClose,
            icon: const Icon(Icons.close_rounded, size: 20, color: K.muted),
          ),
        ],
      ),
    ),
  );
}

class _BudgetLine extends StatelessWidget {
  const _BudgetLine({
    required this.title,
    required this.spent,
    required this.limit,
    required this.hidden,
  });
  final String title;
  final int spent, limit;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final ratio = limit <= 0 ? 0.0 : spent / limit;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdaptivePair(
            primary: Text(title, style: K.bodyStrong),
            secondary: Text(
              hidden ? 'Amounts hidden' : '${money(spent)} of ${money(limit)}',
              style: K.label,
            ),
          ),
          const SizedBox(height: 8),
          KProgress(
            ratio.clamp(0, 1).toDouble(),
            fill: ratio > 1 ? K.destructive : K.positive,
          ),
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
    final pct = before == 0 ? null : (change * 100 / before.abs()).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('TODAY', style: K.eyebrow),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  hidden ? '₹ ••••••' : money(now),
                  style: K.h1.copyWith(fontSize: 24),
                ),
              ),
            ),
            if (!hidden && pct != null)
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'vs past period',
                      style: K.small,
                      textAlign: TextAlign.end,
                    ),
                    Text(
                      '${pct >= 0 ? '+' : '−'}${pct.abs()}%',
                      style: K.bodyStrong.copyWith(
                        color: pct >= 0 ? K.positive : K.destructive,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (!hidden) ...[
          ExcludeSemantics(
            child: RepaintBoundary(
              child: SizedBox(
                height: 110,
                width: double.infinity,
                child: CustomPaint(painter: _SparklinePainter(trend)),
              ),
            ),
          ),
          const SizedBox(height: 6),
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
                    for (final label in labels) Text(label, style: K.small),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Assets minus liabilities · balance on ${dayMonth(lastDay)} '
            '${lastDay.year} was ${money(before)}',
            style: K.small,
          ),
        ] else
          Text('Amounts are hidden.', style: K.small),
      ],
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
            K.button.withValues(alpha: .35),
            K.button.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = K.button
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(pts.last, 3.5, Paint()..color = K.button);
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
  const SpendingCard({super.key, this.framed = true});

  /// False when a parent card already supplies the frame.
  final bool framed;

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
    final content = Column(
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
    );
    return framed ? KCard(child: content) : content;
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
  const _WalletAccountsGrid();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.activeAccounts;
    final transactions = app.transactions;
    final workspaceId = app.workspace;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Reference grid: three columns, 5dp gutters, tiles ~2.8:1.
        const gap = 5.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = scale > 1.6 ? 2 : 3;
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final tileHeight =
            (tileWidth * .36).clamp(38.0, 56.0) * scale.clamp(1.0, 1.6);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, account) in accounts.indexed)
              _AccountTile(
                width: tileWidth,
                height: tileHeight,
                label: account.name,
                icon: accountIcon(account.icon),
                color: accountTileColor(account, i),
                balance: app.showBalance
                    ? money(accountBalance(account, transactions))
                    : '₹ ••••',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => AccountDetailScreen(
                      accountId: account.id,
                      workspaceId: workspaceId,
                    ),
                  ),
                ),
              ),
            _AccountTile(
              width: tileWidth,
              height: tileHeight,
              label: 'Add account',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const AddAccountScreen(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Solid colour account tile: icon and name over the balance. Without
/// [color] it draws the outlined "Add account" tile.
class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.width,
    required this.height,
    required this.label,
    required this.onTap,
    this.icon,
    this.color,
    this.balance,
  });

  final double width;
  final double height;
  final String label;
  final IconData? icon;
  final Color? color;
  final String? balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final add = color == null;
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: color ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(add ? 6 : 4),
          side: add
              ? const BorderSide(color: Color(0xff555555))
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            child: add
                ? Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add\naccount',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: K.button,
                            fontSize: 11,
                            height: 1.15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const Icon(Icons.add_rounded, size: 20, color: K.button),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(icon, size: 11, color: Colors.white),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          balance ?? '',
                          maxLines: 1,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            height: 1.2,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _UpcomingBillsCard extends StatelessWidget {
  const _UpcomingBillsCard({required this.onHide});
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final upcoming =
        app.items
            .where((i) => i.type == PlanType.bill && !i.done && i.date != null)
            .toList()
          ..sort((a, b) => a.date!.compareTo(b.date!));
    if (upcoming.isEmpty) return const SizedBox.shrink();
    void open() => Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const PlannerScreen(PlanType.bill),
      ),
    );
    return _DashCard(
      title: homeCardTitles['Upcoming planned payments']!,
      onHide: onHide,
      onMore: open,
      padChild: false,
      child: Column(
        children: [
          for (final (i, b) in upcoming.take(4).indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 64),
            InkWell(
              onTap: open,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 20,
                      backgroundColor: K.transfer,
                      child: Icon(
                        Icons.event_repeat_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(b.title, style: K.title),
                          Text(
                            b.note.isEmpty ? 'Scheduled bill' : b.note,
                            style: K.small,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          MoneyLabel(
                            app.showBalance ? '-${money(b.amount)}' : '₹ ••••',
                            style: K.amount.copyWith(color: K.destructive),
                          ),
                          Text(
                            dayMonth(b.date!),
                            style: K.small,
                            textAlign: TextAlign.end,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
