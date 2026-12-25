import 'package:flutter/material.dart';

import '../../common/color_strip.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/add_action.dart';
import '../../common/push_page.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/card_catalogue.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/account_tile_color.dart';
import '../../common/account_identity.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_brand.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/empty_state.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../add_account/add_account_screen.dart';
import '../planner/plan_card.dart';
import '../../common/page_tint.dart';

class AccountsScreen extends ConsumerWidget implements TintedPage {
  const AccountsScreen({super.key});

  @override
  Color pageTint(BuildContext context) => PageTint.slate;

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
      (
        'me',
        financialAccounts('me'),
        recordsToday(app.ledger.transactionsFor('me')),
      ),
      if (app.linked)
        (
          'together',
          financialAccounts('together'),
          recordsToday(app.ledger.transactionsFor('together')),
        ),
    ];
    return SubPage(
      title: 'Accounts',
      add: AddAction(
        label: 'Account',
        onPressed: () => openAddAccount(context),
      ),
      children: [
        if (workspaces.every((w) => w.$2.isEmpty))
          const EmptyState(
            title: 'No accounts yet',
            message: 'Add a bank account, card, cash or loan to start.',
            icon: Icons.account_balance_outlined,
          ),
        for (final (workspaceId, accounts, tx) in workspaces)
          for (final (label, selected, owed) in sections(accounts))
            if (selected.isNotEmpty) ...[
              SectionTitle(
                workspaceId == 'me' ? label : 'Together · $label',
                note: () {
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
              for (final a in selected)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _AccountRow(
                    a,
                    color: homeAccountTileColor(a, accounts.indexOf(a)),
                    balance: app.showBalance
                        ? money(accountBalance(a, tx))
                        : K.masked,
                    card: isCard(a)
                        ? catalogue.match(
                            name: a.name,
                            bank: bankNameForAccount(a),
                            coBrand: a.cardDetails?.coBrand,
                            catalogueCard: a.cardDetails?.catalogueCard,
                          )
                        : null,
                    due: isCard(a) ? statementDue(app, a, workspaceId) : null,
                    onTap: () => pushPage(
                      context,
                      AccountDetailScreen(
                        accountId: a.id,
                        workspaceId: workspaceId,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: K.s3),
            ],
        for (final (workspaceId, _, _) in workspaces)
          for (final (type, title, how) in [
            (
              PlanType.card,
              'Statements without a card',
              'Open one to choose its card.',
            ),
            (
              PlanType.investment,
              'Valuations without an account',
              'Open one to choose its investment.',
            ),
          ])
            if (plansWithoutAccount(app, type, workspaceId) case final loose
                when loose.isNotEmpty) ...[
              SectionTitle(title, subtitle: how),
              ...divided([
                for (final item in loose)
                  PlanCard(item, readOnly: workspaceId != app.workspace),
              ]),
              const SizedBox(height: K.s3),
            ],
        const Notice(
          'Balances come from what you enter. No bank is connected.',
          icon: Icons.link_off_rounded,
        ),
      ],
    );
  }
}

/// One account on its own colour, with its balance at the right end.
class _AccountRow extends StatelessWidget {
  const _AccountRow(
    this.account, {
    required this.color,
    required this.balance,
    required this.onTap,
    this.card,
    this.due,
  });

  /// When a card's next statement has to be paid.
  final String? due;
  final LedgerAccount account;
  final Color color;
  final String balance;
  final CatalogueCard? card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final badge = AccountBadge(
      account,
      size: 38,
      radius: 11,
      color: Color.lerp(color, Colors.white, .22),
    );
    final subtitle =
        account.investmentProduct?.label ??
        account.termDepositType?.label ??
        account.goldInvestmentType?.label ??
        cardMetaSubtitle(account.cardDetails, compact: true);
    return ColorStrip(
      color: color,
      leading: card?.artworkUrl != null
          ? CardArtwork(card!, width: 50, radius: K.rXs, fallback: badge)
          : badge,
      title: account.name,
      subtitle: [?subtitle, ?due].join(' · '),
      amount: balance,
      onTap: onTap,
    );
  }
}
