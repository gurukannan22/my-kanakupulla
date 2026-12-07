import 'package:flutter/material.dart';

import '../../common/account_identity.dart';

import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../common/calendar_date_field.dart';
import '../../theme.dart' show money;

typedef JewelleryRedemption = ({
  int advance,
  int topUp,
  LedgerAccount? source,
  DateTime date,
});

class JewelleryRedemptionDialog extends StatefulWidget {
  const JewelleryRedemptionDialog({
    super.key,
    required this.balance,
    required this.sources,
    required this.showAmount,
  });
  final int balance;
  final List<LedgerAccount> sources;
  final bool showAmount;

  @override
  State<JewelleryRedemptionDialog> createState() =>
      _JewelleryRedemptionDialogState();
}

class _JewelleryRedemptionDialogState extends State<JewelleryRedemptionDialog> {
  final form = GlobalKey<FormState>();
  final advance = TextEditingController();
  final topUp = TextEditingController();
  LedgerAccount? source;
  DateTime date = DateUtils.dateOnly(DateTime.now());

  @override
  void dispose() {
    advance.dispose();
    topUp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Apply jewellery advance'),
    scrollable: true,
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Use this when the store applies your advance to a new purchase.',
          ),
          if (widget.showAmount)
            Text('Available ${money(widget.balance, showPaise: true)}'),
          TextFormField(
            controller: advance,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Advance applied (₹)'),
            validator: (text) {
              final amount = parseRupees(text ?? '');
              return amount == null || amount > widget.balance
                  ? 'Enter an amount within the available advance'
                  : null;
            },
          ),
          if (widget.sources.isNotEmpty) ...[
            TextFormField(
              controller: topUp,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Extra paid (optional, ₹)',
              ),
              onChanged: (_) => setState(() {}),
              validator: (text) =>
                  text != null &&
                      text.trim().isNotEmpty &&
                      parseRupees(text) == null
                  ? 'Enter a valid amount'
                  : null,
            ),
            if ((parseRupees(topUp.text) ?? 0) > 0)
              DropdownButtonFormField<LedgerAccount>(
                initialValue: source,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Extra paid from'),
                items: [
                  for (final account in widget.sources)
                    DropdownMenuItem(
                      value: account,
                      child: AccountLabel(account),
                    ),
                ],
                onChanged: (value) => source = value,
                validator: (value) =>
                    value == null ? 'Choose a payment account' : null,
              ),
          ],
          CalendarDateField(
            label: 'Purchase date',
            value: date,
            onSelected: (value) => setState(() => date = value),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: date.isAfter(DateUtils.dateOnly(DateTime.now()))
            ? null
            : () {
                if (!form.currentState!.validate()) return;
                Navigator.pop<JewelleryRedemption>(context, (
                  advance: parseRupees(advance.text)!,
                  topUp: parseRupees(topUp.text) ?? 0,
                  source: source,
                  date: date,
                ));
              },
        child: const Text('Record purchase'),
      ),
    ],
  );
}
