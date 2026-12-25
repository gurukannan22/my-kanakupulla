part of 'home_screen.dart';

class _HomeInvestments extends ConsumerWidget {
  const _HomeInvestments();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final total = app.investmentTotalFor(app.workspace);
    void open() =>
        pushPage(context, const ReportsScreen(tab: StatTab.investments));

    return _SectionHeader(
      'Investments',
      summary: 'Worth ${app.showBalance ? money(total) : K.masked}',
      action: 'See all',
      tooltip: 'See all investments',
      onTitleTap: open,
      onAction: open,
    );
  }
}
