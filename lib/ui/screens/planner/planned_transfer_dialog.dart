import 'package:flutter/material.dart';

import '../../../domain/ledger.dart';
import 'plan_presentation.dart';
import '../../common/account_identity.dart';
import '../../common/full_date.dart';
import '../../common/dialog_actions.dart';

typedef PlannedTransferChoice = ({LedgerTransaction? match});

class PlannedTransferDialog extends StatelessWidget {
  const PlannedTransferDialog({
    super.key,
    required this.matches,
    required this.accounts,
    required this.showAmounts,
    this.otherSide = false,
    this.transfer = true,
  });

  final List<LedgerTransaction> matches;
  final List<LedgerAccount> accounts;
  final bool showAmounts;
  final bool otherSide, transfer;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(
      otherSide
          ? 'Match both accounts'
          : transfer
          ? 'Confirm transfer'
          : 'Confirm payment',
    ),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          otherSide
              ? 'If this is the same payment in the other account, select it to combine the entries.'
              : matches.isEmpty
              ? 'Record this payment once it has happened.'
              : transfer
              ? 'Choose the matching entry from Records to avoid a duplicate. An imported debit or credit will be recorded as a transfer.'
              : 'Choose an entry from Records if you already recorded this payment.',
        ),
        if (matches.isNotEmpty) const SizedBox(height: 8),
        for (final record in matches)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(record.title),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final posting in record.postings)
                  if (accounts
                          .where(
                            (a) =>
                                a.isFinancialAccount &&
                                a.id == posting.accountId,
                          )
                          .firstOrNull
                      case final account?)
                    AccountLabel(
                      account,
                      maxLines: 2,
                      label:
                          "${posting.amountPaise < 0 ? 'Debit' : 'Credit'} · ${account.name}",
                    ),
                Text(
                  [
                    fullDate(record.date),
                    if (showAmounts) planAmount(record.amountPaise),
                  ].join(' · '),
                ),
              ],
            ),
            onTap: () =>
                Navigator.pop<PlannedTransferChoice>(context, (match: record)),
          ),
      ],
    ),
    actions: [
      DialogActions(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop<PlannedTransferChoice>(context, (match: null)),
            child: Text(
              otherSide
                  ? 'Keep other entries separate'
                  : matches.isEmpty
                  ? (transfer ? 'Record transfer' : 'Record payment')
                  : 'Record separately',
            ),
          ),
        ],
      ),
    ],
  );
}
