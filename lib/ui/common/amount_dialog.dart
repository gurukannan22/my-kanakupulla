import 'package:flutter/material.dart';

import '../../domain/money.dart' show parseRupees;
import '../theme.dart';

Future<int?> amountDialog(
  BuildContext context,
  String title, {
  int? maximum,
  int? initial,
  String label = 'Amount (₹)',
  bool allowZero = false,
}) {
  if (maximum != null && maximum <= 0 && !allowZero) {
    return Future.value(null);
  }
  String value = initial == null
      ? ''
      : '${initial ~/ 100}.${(initial % 100).toString().padLeft(2, '0')}';
  String error = '';
  return showDialog<int>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (ctx, set) {
        void submit() {
          final parsed = allowZero && value.trim() == '0'
              ? 0
              : parseRupees(value);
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
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (s) => value = s,
            onFieldSubmitted: (_) => submit(),
            decoration: InputDecoration(
              labelText: label,
              errorText: error.isEmpty ? null : error,
              errorMaxLines: 3,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Record')),
          ],
        );
      },
    ),
  );
}
