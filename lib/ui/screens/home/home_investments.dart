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
    final transactions = recordsToday(app.transactions);
    Widget row(int index, LedgerAccount account) => MenuRow(
      icon: ledgerAccountIcon(account),
      leading: AccountBadge(
        account,
        size: 42,
        radius: K.s3,
        color: accountTileColor(account, index),
      ),
      title: account.name,
      subtitle:
          account.investmentProduct?.label ??
          account.termDepositType?.label ??
          account.goldInvestmentType?.label,
      value: MoneyLabel(
        app.showBalance
            ? money(accountBalance(account, transactions))
            : K.masked,
      ),
      onTap: () => pushPage(
        context,
        AccountDetailScreen(accountId: account.id, workspaceId: workspaceId),
      ),
    );

    final gold = accounts.where((entry) => entry.$2.isGoldInvestment);
    final total = accounts.fold<int>(
      0,
      (sum, entry) => sum + accountBalance(entry.$2, transactions),
    );
    return MenuGroup(
      title: 'Investments',
      header: _SectionHeader(
        'Investments',
        summary:
            'Worth ${app.showBalance ? money(total) : K.masked} · ${accounts.length} ${accounts.length == 1 ? 'holding' : 'holdings'}',
        action: 'Growth',
        tooltip: 'See how your investments grow',
        onAction: () =>
            pushPage(context, const ReportsScreen(tab: StatTab.investments)),
      ),
      children: [
        for (final (index, account) in accounts)
          if (!account.isGoldInvestment) row(index, account),
        if (gold.isNotEmpty)
          Container(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.fromLTRB(K.rowPad, K.s2, K.rowPad, 0),
            child: Text('Gold', style: K.label),
          ),
        for (final (index, account) in gold) row(index, account),
      ],
    );
  }
}
