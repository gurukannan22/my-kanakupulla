part of 'debts_screen.dart';

class _DebtList extends StatelessWidget {
  const _DebtList({
    required this.debts,
    required this.emptyTitle,
    required this.emptyBody,
    required this.onRepay,
    required this.onForgive,
    required this.onDelete,
    required this.showBalance,
  });
  final List<Debt> debts;
  final String emptyTitle, emptyBody;
  final ValueChanged<Debt>? onRepay, onForgive;
  final ValueChanged<Debt> onDelete;
  final bool showBalance;

  @override
  Widget build(BuildContext context) {
    if (debts.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 168,
                  height: 168,
                  decoration: BoxDecoration(
                    color: K.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.volunteer_activism,
                    size: 76,
                    color: K.button,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(emptyTitle, style: K.h2, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(emptyBody, style: K.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(K.pad, 14, K.pad, 104),
      itemCount: debts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final d = debts[i];
        final header = d.kind == DebtKind.lent
            ? '${d.person.toUpperCase()} OWES ME'
            : 'I OWE ${d.person.toUpperCase()}';
        final statusLabel = switch (d.status) {
          DebtStatus.active => showBalance ? money(d.remainingPaise) : '₹ ••••',
          DebtStatus.repaid => 'Repaid',
          DebtStatus.forgiven => 'Forgiven',
        };
        final displayDate = d.closedDate ?? d.date;
        return KCard(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DebtRecordsPage(debtId: d.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(header, style: K.eyebrow),
              const SizedBox(height: 8),
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: K.soft,
                    child: Icon(Icons.person_outline, color: K.muted),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AdaptivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.person, style: K.title),
                          Text(
                            d.note.isEmpty
                                ? (d.kind == DebtKind.lent
                                      ? 'Lent'
                                      : 'Borrowed')
                                : d.note,
                            style: K.body,
                          ),
                          if (d.dueDate != null && !d.isClosed)
                            Text(
                              'Due ${d.dueDate!.day}/${d.dueDate!.month}/${d.dueDate!.year}',
                              style: K.small.copyWith(
                                color: d.dueDate!.isBefore(DateTime.now())
                                    ? K.destructive
                                    : K.muted,
                              ),
                            ),
                        ],
                      ),
                      secondary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MoneyLabel(
                            statusLabel,
                            style: K.amount.copyWith(
                              color: d.status == DebtStatus.active
                                  ? (d.kind == DebtKind.lent
                                        ? K.positive
                                        : K.destructive)
                                  : K.muted,
                            ),
                          ),
                          Text(
                            '${displayDate.day}/${displayDate.month}/${displayDate.year}',
                            style: K.small,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (d.status == DebtStatus.active && d.repaidPaise > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (d.repaidPaise / d.amountPaise).clamp(0.0, 1.0),
                  backgroundColor: K.soft,
                  color: K.green,
                ),
                const SizedBox(height: 4),
                Text(
                  'Repaid ${showBalance ? money(d.repaidPaise) : '₹ ••••'} of ${showBalance ? money(d.amountPaise) : '₹ ••••'}',
                  style: K.small,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                children: [
                  if (onRepay != null)
                    TextButton(
                      onPressed: () => onRepay!(d),
                      child: const Text('Record repayment'),
                    ),
                  if (onForgive != null)
                    TextButton(
                      onPressed: () => onForgive!(d),
                      child: const Text('Forgive'),
                    ),
                  TextButton(
                    onPressed: () => onDelete(d),
                    child: Text(
                      'Delete debt',
                      style: TextStyle(color: K.destructive),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
