import 'package:flutter/material.dart';

import '../debt_form/amount_calculator_dialog.dart';
import '../../common/segment_gap.dart';
import '../../common/detail_row.dart';
import '../../common/notice.dart';
import '../../common/pill_choices.dart';
import '../../common/dialog_actions.dart';
import '../../../domain/money.dart';
import '../../theme.dart';
import '../../common/amount_field.dart';
import '../../common/control_animation.dart';
import '../../common/keyboard_motion.dart';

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

/// Asks for a shared entry. After a failed save, [draft] brings back what was
/// typed and [problem] says what went wrong.
Future<SharedAmount?> showSharedAmountForm(
  BuildContext context,
  SharedEntry entry, {
  SharedEdit? edit,
  SharedAmount? draft,
  String? problem,
}) {
  final form = GlobalKey<FormState>();
  var name = draft?.name ?? edit?.name ?? '';
  final start = draft?.paise ?? edit?.paise;
  var amount = start == null ? '' : editableRupees(start);
  var paidByMe = draft?.paidByMe ?? true;
  var share = (draft?.shareBps ?? 5000) ~/ 100;
  final amountText = TextEditingController(text: amount);
  return showModalBottomSheet<SharedAmount>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => StatefulBuilder(
      builder: (context, set) {
        void save() {
          if (!form.currentState!.validate()) return;
          Navigator.pop(sheet, (
            name: name.trim(),
            paise: parseRupees(amount)!,
            paidByMe: paidByMe,
            shareBps: share * 100,
          ));
        }

        final full = parseRupees(amount) ?? 0;
        final mine = (full * share + 50) ~/ 100;
        return KeyboardPadding(
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    K.pad + K.rowPad,
                    0,
                    K.s2,
                    K.s2,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          edit == null
                              ? entry.title
                              : 'Edit ${entry.title.toLowerCase()}',
                          style: K.h2,
                        ),
                      ),
                      if (edit != null)
                        IconButton(
                          tooltip: 'Delete',
                          onPressed: () {
                            Navigator.pop(sheet);
                            edit.onDelete();
                          },
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            color: K.destructive,
                          ),
                        ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: K.pad),
                    child: Form(
                      key: form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (problem != null) ...[
                            Semantics(
                              liveRegion: true,
                              child: Notice(
                                problem,
                                tone: K.badgeRed,
                                icon: Icons.error_outline_rounded,
                              ),
                            ),
                            const SizedBox(height: K.s3),
                          ],
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: K.rowPad,
                            ),
                            child: Text(entry.helper, style: K.small),
                          ),
                          const SizedBox(height: K.s3),
                          TextFormField(
                            initialValue: name,
                            decoration: const InputDecoration(
                              labelText: 'Name',
                              counterText: '',
                            ),
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.next,
                            maxLength: 80,
                            onChanged: (value) => name = value,
                            validator: (value) => (value ?? '').trim().isEmpty
                                ? 'Enter a name'
                                : null,
                          ),
                          const SizedBox(height: K.s2),
                          Stack(
                            children: [
                              AmountField(
                                controller: amountText,
                                labelText: entry.amountLabel,
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => save(),
                                onChanged: (value) => set(() => amount = value),
                                validator: (value) {
                                  final paise = parseRupees(value ?? '');
                                  if (paise == null) {
                                    return 'Enter a positive amount';
                                  }
                                  if (edit != null && paise < edit.minPaise) {
                                    return '${money(edit.minPaise)} is already saved';
                                  }
                                  return null;
                                },
                              ),
                              PositionedDirectional(
                                end: K.s1,
                                top: K.s1,
                                child: IconButton(
                                  tooltip: 'Calculator',
                                  icon: Icon(
                                    Icons.calculate_outlined,
                                    color: K.muted,
                                  ),
                                  onPressed: () async {
                                    final value = await showAmountCalculator(
                                      context,
                                      full,
                                    );
                                    if (value == null || !context.mounted) {
                                      return;
                                    }
                                    set(
                                      () => amountText.text = amount = value > 0
                                          ? rupeeInput(value)
                                          : '',
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                          if (entry == SharedEntry.expense) ...[
                            const SizedBox(height: K.s2),
                            PillChoices(
                              options: const ['Paid by you', 'Paid by partner'],
                              selected: paidByMe
                                  ? 'Paid by you'
                                  : 'Paid by partner',
                              onSelected: (value) =>
                                  set(() => paidByMe = value == 'Paid by you'),
                            ),
                            PillChoices(
                              options: [..._splits.keys],
                              selected:
                                  _splits.entries
                                      .where((s) => s.value == share)
                                      .map((s) => s.key)
                                      .firstOrNull ??
                                  '',
                              onSelected: (value) =>
                                  set(() => share = _splits[value]!),
                            ),
                            Slider(
                              max: 100,
                              divisions: 100,
                              value: share.toDouble(),
                              label: '$share% yours',
                              semanticFormatterCallback: (value) =>
                                  '${value.round()}% yours',
                              onChanged: (value) =>
                                  set(() => share = value.round()),
                            ),
                            ...divided([
                              DetailRow('Your share $share%', money(mine)),
                              DetailRow(
                                'Partner ${100 - share}%',
                                money(full - mine),
                              ),
                            ]),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(K.pad, K.s4, K.pad, K.s3),
                  child: DialogActions(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(sheet),
                        child: const Text('Cancel'),
                      ),
                      FilledButton(
                        onPressed: save,
                        child: Text(
                          edit == null ? entry.action : 'Save changes',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

const _splits = {'50 / 50': 50, '100% yours': 100, '100% partner': 0};
