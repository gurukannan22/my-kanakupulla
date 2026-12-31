part of 'home_screen.dart';

class _UpcomingBillsCard extends ConsumerWidget {
  const _UpcomingBillsCard({required this.warnings});
  final List<PaymentShortfall> warnings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    return _DashCard(
      title: homeSectionTitles['Upcoming planned payments']!,
      onMore: () {
        HapticFeedback.selectionClick();
        pushPage(context, const DuesScreen());
      },
      padChild: false,
      child: Column(
        children: [
          ShortfallSummary(warnings),
          for (final due in comingDues(app)) DueRow(due),
        ],
      ),
    );
  }
}
