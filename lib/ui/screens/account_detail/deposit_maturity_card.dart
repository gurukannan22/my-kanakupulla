import 'package:flutter/material.dart';

import '../../../domain/ledger.dart';
import '../../common/amount_dialog.dart';
import '../../common/app_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/detail_row.dart';
import '../../common/k_card.dart';
import '../../theme.dart';
import 'deposit_payout_dialog.dart';

class DepositMaturityCard extends StatelessWidget {
  const DepositMaturityCard({super.key, required this.account});

  final LedgerAccount account;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final maturity = app.accountMaturity(account);
    final matured = app.isMatured(account);
    final payout = app.depositPayout(account);
    final dates = MaterialLocalizations.of(context);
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
    String nameFor(String id) =>
        accounts.where((a) => a.id == id).firstOrNull?.name ??
        'Receiving account';

    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Deposit maturity', style: K.bodyStrong),
          const SizedBox(height: 8),
          CalendarDateField(
            label: 'Maturity date',
            value: maturity,
            onSelected: (date) => app.setAccountMaturity(account, date),
            onClear: payout == null && maturity != null
                ? () => app.setAccountMaturity(account, null)
                : null,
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
              DetailRow('Paid on', dates.formatMediumDate(payout.date)),
              DetailRow(
                'Received by',
                nameFor(
                  payout.postings
                      .firstWhere((p) => p.amountPaise > 0)
                      .accountId,
                ),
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
                  final details = await showDialog<DepositPayoutDetails>(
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
                    match = await showDialog<LedgerTransaction>(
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
