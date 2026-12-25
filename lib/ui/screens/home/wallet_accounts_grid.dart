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
          return !app.isInvestmentHolding(account) &&
              !isCreditCardAccount(account) &&
              !isLoanAccount(account);
        })
        .toList();
    if (accounts.isEmpty) {
      return MenuRow(
        icon: Icons.add_rounded,
        tone: K.blue,
        title: 'Add account',
        subtitle: 'A place your money lives, or money you owe.',
        onTap: () => openAddAccount(context, initialType: 'bank'),
      );
    }
    return _AccountTileGrid(accounts: accounts, creditCards: false);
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
              isCreditCardAccount(account);
        })
        .toList();
    if (cards.isEmpty) return const SizedBox.shrink();
    return _AccountTileGrid(accounts: cards, creditCards: true);
  }
}

/// Short due note for a card with dues: shown only inside the next week.
/// A due date long past is treated as stale (not rolled forward) and hidden.
String? _cardDueLabel(CardDue? due) {
  if (due == null || due.amount <= 0) return null;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final days = due.date.difference(today).inDays;
  if (days < 0) return 'Overdue';
  if (days == 0) return 'Due today';
  if (days > 7) return null;
  return days == 1 ? 'Due tomorrow' : 'Due in ${days}d';
}

class _AccountTileGrid extends ConsumerWidget {
  const _AccountTileGrid({required this.accounts, required this.creditCards});

  final List<(int, LedgerAccount)> accounts;
  final bool creditCards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final transactions = recordsToday(app.transactions);
    final dues = {
      if (creditCards)
        for (final due in app.cardDuesOn(DateTime.now())) due.card.id: due,
    };
    final workspaceId = app.workspace;
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = (scale > 1.6 || constraints.maxWidth < 260) ? 1 : 2;
        final tileWidth =
            (constraints.maxWidth - gap * (columns - 1)) / columns;
        final baseHeight = creditCards
            ? (columns == 1 ? 88.0 : (tileWidth * .48).clamp(84.0, 96.0))
            : (columns == 1 ? 76.0 : (tileWidth * .44).clamp(76.0, 88.0));
        final tileHeight = baseHeight * scale.clamp(1.0, 1.6);
        // Nothing owed means no meter: an empty track reads as a stray line.
        double? used(LedgerAccount account) {
          final limit = account.cardDetails?.limitPaise ?? 0;
          if (!creditCards || !app.showBalance || limit <= 0) return null;
          final balance = accountBalance(account, transactions);
          return balance < 0 ? (-balance / limit).clamp(0.0, 1.0) : null;
        }

        final meters = [for (final (_, account) in accounts) used(account)];
        final meterSpace = meters.any((meter) => meter != null);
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
                utilisation: meters[position],
                due: dues[account.id],
                meterSpace: meterSpace,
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
            // Fills the gap beside an odd tile. Adding is also in the heading.
            if (accounts.length % columns != 0)
              _AccountTile(
                width: tileWidth,
                height: tileHeight,
                label: creditCards ? 'Add card' : 'Add account',
                position: accounts.length,
                onTap: () => creditCards
                    ? openAddAccount(context, initialType: 'card')
                    : openAddAccount(context),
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
    required double? utilisation,
    required CardDue? due,
    required bool meterSpace,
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
    final cardArt = isCreditCardAccount(account)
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
    final dueLabel = creditCards ? _cardDueLabel(due) : null;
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
      meterSpace: meterSpace,
      due: dueLabel,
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
