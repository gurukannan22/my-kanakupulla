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
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 330 * textScale;
    final secondaryStyle = K.small.copyWith(color: K.muted);

    void open() {
      HapticFeedback.selectionClick();
      pushPage(context, const PlannerScreen(PlanType.bill));
    }

    return _DashCard(
      title: homeCardTitles['Upcoming planned payments']!,
      onHide: onHide,
      onMore: open,
      padChild: false,
      child: Column(
        children: [
          if (app.paymentShortfalls().firstOrNull case final warning?)
            Padding(
              padding: const EdgeInsets.all(12),
              child: PaymentShortfallCard(warning),
            ),
          for (final (i, b) in upcoming.take(4).indexed) ...[
            if (i > 0) Divider(height: 1, indent: 70, color: K.divider),
            Builder(
              builder: (context) {
                final due = DateUtils.dateOnly(b.date!);
                final isOverdue = due.isBefore(today);
                final isDueToday = due == today;
                final formattedDate = planDateLabel(due, now: today);
                final dueLabel = isOverdue
                    ? 'Overdue · $formattedDate'
                    : isDueToday
                    ? 'Due today'
                    : 'Due $formattedDate';

                final sourceAccount = b.account.isNotEmpty
                    ? app.accounts.where((a) => a.id == b.account).firstOrNull
                    : null;
                final destinationAccount = b.destinationAccount.isNotEmpty
                    ? app.accounts
                          .where((a) => a.id == b.destinationAccount)
                          .firstOrNull
                    : null;
                final badgeAccount = destinationAccount ?? sourceAccount;

                final accountLine = b.isTransfer
                    ? (sourceAccount != null && destinationAccount != null
                          ? (destinationAccount.name == b.title
                                ? 'From ${sourceAccount.name}'
                                : '${sourceAccount.name} → ${destinationAccount.name}')
                          : destinationAccount != null &&
                                destinationAccount.name != b.title
                          ? 'To ${destinationAccount.name}'
                          : sourceAccount != null &&
                                sourceAccount.name != b.title
                          ? 'From ${sourceAccount.name}'
                          : null)
                    : (sourceAccount != null && sourceAccount.name != b.title
                          ? sourceAccount.name
                          : null);

                final cadence = b.payment.everyDays > 0
                    ? 'Every ${b.payment.everyDays} days'
                    : (b.interval > 0 && b.payment.preset != PaymentPreset.fd
                          ? (b.interval == 1
                                ? 'Monthly'
                                : 'Every ${b.interval} months')
                          : null);

                final metaParts = [
                  ?accountLine,
                  ?cadence,
                  if (!b.isTransfer && b.note.isNotEmpty) b.note,
                ];
                final subtitle = metaParts.isNotEmpty
                    ? metaParts.join(' · ')
                    : (b.isTransfer ? 'Scheduled transfer' : 'Scheduled bill');

                final amountText = !app.showBalance
                    ? '₹ ••••'
                    : b.payment.variableAmount
                    ? (b.amount > 0
                          ? 'Est. ${planAmount(b.amount)}'
                          : 'Amount to confirm')
                    : planAmount(b.amount);

                final right = Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: stack
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.end,
                  children: [
                    MoneyLabel(
                      amountText,
                      style: K.bodyStrong.copyWith(
                        fontSize: 16,
                        color: !app.showBalance
                            ? K.muted
                            : (b.isTransfer ? K.transfer : K.text),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dueLabel,
                      textAlign: stack ? TextAlign.start : TextAlign.end,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: secondaryStyle.copyWith(
                        color: isOverdue
                            ? K.destructive
                            : isDueToday
                            ? K.badgeAmber.fg
                            : K.muted,
                        fontWeight: isOverdue || isDueToday
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                );

                return RepaintBoundary(
                  child: InkWell(
                    onTap: open,
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 68),
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (badgeAccount != null)
                            AccountBadge(
                              badgeAccount,
                              size: 40,
                              radius: 10,
                              preset: b.payment.preset,
                            )
                          else
                            IconSquare(
                              b.isTransfer
                                  ? Icons.swap_horiz_rounded
                                  : Icons.event_repeat_rounded,
                              tone: b.isTransfer ? K.blue : K.notice,
                              size: 40,
                              radius: 10,
                            ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  b.title,
                                  style: K.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitle,
                                  style: secondaryStyle,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (stack) ...[
                                  const SizedBox(height: 6),
                                  right,
                                ],
                              ],
                            ),
                          ),
                          if (!stack) ...[
                            const SizedBox(width: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 150),
                              child: right,
                            ),
                          ],
                        ],
                      ),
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
