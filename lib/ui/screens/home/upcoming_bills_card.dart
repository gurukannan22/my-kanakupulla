part of 'home_screen.dart';

class _UpcomingBillsCard extends ConsumerWidget {
  const _UpcomingBillsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    return _DashCard(
      title: homeSectionTitles['Upcoming planned payments']!,
      onMore: () {
        HapticFeedback.selectionClick();
        pushPage(context, const PlannerScreen(PlanType.bill));
      },
      padChild: false,
      child: Column(
        children: [
          if (app.paymentShortfalls().firstOrNull case final warning?)
            Padding(
              padding: const EdgeInsets.only(bottom: K.s2),
              child: PaymentShortfallCard(warning),
            ),
          for (final b in upcomingBills(app).take(4)) UpcomingBill(b),
        ],
      ),
    );
  }
}
