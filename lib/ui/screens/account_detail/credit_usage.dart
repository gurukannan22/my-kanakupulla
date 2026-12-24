part of 'account_detail_screen.dart';

class _CreditUsage extends StatelessWidget {
  const _CreditUsage({required this.owed, required this.limit});

  final int owed, limit;

  @override
  Widget build(BuildContext context) {
    final usage = owed / limit;
    final percent = '${(usage * 100).toStringAsFixed(1)}%';
    return Padding(
      padding: const EdgeInsets.only(bottom: K.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionTitle(
            'Credit limit usage',
            note: owed > limit ? '$percent used · Over limit' : '$percent used',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: KProgress(
              usage.clamp(0.0, 1.0),
              fill: owed > limit ? K.destructive : null,
              label: 'Credit limit used',
              valueLabel: percent,
            ),
          ),
        ],
      ),
    );
  }
}
