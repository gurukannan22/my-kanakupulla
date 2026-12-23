part of 'debt_records_page.dart';

class _DebtRecordRow extends ConsumerWidget {
  const _DebtRecordRow({
    required this.record,
    required this.signed,
    required this.note,
    required this.showBalance,
    required this.onTap,
  });
  final LedgerTransaction record;
  final int signed;
  final String note;
  final bool showBalance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = categoryTone(record.category);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stackAmount = MediaQuery.sizeOf(context).width < 310 * textScale;
    final amount = MoneyLabel(
      showBalance ? money(signed, showPaise: true, signed: true) : K.masked,
      style: K.bodyStrong.copyWith(
        color: signed >= 0 ? K.positive : K.destructive,
      ),
    );
    final date = Text(dayMonth(record.date), style: K.small);
    return PressInk(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: K.pad, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: tone.bg,
                    child: Icon(
                      categoryIcon(record.category),
                      color: tone.fg,
                      size: 22,
                    ),
                  ),
                  if (record.status == RecordStatus.verified)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        decoration: BoxDecoration(
                          color: K.positive,
                          shape: BoxShape.circle,
                          border: Border.all(color: K.canvas, width: 2),
                        ),
                        padding: const EdgeInsets.all(1),
                        child: Icon(Icons.check, size: 11, color: K.canvas),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(record.category, style: K.title),
                  AccountCaption(
                    accounts: accountsOnRecord(
                      ref
                          .watch(bookStateProvider)
                          .controller
                          .ledger
                          .accountsFor(record.workspaceId),
                      record,
                    ),
                    caption: Text(record.accountLabel, style: K.body),
                  ),
                  Text(
                    note,
                    style: K.small.copyWith(fontStyle: FontStyle.italic),
                  ),
                  if (stackAmount) ...[const SizedBox(height: 4), amount, date],
                ],
              ),
            ),
            if (!stackAmount) ...[
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [amount, date],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
