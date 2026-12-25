part of 'home_screen.dart';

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

/// Opens Home with what people check first: what is in the bank, what is left
/// of it after the dues, and how this month is going.
class _BalanceHero extends ConsumerWidget {
  const _BalanceHero({
    required this.balance,
    required this.warning,
    required this.onAccounts,
    required this.onStatistics,
    required this.onDues,
  });

  /// Bank, wallet and cash accounts together, in paise.
  final int balance;
  final PaymentShortfall? warning;
  final VoidCallback onAccounts, onStatistics, onDues;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final month = summarize(app.transactions, app.month);
    final now = DateTime.now();
    final gap = app.showBalance ? app.openBalanceGap : null;
    final till = app.showBalance && gap == null
        ? app.moneyTillPayday(now)
        : null;
    final short = till?.short;
    final shown = warning;
    final today = DateUtils.dateOnly(now);
    final sameWarning =
        short != null &&
        shown != null &&
        short.account.id == shown.item.account &&
        DateUtils.isSameDay(
          short.day,
          shown.day.isBefore(today) ? today : shown.day,
        );
    final words = till == null
        ? null
        : paydayWords(till, accountShort: !sameWarning);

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
              const EyeButton(),
            ],
          ),
          if (gap != null)
            PressInk(
              borderRadius: BorderRadius.circular(K.rSm),
              onTap: () => pushPage(
                context,
                AccountDetailScreen(accountId: gap.id, workspaceId: 'me'),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: K.rowPad,
                    vertical: K.s2,
                  ),
                  child: Text(
                    "Check ${gap.icon == 'cash' && gap.name == 'Cash' ? 'cash' : gap.name} balance to see what's left",
                    style: K.title.copyWith(color: K.onTint),
                  ),
                ),
              ),
            ),
          if (words != null)
            Semantics(
              button: true,
              hint: 'Opens Dues',
              child: PressInk(
                borderRadius: BorderRadius.circular(K.rSm),
                onTap: onDues,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: K.rowPad,
                    vertical: K.s2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        words.title,
                        style: K.title.copyWith(color: K.onTint),
                      ),
                      Text(words.note, style: K.headerNote),
                    ],
                  ),
                ),
              ),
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
                        kindIcon(TransactionKind.income),
                        month.incomePaise,
                      ),
                      flow(
                        'Spent',
                        kindIcon(TransactionKind.expense),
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
