import 'package:flutter/material.dart';

import '../../common/push_page.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/card_catalogue.dart';
import '../../../domain/ledger.dart';
import '../../common/account_tile_color.dart';
import '../../common/account_identity.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_brand.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/eyebrow.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../add_account/add_account_screen.dart';

class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    List<LedgerAccount> financialAccounts(String workspaceId) => app.ledger
        .accountsFor(workspaceId)
        .where((account) => account.isFinancialAccount)
        .toList();

    bool isCard(LedgerAccount a) =>
        a.kind == AccountKind.liability &&
        (a.icon == 'card' || a.cardDetails != null);

    // One section per kind of account, so banks, cards, investments and
    // loans never mix. Matured and archived accounts stay at the end.
    List<(String, List<LedgerAccount>, bool)> sections(
      List<LedgerAccount> accounts,
    ) {
      final open = accounts
          .where((a) => !a.archived && !app.isMatured(a))
          .toList();
      final everyday = open
          .where(
            (a) => a.kind == AccountKind.asset && !app.isInvestmentHolding(a),
          )
          .toList();
      return [
        (
          'Bank accounts',
          everyday.where((a) => a.icon != 'cash').toList(),
          false,
        ),
        ('Cash', everyday.where((a) => a.icon == 'cash').toList(), false),
        ('Credit cards', open.where(isCard).toList(), true),
        (
          'Investments',
          open
              .where(
                (a) =>
                    a.kind == AccountKind.asset && app.isInvestmentHolding(a),
              )
              .toList(),
          false,
        ),
        (
          'Loans',
          open
              .where((a) => a.kind == AccountKind.liability && !isCard(a))
              .toList(),
          true,
        ),
        (
          'Matured',
          accounts.where((a) => !a.archived && app.isMatured(a)).toList(),
          false,
        ),
        ('Archived', accounts.where((a) => a.archived).toList(), false),
      ];
    }

    final workspaces = [
      ('me', financialAccounts('me'), app.ledger.transactionsFor('me')),
      if (app.linked)
        (
          'together',
          financialAccounts('together'),
          app.ledger.transactionsFor('together'),
        ),
    ];
    return SubPage(
      title: 'Accounts',
      children: [
        for (final (workspaceId, accounts, tx) in workspaces)
          for (final (label, selected, owed) in sections(accounts))
            if (selected.isNotEmpty) ...[
              MenuGroup(
                title: label,
                header: _SectionHeading(
                  workspaceId == 'me' ? label : 'Together · $label',
                  total: () {
                    final sum = selected.fold<int>(
                      0,
                      (total, a) => total + accountBalance(a, tx),
                    );
                    final shown = app.showBalance
                        ? money(owed ? -sum : sum)
                        : K.masked;
                    return owed ? 'Owed $shown' : shown;
                  }(),
                ),
                children: [
                  for (final a in selected)
                    Builder(
                      builder: (context) {
                        final badge = AccountBadge(
                          a,
                          size: 34,
                          radius: K.rSm,
                          color: accountTileColor(a, accounts.indexOf(a)),
                        );
                        final cardArt = isCard(a)
                            ? catalogue.match(
                                name: a.name,
                                bank: bankNameForAccount(a),
                                coBrand: a.cardDetails?.coBrand,
                                catalogueCard: a.cardDetails?.catalogueCard,
                              )
                            : null;
                        return MenuRow(
                          icon: ledgerAccountIcon(a),
                          leading: cardArt?.artworkUrl != null
                              ? CardArtwork(
                                  cardArt!,
                                  width: 46,
                                  radius: K.rXs,
                                  fallback: badge,
                                )
                              : badge,
                          title: a.name,
                          subtitle:
                              a.investmentProduct?.label ??
                              a.termDepositType?.label ??
                              a.goldInvestmentType?.label ??
                              cardMetaSubtitle(a.cardDetails, compact: true),
                          onTap: () => pushPage(
                            context,
                            AccountDetailScreen(
                              accountId: a.id,
                              workspaceId: workspaceId,
                            ),
                          ),
                          value: MoneyLabel(
                            app.showBalance
                                ? money(accountBalance(a, tx))
                                : K.masked,
                          ),
                        );
                      },
                    ),
                ],
              ),
              const SizedBox(height: K.s5),
            ],
        OutlinedButton.icon(
          onPressed: () => openAddAccount(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add account'),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Balances come from what you enter. No bank is connected.',
          icon: Icons.link_off_rounded,
        ),
      ],
    );
  }
}

/// Section title with the section's total at the right end.
class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.title, {required this.total});
  final String title;
  final String total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: K.s1, right: K.s1, bottom: 9),
    // Wraps the total under the title at large text instead of squeezing.
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: K.s2,
      runSpacing: K.s1,
      children: [
        Eyebrow(title),
        Text(
          total,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: K.muted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}
