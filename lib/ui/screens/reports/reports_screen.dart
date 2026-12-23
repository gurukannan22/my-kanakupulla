import 'package:flutter/material.dart' hide Flow;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/insights.dart';
import '../../../domain/ledger.dart';
import '../../../domain/statistics.dart';
import '../../../domain/statistics_period.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/glass_app_bar.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/liquid_backdrop.dart';
import '../../common/money_label.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/segmented.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../debts/debts_screen.dart';
import '../planner/plan_presentation.dart';
import '../trackers/trackers_screen.dart';
import 'category_records_screen.dart';
import 'stat_charts.dart';
import '../../common/press_scale.dart';

part 'assets_tab.dart';
part 'balance_tab.dart';
part 'cash_flow_tab.dart';
part 'credit_tab.dart';
part 'outlook_tab.dart';
part 'report_tab.dart';
part 'spending_tab.dart';
part 'stat_cards.dart';

enum StatTab {
  spending('Spending', ranged: true, byAccount: true),
  cashFlow('Cash flow', ranged: true, byAccount: true),
  balance('Balance', ranged: true, byAccount: true),
  outlook('Outlook'),
  credit('Credit'),
  assets('Assets', ranged: true),
  report('Report', ranged: true, byAccount: true);

  const StatTab(this.label, {this.ranged = false, this.byAccount = false});
  final String label;

  /// Whether the time range and the account choice change this tab.
  final bool ranged, byAccount;
}

/// Where money goes, what is coming, what is owned and what is owed.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.tab = StatTab.spending});
  final StatTab tab;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  StatRange _range = StatRange.days30;

  /// Null counts every account.
  Set<String>? _accounts;

  Future<void> _chooseAccounts(List<LedgerAccount> options) async {
    final chosen = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _AccountSheet(options, _accounts),
    );
    if (chosen == null || !mounted) return;
    setState(
      () => _accounts = chosen.isEmpty || chosen.length == options.length
          ? null
          : chosen,
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final options = [
      for (final a in app.accounts)
        if (isSpendable(a) || a.icon == 'card') a,
    ];
    // An account deleted meanwhile must not leave an empty filter behind.
    final ids = {for (final a in options) a.id};
    final kept = _accounts?.intersection(ids);
    final stats = _Stats(
      app,
      _range,
      kept == null || kept.isEmpty ? null : kept,
    );
    return DefaultTabController(
      length: StatTab.values.length,
      initialIndex: widget.tab.index,
      child: Scaffold(
        appBar: glassAppBar(
          title: Text('Statistics', style: K.h2),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: K.button,
            labelColor: K.text,
            unselectedLabelColor: K.muted,
            dividerColor: K.divider,
            tabs: [for (final t in StatTab.values) Tab(text: t.label)],
          ),
        ),
        body: LiquidBackdrop(
          child: SafeArea(
            top: false,
            child: TabBarView(
              children: [
                for (final tab in StatTab.values)
                  ListView(
                    key: PageStorageKey(tab),
                    padding: const EdgeInsets.fromLTRB(K.s4, K.s2, K.s4, 40),
                    children: [
                      if (tab.ranged)
                        // Its own key keeps its scroll position apart from
                        // the page's.
                        KeyedSubtree(
                          key: const PageStorageKey('range'),
                          child: PillChoices(
                            options: [
                              for (final r in StatRange.values) r.label,
                            ],
                            selected: _range.label,
                            onSelected: (label) => setState(
                              () => _range = StatRange.values.firstWhere(
                                (r) => r.label == label,
                              ),
                            ),
                          ),
                        ),
                      if (tab.byAccount && options.length > 1)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => _chooseAccounts(options),
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: Text(stats.accountLabel),
                          ),
                        ),
                      const SizedBox(height: K.s2),
                      if (!stats.shown) ...[
                        const KCard(child: _HiddenAmounts()),
                        const SizedBox(height: K.s4),
                      ],
                      switch (tab) {
                        StatTab.spending => _SpendingTab(stats),
                        StatTab.cashFlow => _CashFlowTab(stats),
                        StatTab.balance => _BalanceTab(stats),
                        StatTab.outlook => _OutlookTab(stats),
                        StatTab.credit => _CreditTab(stats),
                        StatTab.assets => _AssetsTab(stats),
                        StatTab.report => _ReportTab(stats),
                      },
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything the tabs read, worked out once for the chosen range.
class _Stats {
  _Stats(this.app, StatRange range, this.chosen)
    : period = StatPeriod(range, DateTime.now());
  final AppController app;
  final StatPeriod period;
  final Set<String>? chosen;

  StatRange get range => period.range;
  DateTime get today => period.today;
  bool get shown => app.showBalance;
  late final List<LedgerTransaction> transactions = app.transactions;
  late final List<LedgerAccount> accounts = app.accounts;
  late final Map<String, LedgerAccount> byId = {
    for (final a in accounts) a.id: a,
  };
  late final List<CashEntry> entries = cashEntries(
    transactions,
    accounts: chosen,
  );
  late final Flow now = flowIn(entries, period.span);
  late final Flow before = flowIn(entries, period.previous);

  /// Resets a picked bar when the chart under it changes.
  late final Object chartKey = Object.hash(
    range,
    chosen == null ? null : Object.hashAllUnordered(chosen!),
  );

  bool counts(LedgerAccount a) => chosen == null || chosen!.contains(a.id);
  String amount(int paise) => shown ? planAmount(paise) : K.masked;
  double part(int value, int whole) =>
      shown && whole > 0 ? (value / whole).clamp(0.0, 1.0) : 0;

  String get accountLabel {
    final ids = chosen;
    if (ids == null) return 'All accounts';
    return ids.length == 1
        ? byId[ids.first]?.name ?? '1 account'
        : '${ids.length} accounts';
  }

  String get periodLabel => switch (range) {
    StatRange.month => monthYear(today),
    _ => 'Last ${range.label}',
  };

  String get beforeLabel => switch (range) {
    StatRange.month => 'the same days last month',
    StatRange.year => 'the year before',
    _ => 'the ${range.label} before',
  };

  late final List<StatSlot> slots = [
    for (final b in period.buckets)
      range.byMonth
          ? (
              short: monthShort(b.start.month),
              tiny: monthShort(b.start.month)[0],
              full: monthYear(b.start),
            )
          : range.byWeek
          ? (
              short: dayMonth(b.start),
              tiny: null,
              full: '${dayMonth(b.start)} to ${dayMonth(b.last)}',
            )
          : range == StatRange.week
          ? (
              short: _weekdays[b.start.weekday - 1],
              tiny: _weekdays[b.start.weekday - 1][0],
              full: dayMonth(b.start),
            )
          : (short: dayMonth(b.start), tiny: null, full: dayMonth(b.start)),
  ];

  /// "12% more than the 30 days before", or why that cannot be said.
  String change(int now, int before) {
    final percent = percentChange(now, before);
    if (percent == null) return 'Nothing to compare with in $beforeLabel';
    if (percent == 0) return 'About the same as $beforeLabel';
    return '${percent.abs()}% ${percent > 0 ? 'more' : 'less'} '
        'than $beforeLabel';
  }
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class _AccountSheet extends StatefulWidget {
  const _AccountSheet(this.options, this.chosen);
  final List<LedgerAccount> options;
  final Set<String>? chosen;

  @override
  State<_AccountSheet> createState() => _AccountSheetState();
}

class _AccountSheetState extends State<_AccountSheet> {
  late final Set<String> _picked = {...?widget.chosen};

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: K.s5),
        child: Text('Accounts to count', style: K.h2),
      ),
      const SizedBox(height: K.s2),
      Flexible(
        child: ListView(
          shrinkWrap: true,
          children: [
            CheckboxListTile(
              title: const Text('All accounts'),
              value: _picked.isEmpty,
              onChanged: (_) => setState(_picked.clear),
            ),
            for (final a in widget.options)
              CheckboxListTile(
                secondary: AccountBadge(a, size: 32),
                title: Text(a.name),
                value: _picked.contains(a.id),
                onChanged: (on) => setState(
                  () => on! ? _picked.add(a.id) : _picked.remove(a.id),
                ),
              ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(K.s5, K.s3, K.s5, K.s5),
        child: FilledButton(
          onPressed: () => Navigator.pop(context, _picked),
          child: const Text('Done'),
        ),
      ),
    ],
  );
}
