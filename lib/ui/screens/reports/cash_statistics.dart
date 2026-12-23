part of 'reports_screen.dart';

class _CashStatistics extends ConsumerStatefulWidget {
  const _CashStatistics({required this.count, required this.onCount});
  final int count;
  final ValueChanged<int> onCount;

  @override
  ConsumerState<_CashStatistics> createState() => _CashStatisticsState();
}

class _CashStatisticsState extends ConsumerState<_CashStatistics> {
  static const _shown = 6;
  DateTime? _month;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    final transactions = app.transactions;
    if (transactions.isEmpty) {
      return const EmptyState(
        icon: Icons.bar_chart_rounded,
        title: 'No records yet',
        message: 'Add an income or expense to see your first chart.',
      );
    }
    String amount(int paise) => app.showBalance ? planAmount(paise) : K.masked;
    final series = monthlySeries(transactions, today, count: widget.count);
    final picked = series.firstWhere(
      (m) => m.month == _month,
      orElse: () => series.last,
    );
    final usual = usualMonthlySpending(series, today);
    final running =
        picked.month.year == today.year && picked.month.month == today.month;
    final categories = categoryStats(transactions, picked.month, today: today);
    final largest = categories.isEmpty ? 0 : categories.first.amount;
    final visible = _all ? categories : categories.take(_shown).toList();
    final tracked = trackerTotals(app.items);
    final kept = picked.income - picked.expense;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (app.showBalance) ...[
                MonthBars(
                  months: series,
                  selected: picked.month,
                  onSelected: (m) => setState(() {
                    _month = m;
                    _all = false;
                  }),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _RangeButton(
                    count: widget.count,
                    onCount: widget.onCount,
                  ),
                ),
                Text(
                  picked.income == 0 && picked.expense == 0
                      ? 'Nothing recorded in ${monthYear(picked.month)}.'
                      : kept >= 0
                      ? '${planAmount(kept)} left over in '
                            '${monthYear(picked.month)}.'
                      : 'You spent ${planAmount(-kept)} more than you earned '
                            'in ${monthYear(picked.month)}.',
                  style: K.bodyStrong,
                ),
                if (usual != null) ...[
                  const SizedBox(height: K.s1),
                  Text(
                    'You usually spend about ${money(_rounded(usual))} '
                    'a month.',
                    style: K.small,
                  ),
                ],
              ] else
                const _HiddenAmounts(),
            ],
          ),
        ),
        const SizedBox(height: K.s6),
        SectionTitle(
          'Spending in ${monthYear(picked.month)}',
          subtitle: categories.isEmpty
              ? null
              : running
              ? 'Compared with the same days last month.'
              : 'Compared with the month before.',
        ),
        const SizedBox(height: K.s3),
        if (categories.isEmpty)
          Text('Nothing spent in this month.', style: K.body)
        else
          KCard(
            padding: const EdgeInsets.symmetric(vertical: K.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final c in visible)
                  InkWell(
                    onTap: () => pushPage(
                      context,
                      CategoryRecordsScreen(
                        category: c.category,
                        month: picked.month,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: K.pad,
                        vertical: K.s3,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          IconSquare(
                            categoryIcon(c.category),
                            tone: categoryTone(c.category),
                            size: 36,
                          ),
                          const SizedBox(width: K.s3),
                          Expanded(
                            child: _AmountBar(
                              label: c.category.isEmpty ? 'Other' : c.category,
                              amount: amount(c.amount),
                              part: app.showBalance && largest > 0
                                  ? c.amount / largest
                                  : 0,
                              color: ChartColors.moneyOut,
                              note: app.showBalance ? _change(c) : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (categories.length > _shown)
                  TextButton(
                    onPressed: () => setState(() => _all = !_all),
                    child: Text(
                      _all
                          ? 'Show fewer'
                          : 'Show all ${categories.length} categories',
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: K.s6),
        const SectionTitle('Coming up'),
        const SizedBox(height: K.s3),
        KCard(
          padding: const EdgeInsets.symmetric(vertical: K.s1),
          child: Column(
            children: [
              ListTile(
                title: const Text('Cash after upcoming bills'),
                subtitle: AdaptivePair(
                  primary: const Text('Next 30 days, including overdue bills'),
                  secondary: MoneyLabel(
                    amount(
                      _spendable(app.accounts, transactions) -
                          upcomingBills(
                            app.items,
                            DateTime(today.year, today.month, today.day + 30),
                          ),
                    ),
                  ),
                ),
              ),
              ListTile(
                title: const Text('Subscriptions and refills'),
                subtitle: tracked.count == 0
                    ? const Text('See what renews, runs out or charges you.')
                    : AdaptivePair(
                        primary: Text('${tracked.count} tracked, each month'),
                        secondary: MoneyLabel(
                          amount(_rounded(tracked.monthly)),
                        ),
                      ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => pushPage(context, const TrackersScreen()),
              ),
            ],
          ),
        ),
        const SizedBox(height: K.s6),
        const SectionTitle('Month by month'),
        const SizedBox(height: K.s3),
        ..._table(transactions, amount),
      ],
    );
  }

  /// Every month as text, so nothing depends on reading a chart.
  List<Widget> _table(
    List<LedgerTransaction> transactions,
    String Function(int) amount,
  ) {
    final shares = expenseShares(transactions);
    final names = expenseCategories(transactions);
    final months = {
      for (final t in transactions) DateTime(t.date.year, t.date.month),
    }.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final month in months)
        Builder(
          builder: (_) {
            final summary = summarize(transactions, month);
            final categories = <String, int>{};
            for (final t in transactions) {
              if (t.kind != TransactionKind.expense ||
                  t.date.year != month.year ||
                  t.date.month != month.month) {
                continue;
              }
              categories.update(
                names[t]!,
                (v) => v + (shares[t] ?? 0),
                ifAbsent: () => shares[t] ?? 0,
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: K.s2),
              child: KCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  title: Text(monthYear(month)),
                  subtitle: Align(
                    alignment: Alignment.centerLeft,
                    child: MoneyLabel(
                      'Net ${amount(summary.savedPaise)}',
                      style: K.label,
                    ),
                  ),
                  children: [
                    _ReportValue('Income', amount(summary.incomePaise)),
                    _ReportValue('Expenses', amount(summary.expensePaise)),
                    for (final e in categories.entries)
                      _ReportValue(
                        e.key.isEmpty ? 'Other' : e.key,
                        amount(e.value),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
    ];
  }

  static String? _change(CategoryStat c) {
    final change = c.amount - c.before;
    if (c.before <= 0) return 'Nothing the month before';
    if (change == 0) return 'Same as before';
    return '${planAmount(change.abs())} ${change > 0 ? 'more' : 'less'}';
  }

  /// Whole rupees for figures that are only typical.
  static int _rounded(int paise) => (paise / 100).round() * 100;

  static int _spendable(
    List<LedgerAccount> accounts,
    List<LedgerTransaction> transactions,
  ) => accounts
      .where((a) => a.icon == 'bank' || a.icon == 'cash')
      .fold<int>(0, (sum, a) => sum + accountBalance(a, transactions));
}
