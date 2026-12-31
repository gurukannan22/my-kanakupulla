part of 'debts_screen.dart';

/// One debt: who, how much is left, when it is due and what to do next.
class _DebtTile extends StatelessWidget {
  const _DebtTile(this.debt, {required this.showBalance, this.onRepay});
  final Debt debt;
  final bool showBalance;
  final VoidCallback? onRepay;

  @override
  Widget build(BuildContext context) {
    String shown(int paise) => showBalance ? money(paise) : K.masked;
    final today = DateTime.now();
    final due = debtDue(debt, today);
    final interest = debt.interestDue(today);
    final active = debt.status == DebtStatus.active;
    final when = due?.text ?? 'On ${fullDate(debt.closedDate ?? debt.date)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: K.s2),
      // The fill moves with the card. An Ink would be painted by the page and
      // stay behind once the card has risen into place.
      child: Material(
        color: K.soft,
        borderRadius: BorderRadius.circular(K.rSm),
        clipBehavior: Clip.antiAlias,
        child: PressInk(
          onTap: () => pushPage(context, DebtRecordsPage(debtId: debt.id)),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              14,
              14,
              14,
              onRepay == null ? 14 : K.s1,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    PersonCircle(debt.person, size: 44),
                    const SizedBox(width: 14),
                    Expanded(
                      child: AdaptivePair(
                        primary: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(debt.sentence, style: K.label),
                            MoneyLabel(switch (debt.status) {
                              DebtStatus.active => shown(debt.owedOn(today)),
                              DebtStatus.repaid => 'Repaid',
                              DebtStatus.forgiven => 'Forgiven',
                            }, style: K.h3),
                            if (debt.rateLabel case final rate?)
                              Text(
                                interest > 0
                                    ? '${shown(interest)} interest · $rate'
                                    : 'Interest $rate',
                                style: K.small,
                              ),
                            if (debt.note.isNotEmpty)
                              Text(debt.note, style: K.small),
                          ],
                        ),
                        secondary: Text(
                          when,
                          style: K.small.copyWith(
                            color: due?.overdue ?? false
                                ? K.destructive
                                : K.muted,
                            fontWeight: due?.overdue ?? false
                                ? FontWeight.w600
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (active) ...[
                  const SizedBox(height: K.s3),
                  KProgress(
                    debt.repaidPaise / debt.amountPaise,
                    track: K.canvas,
                    label: 'Repaid',
                  ),
                ],
                if (active || onRepay != null)
                  AdaptivePair(
                    primary: Padding(
                      padding: const EdgeInsets.symmetric(vertical: K.s2),
                      child: Text(
                        'Repaid ${shown(debt.repaidPaise)} of ${shown(debt.amountPaise)}',
                        style: K.small,
                      ),
                    ),
                    secondary: onRepay == null
                        ? const SizedBox.shrink()
                        : TextButton(
                            style: AdaptivePair.buttonStyle(context),
                            onPressed: onRepay,
                            child: const Text('Record repayment'),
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
