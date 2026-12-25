import 'package:flutter/material.dart';

import '../../common/account_identity.dart';

import '../../../domain/ledger.dart';
import '../../common/calendar_date_field.dart';
import '../../common/sheet_select_field.dart';
import '../../common/dialog_actions.dart';

typedef DepositPayoutDetails = ({LedgerAccount destination, DateTime date});

class DepositPayoutDialog extends StatefulWidget {
  const DepositPayoutDialog({
    super.key,
    required this.accounts,
    required this.maturity,
  });
  final List<LedgerAccount> accounts;
  final DateTime maturity;

  @override
  State<DepositPayoutDialog> createState() => _DepositPayoutDialogState();
}

class _DepositPayoutDialogState extends State<DepositPayoutDialog> {
  LedgerAccount? _destination;
  late DateTime _date = widget.maturity;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Record deposit payout'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Use this for a payout you received. If you already recorded it as a transfer, check Activity first.',
        ),
        const SizedBox(height: 12),
        SheetSelectField<LedgerAccount>(
          value: _destination,
          labelText: 'Received in',
          options: [
            for (final account in widget.accounts)
              SheetSelectOption(
                value: account,
                label: account.name,
                searchText: account.bankDetails?.bankName,
                child: AccountLabel(account),
              ),
          ],
          onChanged: (account) => setState(() => _destination = account),
        ),
        const SizedBox(height: 12),
        CalendarDateField(
          label: 'Payout date',
          value: _date,
          onSelected: (date) => setState(() => _date = date),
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
            onPressed:
                _destination == null ||
                    _date.isBefore(widget.maturity) ||
                    _date.isAfter(DateUtils.dateOnly(DateTime.now()))
                ? null
                : () => Navigator.pop<DepositPayoutDetails>(context, (
                    destination: _destination!,
                    date: _date,
                  )),
            child: const Text('Continue'),
          ),
        ],
      ),
    ],
  );
}
