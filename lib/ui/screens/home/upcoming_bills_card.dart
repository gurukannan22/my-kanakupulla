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
                    CircleAvatar(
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
                            b.isTransfer
                                ? 'Scheduled transfer'
                                : b.note.isEmpty
                                ? 'Scheduled bill'
                                : b.note,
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
                            !app.showBalance
                                ? '₹ ••••'
                                : b.payment.variableAmount
                                ? (b.amount > 0
                                      ? 'Est. ${money(b.amount)}'
                                      : 'Amount due')
                                : '-${money(b.amount)}',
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
