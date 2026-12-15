part of 'home_screen.dart';

bool _isCreditCardAccount(LedgerAccount a) =>
    a.kind == AccountKind.liability &&
    (a.icon == 'card' || a.cardDetails != null);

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
          return !app.isInvestmentHolding(account) &&
              !_isCreditCardAccount(account);
        })
        .toList();
    return _AccountTileGrid(accounts: accounts, showAddAccount: true);
  }
}

class _CreditCardsGrid extends ConsumerWidget {
  const _CreditCardsGrid();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final cards = app.activeAccounts
        .where((a) => !app.isMatured(a))
        .indexed
        .where((entry) {
          final (_, account) = entry;
          return !app.isInvestmentHolding(account) &&
              _isCreditCardAccount(account);
        })
        .toList();
    if (cards.isEmpty) return const SizedBox.shrink();
    return _AccountTileGrid(accounts: cards, showAddAccount: false);
  }
}

class _AccountTileGrid extends ConsumerWidget {
  const _AccountTileGrid({
    required this.accounts,
    required this.showAddAccount,
  });

  final List<(int, LedgerAccount)> accounts;
  final bool showAddAccount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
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
              _buildTile(
                context: context,
                index: i,
                account: account,
                width: tileWidth,
                height: tileHeight,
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
            if (showAddAccount)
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

  Widget _buildTile({
    required BuildContext context,
    required int index,
    required LedgerAccount account,
    required double width,
    required double height,
    required Color color,
    required String balance,
    required VoidCallback onTap,
  }) {
    final bank = bankNameForAccount(account);
    final coBrand = account.cardDetails?.coBrand?.trim();
    final hasCoBrand = coBrand != null && coBrand.isNotEmpty;
    final iconKey =
        (account.kind == AccountKind.liability || account.cardDetails != null) &&
                account.icon == 'bank'
            ? 'card'
            : account.icon;
    final icon = accountIcon(iconKey);
    final tag = cardTileTag(account.cardDetails);
    return _AccountTile(
      width: width,
      height: height,
      label: account.name,
      badge: hasCoBrand
          ? _TileLogoFrame(child: CoBrandLogo(coBrand, size: 24, radius: 6))
          : bank != null
          ? _TileLogoFrame(child: BankLogo(bank, size: 24, radius: 6))
          : _TileIconBadge(icon),
      typeMark: (bank != null || hasCoBrand) && tag == null ? icon : null,
      typeTag: tag,
      color: color,
      balance: balance,
      onTap: onTap,
    );
  }
}

class _TileLogoFrame extends StatelessWidget {
  const _TileLogoFrame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: Colors.white.withValues(alpha: .28), width: 1),
    ),
    child: ClipRRect(borderRadius: BorderRadius.circular(6), child: child),
  );
}

class _TileIconBadge extends StatelessWidget {
  const _TileIconBadge(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .20),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: Colors.white.withValues(alpha: .16), width: 1),
    ),
    child: Icon(icon, color: Colors.white, size: 15),
  );
}
