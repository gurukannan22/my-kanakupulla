import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/k_card.dart';
import '../../theme.dart';
import '../planner/planned_transfer_dialog.dart';
import 'jewellery_redemption_dialog.dart';
import '../../common/full_date.dart';
import '../../common/control_animation.dart';

class JewelleryAdvanceCard extends ConsumerWidget {
  const JewelleryAdvanceCard({super.key, required this.account});
  final LedgerAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final balance = accountBalance(account, app.ledger.transactionsFor('me'));
    final details = app.offlineGoldPlanDetails(account);
    final sources = app
        .activeAccountsFor('me')
        .where((a) => a.kind == AccountKind.asset && a.icon != 'jewellery')
        .toList();
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Offline Gold Plan', style: K.bodyStrong),
          if (details != null) ...[
            if (details.jeweller.isNotEmpty)
              DetailRow('Jeweller', details.jeweller),
            if (details.scheme.isNotEmpty) DetailRow('Scheme', details.scheme),
            if (details.planType.isNotEmpty)
              DetailRow('Plan type', details.planType),
            if (details.reference.isNotEmpty)
              DetailRow('Policy or reference number', details.reference),
            if (details.maturity case final date?)
              DetailRow('Plan maturity date', fullDate(date)),
          ],
          if (app.showBalance) Text(money(balance, showPaise: true)),
          if (balance > 0 && !account.archived)
            OutlinedButton(
              onPressed: () async {
                final entry = await showSnappyDialog<JewelleryRedemption>(
                  context: context,
                  builder: (_) => JewelleryRedemptionDialog(
                    balance: balance,
                    sources: sources,
                    showAmount: app.showBalance,
                  ),
                );
                if (entry == null || !context.mounted) return;
                LedgerTransaction? match;
                var separately = false;
                if (entry.source case final source? when entry.topUp > 0) {
                  final matches = app.jewelleryTopUpMatches(
                    source,
                    entry.date,
                    entry.topUp,
                  );
                  if (matches.isNotEmpty) {
                    final choice =
                        await showSnappyDialog<PlannedTransferChoice>(
                          context: context,
                          builder: (_) => PlannedTransferDialog(
                            accounts: sources,
                            matches: matches,
                            showAmounts: app.showBalance,
                            transfer: false,
                          ),
                        );
                    if (choice == null || !context.mounted) return;
                    match = choice.match;
                    separately = match == null;
                  }
                }
                final saved = app.redeemJewelleryAdvance(
                  account,
                  applied: entry.advance,
                  date: entry.date,
                  paidFrom: entry.source,
                  topUp: entry.topUp,
                  match: match,
                  recordTopUpSeparately: separately,
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      saved ? 'Jewellery purchase recorded.' : 'Check the available advance, purchase date and payment account.',
                    ),
                  ),
                );
              },
              child: const Text('Apply advance to a purchase'),
            ),
        ],
      ),
    );
  }
}
