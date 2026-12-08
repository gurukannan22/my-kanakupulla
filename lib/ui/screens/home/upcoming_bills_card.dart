part of 'home_screen.dart';

class _UpcomingBillsCard extends ConsumerWidget {
  const _UpcomingBillsCard({required this.onHide});
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final upcoming =
        app.items
            .where(
              (i) =>
                  i.type == PlanType.bill &&
                  !i.done &&
                  i.date != null &&
                  !app.planPastMaturity(i),
            )
            .toList()
          ..sort((a, b) => a.date!.compareTo(b.date!));
    if (upcoming.isEmpty) return const SizedBox.shrink();
    final today = DateUtils.dateOnly(DateTime.now());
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
            if (i > 0) Divider(height: 1, indent: 64, color: K.divider),
            Builder(
              builder: (context) {
                final due = DateUtils.dateOnly(b.date!);
                final isOverdue = due.isBefore(today);
                final isDueToday = due == today;
                final dueLabel = isOverdue
                    ? 'Overdue · ${dayMonth(due)}'
                    : isDueToday
                    ? 'Due today'
                    : dayMonth(due);
                final account = b.account.isNotEmpty
                    ? app.accounts.where((a) => a.id == b.account).firstOrNull
                    : null;
                return InkWell(
                  onTap: open,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        if (account != null)
                          AccountBadge(account, size: 38, radius: 10)
                        else
                          IconSquare(
                            b.isTransfer
                                ? Icons.swap_horiz_rounded
                                : Icons.event_repeat_rounded,
                            tone: b.isTransfer ? K.blue : K.notice,
                            size: 38,
                            radius: 10,
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                b.title,
                                style: K.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                b.isTransfer
                                    ? 'Scheduled transfer'
                                    : b.note.isEmpty
                                    ? 'Scheduled bill'
                                    : b.note,
                                style: K.small,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              MoneyLabel(
                                !app.showBalance
                                    ? '₹ ••••'
                                    : b.payment.variableAmount
                                    ? (b.amount > 0
                                          ? 'Est. ${money(b.amount)}'
                                          : 'Amount due')
                                    : '-${money(b.amount)}',
                                style: K.amount.copyWith(
                                  color: b.isTransfer
                                      ? K.transfer
                                      : K.destructive,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                dueLabel,
                                style: K.small.copyWith(
                                  color: isOverdue
                                      ? K.destructive
                                      : isDueToday
                                      ? K.green
                                      : K.muted,
                                  fontWeight: isOverdue || isDueToday
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                                textAlign: TextAlign.end,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
