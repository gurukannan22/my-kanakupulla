part of 'home_screen.dart';

class _WalletAccountsGrid extends ConsumerWidget {
  const _WalletAccountsGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = app.activeAccounts
        .where((a) => !app.isMatured(a))
        .indexed
        .where((entry) {
          final (_, account) = entry;
          return !app.isInvestmentHolding(account);
        });
    final transactions = app.transactions;
    final workspaceId = app.workspace;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = (scale > 1.6 || constraints.maxWidth < 260) ? 1 : 2;
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final baseHeight = columns == 1
            ? 66.0
            : (tileWidth * .44).clamp(68.0, 84.0);
        final tileHeight = baseHeight * scale.clamp(1.0, 1.6);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, account) in accounts)
              _AccountTile(
                width: tileWidth,
                height: tileHeight,
                label: account.name,
                typeMark: switch (account.icon) {
                  'card' => Icons.credit_card,
                  'bank' => Icons.account_balance_outlined,
                  _ => null,
                },
                badge: switch (bankNameForAccount(account)) {
                  final bank? => BankLogo(bank, size: 22),
                  null when account.icon == 'cash' => const _CashBadge(),
                  null => null,
                },
                icon: accountIcon(account.icon),
                color: homeAccountTileColor(account, i),
                balance: app.showBalance
                    ? money(accountBalance(account, transactions))
                    : '₹ ••••',
                onTap: () => pushPage(
                  context,
                  AccountDetailScreen(
                    accountId: account.id,
                    workspaceId: workspaceId,
                  ),
                ),
              ),
            _AccountTile(
              width: tileWidth,
              height: tileHeight,
              label: 'Add account',
              onTap: () => pushPage(context, const AddAccountScreen()),
            ),
          ],
        );
      },
    );
  }
}

class _CashBadge extends StatelessWidget {
  const _CashBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .22),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const SizedBox.square(
      dimension: 22,
      child: Icon(Icons.currency_rupee_rounded, color: Colors.white, size: 15),
    ),
  );
}
