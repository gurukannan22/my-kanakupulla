import 'package:flutter/material.dart' hide Flow;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../planner/upcoming_bill.dart';
import '../../common/menu_row.dart';
import '../../common/add_action.dart';
import '../../common/amount_field.dart';
import '../../common/calendar_date_field.dart';
import '../../common/creation_fields.dart';
import '../../common/form_page.dart';
import '../../../domain/money.dart' show parseRupees;
import '../add_account/add_account_screen.dart';
import '../planner/plan_card.dart';
import '../../common/notice.dart';
import '../../common/account_tile_color.dart';
import '../../common/color_strip.dart';
import '../../common/k_progress.dart';
import '../../common/category_circle.dart';
import '../../common/sub_page.dart';
import '../../common/thumb_bar.dart';
import '../../common/full_date.dart';
import '../../common/section_title.dart';
import '../../common/header_block.dart';
import '../explore/app_features.dart';
import '../../../application/app_controller.dart';
import '../../../domain/flat_and_food.dart';
import '../../../domain/insights.dart';
import '../../../domain/investment_worth.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/statistics.dart';
import '../../../domain/statistics_period.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/record_label_chip.dart';
import '../../common/row_actions.dart';
import '../../common/segmented.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../debts/debts_screen.dart';
import '../planner/plan_presentation.dart';
import '../trackers/trackers_screen.dart';
import 'category_records_screen.dart';
import 'stat_charts.dart';
import '../../common/press_scale.dart';
import '../../common/page_tint.dart';

part 'assets_tab.dart';
part 'balance_tab.dart';
part 'cash_flow_tab.dart';
part 'credit_tab.dart';
part 'investments_tab.dart';
part 'outlook_tab.dart';
part 'report_tab.dart';
part 'spending_tab.dart';
part 'stat_cards.dart';

enum StatTab {
  spending('Spending', ranged: true, byAccount: true),
  cashFlow('Cash flow', ranged: true, byAccount: true),
  balance('Balance', ranged: true, byAccount: true),
  investments('Investments', ranged: true),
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
class ReportsScreen extends ConsumerStatefulWidget implements TintedPage {
  const ReportsScreen({
    super.key,
    this.tab = StatTab.spending,
    this.investmentWorkspace,
  });
  final String? investmentWorkspace;
  final StatTab tab;

  @override
  Color pageTint(BuildContext context) => AppFeature.statistics.color;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(
    length: StatTab.values.length,
    initialIndex: widget.tab.index,
    vsync: this,
  )..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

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
    final current = StatTab.values[_tabs.index];
    final investmentStats =
        widget.investmentWorkspace == null ||
            widget.investmentWorkspace == app.workspace
        ? stats
        : _Stats(app, _range, null, workspace: widget.investmentWorkspace);
    final investmentPage = current == StatTab.investments;
    return PageTint.scope(
      color: investmentPage
          ? AppFeature.investments.color
          : AppFeature.statistics.color,
      child: Scaffold(
        appBar: AppBar(
          title: PageTitle(investmentPage ? 'Investments' : 'Statistics'),
          actions: [
            if (current.byAccount && options.length > 1)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: K.onTint),
                onPressed: () => _chooseAccounts(options),
                icon: const Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 20,
                ),
                label: Text(stats.chosen == null ? 'All' : stats.accountLabel),
              ),
          ],
          bottom: TabBar(
            controller: _tabs,
            padding: const EdgeInsets.symmetric(horizontal: K.s2),
            labelPadding: const EdgeInsets.symmetric(horizontal: K.s3),
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final t in StatTab.values) Tab(text: t.label)],
          ),
        ),
        bottomNavigationBar: !current.ranged
            ? null
            : ThumbZone(
                inset: K.s3,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PillChoices(
                      options: [for (final r in StatRange.values) r.label],
                      selected: _range.label,
                      onSelected: (label) => setState(
                        () => _range = StatRange.values.firstWhere(
                          (r) => r.label == label,
                        ),
                      ),
                    ),
                    if (investmentPage &&
                        investmentStats.canEditInvestments) ...[
                      const SizedBox(height: K.s2),
                      _addInvestmentAction(context, investmentStats),
                    ],
                  ],
                ),
              ),
        body: TabBarView(
          controller: _tabs,
          children: [
            for (final tab in StatTab.values)
              ListView(
                key: PageStorageKey(tab),
                padding: const EdgeInsets.only(bottom: 40),
                children: [
                  if (!stats.shown) const _HiddenAmounts(),
                  switch (tab) {
                    StatTab.spending => _SpendingTab(stats),
                    StatTab.cashFlow => _CashFlowTab(stats),
                    StatTab.balance => _BalanceTab(stats),
                    StatTab.outlook => _OutlookTab(stats),
                    StatTab.credit => _CreditTab(stats),
                    StatTab.investments => _InvestmentsTab(investmentStats),
                    StatTab.assets => _AssetsTab(
                      stats,
                      onInvestments: () =>
                          _tabs.animateTo(StatTab.investments.index),
                    ),
                    StatTab.report => _ReportTab(stats),
                  },
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Everything the tabs read, worked out once for the chosen range.
class _Stats {
  _Stats(this.app, StatRange range, this.chosen, {String? workspace})
    : workspace = workspace ?? app.workspace,
      period = StatPeriod(range, DateTime.now());
  final AppController app;
  final String workspace;
  bool get canEditInvestments => workspace == 'me' || app.linked;
  final StatPeriod period;
  final Set<String>? chosen;

  StatRange get range => period.range;
  DateTime get today => period.today;
  bool get shown => app.showBalance;
  late final List<LedgerTransaction> transactions = canEditInvestments
      ? app.ledger.transactionsFor(workspace)
      : const [];
  late final List<LedgerAccount> accounts = canEditInvestments
      ? app.ledger
            .accountsFor(workspace)
            .where((a) => a.isFinancialAccount)
            .toList()
      : const [];
  late final Map<String, LedgerAccount> byId = {
    for (final a in accounts) a.id: a,
  };
  late final List<CashEntry> entries = cashEntries(
    transactions,
    accounts: chosen,
  );
  late final Flow now = flowIn(entries, period.span);
  late final Flow before = flowIn(entries, period.previous);

  /// The day before the range, which its changes are counted from.
  late final DateTime eve = DateTime(
    period.span.start.year,
    period.span.start.month,
    period.span.start.day - 1,
  );

  /// Every investment ever used, on [eve] and at the end of each bucket.
  late final InvestmentTotals investments = InvestmentTotals([
    ...investmentWorths(
      accounts: app.investmentAccountsFor(workspace),
      transactions: transactions,
      items: app.itemsFor(workspace),
      days: [eve, for (final b in period.buckets) b.last],
      today: today,
    ),
  ]);

  /// Resets a picked bar when the chart under it changes.
  late final Object chartKey = Object.hash(
    range,
    chosen == null ? null : Object.hashAllUnordered(chosen!),
  );

  bool counts(LedgerAccount a) => chosen == null || chosen!.contains(a.id);

  /// With a plus or minus in front, for growth and changes.
  String signed(int paise) => !shown
      ? K.masked
      : '${paise > 0
            ? '+'
            : paise < 0
            ? '−'
            : ''}${planAmount(paise.abs())}';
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

  /// [periodLabel] inside a sentence.
  String get during => switch (range) {
    StatRange.month => 'this month',
    _ => 'in the last ${range.label}',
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
