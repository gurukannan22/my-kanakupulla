part of 'debt_records_page.dart';

/// One record of a debt: which way the money went, when and through where.
class _DebtRecordRow extends StatelessWidget {
  const _DebtRecordRow({
    required this.record,
    required this.signed,
    required this.debt,
    required this.showBalance,
    required this.onTap,
  });
  final LedgerTransaction record;
  final int signed;
  final Debt debt;
  final bool showBalance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final repaid = (signed >= 0) == (debt.kind == DebtKind.lent);
    final word = record.id.startsWith('debt-interest-')
        ? 'Interest'
        : repaid
        ? 'Repayment'
        : debt.kind == DebtKind.lent
        ? 'Lent'
        : 'Borrowed';
    return MenuRow(
      icon: categoryIcon(record.category),
      leading: CategoryCircle(record.category, size: 42),
      title: signed >= 0 ? '${debt.person} → Me' : 'Me → ${debt.person}',
      subtitle: [
        word,
        dayMonth(record.date),
        if (record.accountLabel.isNotEmpty) record.accountLabel,
      ].join(' · '),
      value: MoneyLabel(
        showBalance ? money(signed, showPaise: true, signed: true) : K.masked,
        style: K.amount.copyWith(
          color: signed >= 0 ? K.positive : K.destructive,
        ),
      ),
      onTap: onTap,
    );
  }
}
