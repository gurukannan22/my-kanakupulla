part of 'home_screen.dart';

final _catalogBankSlugs = {
  for (final banks in indianBanks.values) ...banks.map(bankSlug),
};

class _WalletAccountsGrid extends StatelessWidget {
  const _WalletAccountsGrid();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.activeAccounts
        .where((a) => !app.isMatured(a))
        .toList();
    final transactions = app.transactions;
    final workspaceId = app.workspace;
    String? bankFor(LedgerAccount account) {
      for (final name in [
        account.bankDetails?.bankName,
        account.cardDetails?.providerBank,
      ]) {
        if (name != null && name.trim().isNotEmpty) return name.trim();
      }
      return _catalogBankSlugs.contains(bankSlug(account.name))
          ? account.name
          : null;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        // Reference grid: three columns, 5dp gutters, tiles ~2.8:1.
        const gap = 5.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = scale > 1.6 ? 2 : 3;
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final tileHeight =
            (tileWidth * .36).clamp(38.0, 56.0) * scale.clamp(1.0, 1.6);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (i, account) in accounts.indexed)
              _AccountTile(
                width: tileWidth,
                height: tileHeight,
                label: account.name,
                bank: bankFor(account),
                icon: accountIcon(account.icon),
                color: accountTileColor(account, i),
                balance: app.showBalance
                    ? money(accountBalance(account, transactions))
                    : '₹ ••••',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => AccountDetailScreen(
                      accountId: account.id,
                      workspaceId: workspaceId,
                    ),
                  ),
                ),
              ),
            _AccountTile(
              width: tileWidth,
              height: tileHeight,
              label: 'Add account',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const AddAccountScreen(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
