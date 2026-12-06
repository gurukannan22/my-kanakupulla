import 'package:flutter/material.dart';

import '../../../domain/ledger.dart';
import 'plan_presentation.dart';

typedef PlannedTransferChoice = ({LedgerTransaction? match});

class PlannedTransferDialog extends StatelessWidget {
  const PlannedTransferDialog({
    super.key,
    required this.matches,
    required this.showAmounts,
    this.otherSide = false,
    this.transfer = true,
  });

  final List<LedgerTransaction> matches;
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
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          otherSide
              ? 'If this is the same payment in the other account, select it to combine the entries.'
              : matches.isEmpty
              ? 'Record this payment once it has happened.'
              : transfer
              ? 'Select the matching Activity record to avoid a duplicate. An imported debit or credit will be recorded as a transfer.'
              : 'Select an existing Activity entry if you already recorded this payment.',
        ),
        for (final record in matches)
          ListTile(
            title: Text(record.title),
            subtitle: Text(
              [
                calendarDate(record.date),
                if (showAmounts) planAmount(record.amountPaise),
              ].join(' · '),
            ),
            onTap: () =>
                Navigator.pop<PlannedTransferChoice>(context, (match: record)),
          ),
      ],
    ),
    actions: [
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
  );
}
