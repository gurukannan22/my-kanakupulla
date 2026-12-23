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
              !_isCreditCardAccount(account) &&
              !_isLoanAccount(account);
        })
        .toList();
    return _AccountTileGrid(
      accounts: accounts,
      showAddAccount: true,
      creditCards: false,
    );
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
    return _AccountTileGrid(
      accounts: cards,
      showAddAccount: false,
      creditCards: true,
    );
  }
}

/// Short due note for a card with dues: shown only inside the next week.
/// A due date long past is treated as stale (not rolled forward) and hidden.
String? _cardDueLabel(DateTime? due, int owed) {
  if (due == null || owed <= 0) return null;
  final now = DateTime.now();
  final days = DateTime(
    due.year,
    due.month,
    due.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days < -30) return null;
  if (days < 0) return 'Overdue';
  if (days == 0) return 'Due today';
  if (days > 7) return null;
  return days == 1 ? 'Due tomorrow' : 'Due in ${days}d';
}

class _AccountTileGrid extends ConsumerWidget {
  const _AccountTileGrid({
    required this.accounts,
    required this.showAddAccount,
    required this.creditCards,
  });

  final List<(int, LedgerAccount)> accounts;
  final bool showAddAccount;
  final bool creditCards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final transactions = app.transactions;
    final workspaceId = app.workspace;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = (scale > 1.6 || constraints.maxWidth < 260) ? 1 : 2;
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final baseHeight = creditCards
            ? (columns == 1 ? 74.0 : (tileWidth * .48).clamp(74.0, 90.0))
            : (columns == 1 ? 66.0 : (tileWidth * .44).clamp(68.0, 84.0));
        final tileHeight = baseHeight * scale.clamp(1.0, 1.6);
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final (position, (i, account)) in accounts.indexed)
              _buildTile(
                context: context,
                index: i,
                position: position,
                account: account,
                catalogue: catalogue,
                showBalance: app.showBalance,
                transactions: transactions,
                width: tileWidth,
                height: tileHeight,
                color: homeAccountTileColor(account, i),
                onTap: () => pushPage(
                  context,
                  AccountDetailScreen(
                    accountId: account.id,
                    workspaceId: workspaceId,
                  ),
                ),
              ),
            if (showAddAccount)
              // Fills the gap beside an odd tile, or takes a slim row of its own.
              _AccountTile(
                width: accounts.length % columns == 0
                    ? constraints.maxWidth
                    : tileWidth,
                height: accounts.length % columns == 0
                    ? 52 * scale.clamp(1.0, 1.6)
                    : tileHeight,
                label: 'Add account',
                position: accounts.length,
                onTap: () => openAddAccount(context),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTile({
    required BuildContext context,
    required int index,
    required int position,
    required LedgerAccount account,
    required CardCatalogue catalogue,
    required bool showBalance,
    required List<LedgerTransaction> transactions,
    required double width,
    required double height,
    required Color color,
    required VoidCallback onTap,
  }) {
    final bank = bankNameForAccount(account);
    final coBrand = account.cardDetails?.coBrand?.trim();
    final hasCoBrand = coBrand != null && coBrand.isNotEmpty;
    final iconKey =
        (account.kind == AccountKind.liability ||
                account.cardDetails != null) &&
            account.icon == 'bank'
        ? 'card'
        : account.icon;
    final icon = accountIcon(iconKey);
    final network = account.cardDetails?.network;
    final networkLogo = paymentNetworkKey(network) != null ? network : null;
    final lastFour = account.cardDetails?.lastFour;
    // With a network logo, the pill keeps only the last four digits.
    final tag = networkLogo == null
        ? cardTileTag(account.cardDetails)
        : lastFour == null
        ? null
        : '••$lastFour';
    final fallbackBadge = hasCoBrand
        ? _TileLogoFrame(child: CoBrandLogo(coBrand, size: 24, radius: 6))
        : bank != null
        ? _TileLogoFrame(child: BankLogo(bank, size: 24, radius: 6))
        : _TileIconBadge(icon);
    final cardArt = _isCreditCardAccount(account)
        ? catalogue.match(
            name: account.name,
            bank: bank,
            coBrand: coBrand,
            catalogueCard: account.cardDetails?.catalogueCard,
          )
        : null;
    final badge = cardArt?.artworkUrl != null
        ? CardArtwork(cardArt!, width: 42, radius: 5, fallback: fallbackBadge)
        : fallbackBadge;
    final rawBalance = accountBalance(account, transactions);
    final limit = account.cardDetails?.limitPaise;
    final owed = rawBalance < 0 ? -rawBalance : 0;
    // Nothing owed means no meter: an empty track reads as a stray line.
    final utilisation =
        creditCards && showBalance && owed > 0 && limit != null && limit > 0
        ? (owed / limit).clamp(0.0, 1.0)
        : null;
    final due = creditCards
        ? _cardDueLabel(account.cardDetails?.paymentDue, owed)
        : null;
    return _AccountTile(
      width: width,
      height: height,
      label: account.name,
      badge: badge,
      typeMark: (bank != null || hasCoBrand) && tag == null ? icon : null,
      typeTag: tag,
      network: networkLogo,
      color: color,
      balance: showBalance ? money(rawBalance) : K.masked,
      utilisation: utilisation,
      due: due,
      position: position,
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
      borderRadius: BorderRadius.circular(K.rXs),
      border: Border.all(color: Colors.white.withValues(alpha: .28), width: 1),
    ),
    child: ClipRRect(borderRadius: BorderRadius.circular(K.rXs), child: child),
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
      borderRadius: BorderRadius.circular(K.rXs),
      border: Border.all(color: Colors.white.withValues(alpha: .16), width: 1),
    ),
    child: Icon(icon, color: Colors.white, size: 15),
  );
}
