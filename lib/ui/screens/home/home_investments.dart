part of 'home_screen.dart';

class _HomeInvestments extends ConsumerWidget {
  const _HomeInvestments();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = app.activeAccounts
        .where((a) => !app.isMatured(a))
        .indexed
        .where((entry) => app.isInvestmentHolding(entry.$2))
        .toList();
    if (accounts.isEmpty) return const SizedBox.shrink();

    final workspaceId = app.workspace;
    final transactions = app.transactions;
    Widget row(int index, LedgerAccount account) => MenuRow(
      icon: accountIcon(account.icon),
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          AccountBadge(
            account,
            size: 34,
            radius: 10,
            color: accountTileColor(account, index),
          ),
          Positioned(
            right: -5,
            bottom: -4,
            child: CircleAvatar(
              radius: 9,
              backgroundColor: K.surface,
              child: Icon(
                accountIcon(account.icon),
                size: 14,
                color: account.isGoldInvestment ? K.badgeAmber.fg : K.text,
              ),
            ),
          ),
        ],
      ),
      title: account.name,
      subtitle:
          account.termDepositType?.label ?? account.goldInvestmentType?.label,
      value: MoneyLabel(
        app.showBalance
            ? money(accountBalance(account, transactions))
            : '₹ ••••',
      ),
      onTap: () => pushPage(
        context,
        AccountDetailScreen(accountId: account.id, workspaceId: workspaceId),
      ),
    );

    final gold = accounts.where((entry) => entry.$2.isGoldInvestment);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: MenuGroup(
        title: 'Investments',
        borderColor: K.border,
        children: [
          for (final (index, account) in accounts)
            if (!account.isGoldInvestment) row(index, account),
          if (gold.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text('Gold', style: K.label),
            ),
          for (final (index, account) in gold) row(index, account),
        ],
      ),
    );
  }
}
