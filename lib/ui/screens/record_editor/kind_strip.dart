part of 'record_editor.dart';

/// Income / Expense / Transfer, showing which kind this record is.
class _KindStrip extends StatelessWidget {
  const _KindStrip({required this.selected});
  final TransactionKind selected;

  @override
  Widget build(BuildContext context) {
    const kinds = [
      (TransactionKind.income, 'Income'),
      (TransactionKind.expense, 'Expense'),
      (TransactionKind.transfer, 'Transfer'),
    ];
    return Semantics(
      label: 'Record type',
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: K.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            for (final (kind, label) in kinds)
              Expanded(
                child: Container(
                  alignment: Alignment.center,
                  color: kind == selected ? K.transfer : Colors.transparent,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.bodyStrong.copyWith(
                      color: kind == selected ? Colors.white : K.text,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
