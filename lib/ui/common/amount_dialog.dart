import 'package:flutter/material.dart';

import '../../domain/money.dart' show parseRupees;
import '../theme.dart';
import 'amount_field.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';

Future<int?> amountDialog(
  BuildContext context,
  String title, {
  int? maximum,
  int? initial,
  String label = 'Amount (₹)',
  bool allowZero = false,
  String action = 'Record',
}) {
  if (maximum != null && maximum <= 0 && !allowZero) {
    return Future.value(null);
  }
  String value = initial == null
      ? ''
      : '${initial ~/ 100}.${(initial % 100).toString().padLeft(2, '0')}';
  String error = '';
  return showSnappyDialog<int>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (ctx, set) {
        void submit() {
          final parsed = parseRupees(value, allowZero: allowZero);
          if (parsed == null || (maximum != null && parsed > maximum)) {
            set(
              () => error = maximum == null
                  ? 'Enter a positive amount'
                  : 'Enter up to ${money(maximum, showPaise: true)}',
            );
            return;
          }
          Navigator.pop(ctx, parsed);
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 20,
          ),
          title: Text(title),
          content: AmountField(
            initialValue: value,
            autofocus: true,
            onChanged: (s) => value = s,
            onFieldSubmitted: (_) => submit(),
            labelText: label,
            errorText: error.isEmpty ? null : error,
          ),
          actions: [
            DialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel'),
                ),
                FilledButton(onPressed: submit, child: Text(action)),
              ],
            ),
          ],
        );
      },
    ),
  );
}
