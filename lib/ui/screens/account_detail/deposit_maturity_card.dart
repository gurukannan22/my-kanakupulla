import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/account_identity.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/deposit_fields.dart';
import '../../common/detail_row.dart';
import '../../common/k_card.dart';
import '../../theme.dart';
import 'deposit_payout_dialog.dart';
import '../../common/full_date.dart';
import '../../common/control_animation.dart';

class DepositMaturityCard extends ConsumerWidget {
  const DepositMaturityCard({
    super.key,
    required this.account,
    required this.onEdit,
  });

  final LedgerAccount account;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final maturity = app.accountMaturity(account);
    final matured = app.isMatured(account);
    final payout = app.depositPayout(account);
    final accounts = app.ledger.accountsFor('me');
    final balance = accountBalance(account, app.ledger.transactionsFor('me'));
    final destinations = app
        .activeAccountsFor('me')
        .where(
          (a) =>
              a.kind == AccountKind.asset &&
              a.id != account.id &&
              app.accountMaturity(a) == null,
        )
        .toList();
    final receivingAccount = payout == null
        ? null
        : accounts
              .where(
                (a) => payout.postings.any(
                  (p) => p.accountId == a.id && p.amountPaise > 0,
                ),
              )
              .firstOrNull;

    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Deposit maturity', style: K.bodyStrong),
          const SizedBox(height: 8),
          DetailRow(
            'Maturity date',
            maturity == null ? 'Not set' : fullDate(maturity),
          ),
          if (app.depositAnnualRate(account) case final rate?)
            DetailRow('Annual interest rate', '${depositRateText(rate)}%'),
          if (account.termDepositType == null)
            OutlinedButton(
              onPressed: onEdit,
              child: const Text('Choose RD or FD'),
            ),
          if (maturity != null) ...[
            if (app.showBalance)
              DetailRow(
                'Deposited',
                money(app.depositContributedPaise(account), showPaise: true),
              ),
            DetailRow('Status', switch ((matured, payout)) {
              (false, _) => 'Ongoing',
              (_, null) => 'Matured · Payout unconfirmed',
              _ => 'Matured · Paid out',
            }),
            if (payout != null) ...[
              DetailRow('Paid on', fullDate(payout.date)),
              DetailRow(
                'Received by',
                receivingAccount?.name ?? 'Receiving account',
                valueLeading: receivingAccount == null
                    ? null
                    : AccountBadge(receivingAccount),
              ),
              if (app.showBalance)
                DetailRow('Payout', money(payout.amountPaise, showPaise: true)),
              if (app.showBalance && payout.depositPayoutInterestPaise > 0)
                DetailRow(
                  'Interest included',
                  money(payout.depositPayoutInterestPaise, showPaise: true),
                ),
            ],
            if (matured &&
                payout == null &&
                balance > 0 &&
                destinations.isNotEmpty)
              OutlinedButton(
                onPressed: () async {
                  final details = await showSnappyDialog<DepositPayoutDetails>(
                    context: context,
                    builder: (_) => DepositPayoutDialog(
                      accounts: destinations,
                      maturity: maturity,
                    ),
                  );
                  if (details == null || !context.mounted) return;
                  final received = await amountDialog(
                    context,
                    'Amount received',
                  );
                  if (received == null || !context.mounted) return;
                  final matches = app.depositPayoutMatches(
                    details.destination,
                    details.date,
                    received,
                  );
                  LedgerTransaction? match;
                  if (matches.isNotEmpty) {
                    match = await showSnappyDialog<LedgerTransaction>(
                      context: context,
                      builder: (dialog) => SimpleDialog(
                        title: const Text('Match the payout in Activity'),
                        children: [
                          for (final record in matches)
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(dialog, record),
                              child: Text(record.title),
                            ),
                          SimpleDialogOption(
                            onPressed: () => Navigator.pop(dialog),
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                    );
                    if (match == null || !context.mounted) return;
                  }
                  final ok = app.recordDepositPayout(
                    account,
                    details.destination,
                    receivedPaise: received,
                    date: details.date,
                    match: match,
                  );
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        ok ? 'Deposit payout recorded.' : 'Check the payout date, deposit balance and any matching entry in Activity.',
                      ),
                    ),
                  );
                },
                child: const Text('Record payout'),
              ),
          ],
        ],
      ),
    );
  }
}
