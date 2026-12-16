part of 'home_screen.dart';

class _BudgetLine extends StatelessWidget {
  const _BudgetLine({
    required this.title,
    required this.spent,
    required this.limit,
    required this.hidden,
  });
  final String title;
  final int spent, limit;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final ratio = limit <= 0 ? 0.0 : spent / limit;
    final over = limit > 0 && spent > limit;
    final pct = (ratio * 100).round();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdaptivePair(
            primary: Text(title, style: K.bodyStrong),
            secondary: Text(
              hidden ? 'Amounts hidden' : '${money(spent)} of ${money(limit)}',
              style: K.label,
            ),
          ),
          const SizedBox(height: 8),
          KProgress(
            ratio.clamp(0, 1).toDouble(),
            fill: over ? K.destructive : K.positive,
          ),
          if (!hidden && limit > 0) ...[
            const SizedBox(height: 4),
            Text(
              over
                  ? 'Over by ${money(spent - limit)}'
                  : '$pct% used · ${money(limit - spent)} left',
              style: K.small.copyWith(
                color: over ? K.destructive : K.muted,
                fontWeight: over ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
