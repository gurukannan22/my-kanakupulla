part of 'reports_screen.dart';

class _ReportValue extends StatelessWidget {
  const _ReportValue(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: AdaptivePair(
      primary: Text(label, style: K.bodyStrong),
      secondary: MoneyLabel(value),
    ),
  );
}
