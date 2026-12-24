part of 'home_screen.dart';

/// Shows or hides every amount in the app, from the coloured header.
class _EyeButton extends ConsumerWidget {
  const _EyeButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    return IconButton(
      tooltip: app.showBalance ? 'Hide balances' : 'Show balances',
      color: K.onTint,
      onPressed: () {
        HapticFeedback.selectionClick();
        app.toggleBalance();
      },
      icon: SnappySwitcher(
        child: Icon(
          app.showBalance
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          key: ValueKey(app.showBalance),
        ),
      ),
    );
  }
}

class _HeroMoney extends ConsumerWidget {
  const _HeroMoney(this.paise, {this.style});
  final int paise;
  final TextStyle? style;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final look = style ?? K.heroAmount;
    return SnappySwitcher(
      alignment: Alignment.centerLeft,
      child: app.showBalance
          ? AnimatedMoney(key: const ValueKey(true), paise, style: look)
          : Text(K.masked, key: const ValueKey(false), style: look),
    );
  }
}

/// Opens Home with the two things people check first: what is in the bank and
/// how this month is going.
class _BalanceHero extends ConsumerWidget {
  const _BalanceHero({
    required this.balance,
    required this.onAccounts,
    required this.onStatistics,
  });

  /// Bank, wallet and cash accounts together, in paise.
  final int balance;
  final VoidCallback onAccounts, onStatistics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final month = summarize(app.transactions, app.month);

    Widget flow(String label, IconData icon, int paise) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: K.headerNote),
            const SizedBox(width: K.s1),
            Icon(icon, size: 16, color: K.onTintMuted),
          ],
        ),
        const SizedBox(height: 1),
        _HeroMoney(paise, style: K.h2.copyWith(color: K.onTint)),
      ],
    );

    return HeaderBlock(
      padding: const EdgeInsets.fromLTRB(K.pad, 0, K.s2, K.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: PressInk(
                  borderRadius: BorderRadius.circular(K.rSm),
                  onTap: onAccounts,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(K.rowPad, K.s2, 0, K.s2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Bank and cash', style: K.headerNote),
                        _HeroMoney(balance),
                      ],
                    ),
                  ),
                ),
              ),
              const _EyeButton(),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              hint: 'Opens Statistics',
              child: PressInk(
                borderRadius: BorderRadius.circular(K.rSm),
                onTap: onStatistics,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: K.rowPad,
                    vertical: K.s1,
                  ),
                  child: Wrap(
                    spacing: K.s8,
                    runSpacing: K.s2,
                    children: [
                      flow(
                        'Income',
                        Icons.north_west_rounded,
                        month.incomePaise,
                      ),
                      flow(
                        'Spent',
                        Icons.south_east_rounded,
                        month.expensePaise,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
