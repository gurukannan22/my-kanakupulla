part of 'month_plan_screen.dart';

/// The month's plan at the top of Budgets.
class MonthPlanBlock extends ConsumerStatefulWidget {
  const MonthPlanBlock({super.key, required this.month});
  final DateTime month;

  @override
  ConsumerState<MonthPlanBlock> createState() => _MonthPlanBlockState();
}

class _MonthPlanBlockState extends ConsumerState<MonthPlanBlock> {
  final _plan = _PlanReader();

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final view = _plan.read(app, widget.month);
    if (view == null) return const SizedBox.shrink();
    final shown = app.showBalance;
    final totals = view.totals, left = view.left;
    final empty = totals.moneyIn == 0 && _planned(totals) == 0;
    void open() =>
        pushPage<void>(context, MonthPlanScreen(month: widget.month));
    final inset = EdgeInsets.symmetric(horizontal: RowInset.of(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          _planTitle(view.month, DateTime.now()),
          action: 'Open',
          onAction: open,
        ),
        if (empty)
          Padding(
            padding: inset,
            child: Text(
              view.past
                  ? 'Nothing was recorded in this month.'
                  : 'See what comes in, what you have to pay and what is left.',
              style: K.small,
            ),
          )
        else ...[
          Padding(
            padding: inset,
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: !shown
                        ? K.masked
                        : left < 0
                        ? '${money(-left)} short'
                        : '${money(left)} left',
                    style: K.h2,
                  ),
                  TextSpan(
                    text: !shown
                        ? ' left'
                        : ' from ${money(totals.moneyIn)} '
                              '${view.past ? 'that came in' : 'coming in'}',
                    style: K.small,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: K.s3),
          if (shown) ...[_PlanBar(totals), const SizedBox(height: K.s3)],
          _PlanKey(totals, shown: shown),
        ],
        const SizedBox(height: K.s4),
        const SegmentGap(),
        const SizedBox(height: K.s2),
      ],
    );
  }
}
