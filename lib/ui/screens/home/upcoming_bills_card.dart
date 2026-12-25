part of 'home_screen.dart';

class _UpcomingBillsCard extends ConsumerWidget {
  const _UpcomingBillsCard({required this.warning});
  final PaymentShortfall? warning;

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
          if (warning case final shown?)
            Padding(
              padding: const EdgeInsets.only(bottom: K.s2),
              child: PaymentShortfallCard(shown),
            ),
          for (final due in comingDues(app)) DueRow(due),
        ],
      ),
    );
  }
}
