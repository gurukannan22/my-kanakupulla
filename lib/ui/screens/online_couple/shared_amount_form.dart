import 'package:flutter/material.dart';

import '../../../domain/money.dart';
import '../../theme.dart';
import '../../common/amount_field.dart';
import '../../common/control_animation.dart';

typedef SharedAmount = ({String name, int paise, bool paidByMe, int shareBps});

enum SharedEntry {
  expense(
    'Shared expense',
    'Full amount',
    'Share expense',
    'Both partners see the name, amount, payer, and split.',
  ),
  goal(
    'Shared goal',
    'Target amount',
    'Add goal',
    'Both partners can view progress and contribute toward this goal.',
  ),
  budget(
    'Shared monthly budget',
    'Monthly limit',
    'Add budget',
    'Tracks combined shared monthly expenses against this limit.',
  );

  const SharedEntry(this.title, this.amountLabel, this.action, this.helper);
  final String title, amountLabel, action, helper;
}

/// The entry being changed. [minPaise] is the least the amount can be, such as
/// what a goal has already saved. [onDelete] closes the form first.
typedef SharedEdit = ({
  String name,
  int paise,
  int minPaise,
  VoidCallback onDelete,
});

Future<SharedAmount?> showSharedAmountForm(
  BuildContext context,
  SharedEntry entry, {
  SharedEdit? edit,
}) {
  final form = GlobalKey<FormState>();
  var name = edit?.name ?? '';
  var amount = edit == null ? '' : editableRupees(edit.paise);
  var paidByMe = true, share = 50;
  return showSnappyDialog<SharedAmount>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, set) {
        void save() {
          if (!form.currentState!.validate()) return;
          Navigator.pop(dialog, (
            name: name.trim(),
            paise: parseRupees(amount)!,
            paidByMe: paidByMe,
            shareBps: share * 100,
          ));
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 20,
          ),
          title: Text(
            edit == null ? entry.title : 'Edit ${entry.title.toLowerCase()}',
          ),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                TextFormField(
                  initialValue: name,
                  decoration: const InputDecoration(labelText: 'Name'),
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  maxLength: 80,
                  onChanged: (value) => name = value,
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter a name' : null,
                ),
                AmountField(
                  initialValue: amount,
                  labelText: entry.amountLabel,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => save(),
                  onChanged: (value) => amount = value,
                  validator: (value) {
                    final paise = parseRupees(value ?? '');
                    if (paise == null) return 'Enter a positive amount';
                    if (edit != null && paise < edit.minPaise) {
                      return '${money(edit.minPaise)} is already saved';
                    }
                    return null;
                  },
                ),
                if (entry == SharedEntry.expense) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(paidByMe ? 'Paid by you' : 'Paid by partner'),
                    value: paidByMe,
                    onChanged: (value) => set(() => paidByMe = value),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final preset in const [
                        (50, '50 / 50'),
                        (100, '100% yours'),
                        (0, '100% partner'),
                      ])
                        ChoiceChip(
                          label: Text(preset.$2),
                          selected: share == preset.$1,
                          onSelected: (_) => set(() => share = preset.$1),
                        ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(child: Text('Your share $share%')),
                      Flexible(
                        child: Text(
                          'Partner ${100 - share}%',
                          style: K.small,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    max: 100,
                    divisions: 100,
                    value: share.toDouble(),
                    semanticFormatterCallback: (value) => '${value.round()}%',
                    onChanged: (value) => set(() => share = value.round()),
                  ),
                ],
                Text(entry.helper, style: K.small),
              ],
            ),
          ),
          actions: [
            if (edit != null)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: K.destructive),
                onPressed: () {
                  Navigator.pop(dialog);
                  edit.onDelete();
                },
                child: const Text('Delete'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: save,
              child: Text(edit == null ? entry.action : 'Save changes'),
            ),
          ],
        );
      },
    ),
  );
}
