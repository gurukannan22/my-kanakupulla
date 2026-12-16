part of 'account_detail_screen.dart';

class _CreditUsage extends StatelessWidget {
  const _CreditUsage({required this.owed, required this.limit});

  final int owed, limit;

  @override
  Widget build(BuildContext context) {
    final usage = owed / limit;
    final percent = '${(usage * 100).toStringAsFixed(1)}%';
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Credit limit usage', style: K.h3),
          const SizedBox(height: 6),
          Text(
            '${money(owed, showPaise: true)} used of ${money(limit, showPaise: true)}',
            style: K.body,
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: usage.clamp(0.0, 1.0),
            minHeight: 10,
            borderRadius: BorderRadius.circular(K.rSm),
            backgroundColor: K.sage.bg,
            color: owed > limit ? K.destructive : K.navActive,
            semanticsLabel: 'Credit limit used',
            semanticsValue: percent,
          ),
          const SizedBox(height: 6),
          Text(
            owed > limit ? '$percent used · Over limit' : '$percent used',
            style: K.label,
          ),
        ],
      ),
    );
  }
}
