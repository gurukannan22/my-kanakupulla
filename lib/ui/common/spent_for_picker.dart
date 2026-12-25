import 'package:flutter/material.dart';

import '../../application/app_controller.dart';
import '../../domain/spent_for.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';
import 'page_tint.dart';
import 'press_scale.dart';
import 'tick_mark.dart';

/// User-facing label for a stored "For" value.
String spentForLabel(String? value) => normalizeSpentFor(value) ?? spentForUnset;

/// Opens a compact sheet to pick who a private expense or plan is for.
/// Returns `null` if closed without picking, or `(value: ...)` when chosen
/// (where `value == null` clears back to "Not set").
Future<({String? value})?> pickSpentFor(
  BuildContext context,
  AppController app, {
  String? current,
  bool allowUnset = false,
}) {
  final choices = app.availableSpentFor;
  final currentKey = spentForKey(current);
  return showModalBottomSheet<({String? value})>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (sheet) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s2),
              child: Text('For', style: K.h2),
            ),
            if (allowUnset)
              _SpentForOption(
                icon: Icons.help_outline_rounded,
                label: spentForUnset,
                selected: currentKey.isEmpty,
                onTap: () => Navigator.pop(sheet, (value: null)),
              ),
            for (final choice in choices)
              _SpentForOption(
                icon: switch (spentForKey(choice)) {
                  'me' => Icons.person_outline_rounded,
                  'household' => Icons.home_outlined,
                  _ => Icons.group_outlined,
                },
                label: choice,
                selected: currentKey == spentForKey(choice),
                onTap: () => Navigator.pop(sheet, (value: choice)),
              ),
            _SpentForOption(
              icon: Icons.person_add_outlined,
              label: '+ Add',
              tint: true,
              selected: false,
              onTap: () async {
                final added = await _askNewSpentFor(context);
                if (added == null || !sheet.mounted) return;
                app.addSpentForChoice(added);
                Navigator.pop(sheet, (value: added));
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _SpentForOption extends StatelessWidget {
  const _SpentForOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.tint = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = tint || selected ? context.tintInk : K.text;
    return Semantics(
      button: true,
      selected: selected,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rSm),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: K.rowPad,
              vertical: K.s2,
            ),
            child: Row(
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: K.title.copyWith(color: color),
                  ),
                ),
                if (selected) const TickMark(ticked: true),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<String?> _askNewSpentFor(BuildContext context) {
  final controller = TextEditingController();
  return showSnappyDialog<String>(
    context: context,
    builder: (dialog) {
      var error = '';
      return StatefulBuilder(
        builder: (dialog, setState) {
          void submit() {
            final clean = normalizeSpentFor(controller.text);
            if (clean == null) {
              setState(() => error = 'Enter a name');
              return;
            }
            Navigator.pop(dialog, clean);
          }

          return AlertDialog(
            scrollable: true,
            title: const Text('Add who it is for'),
            content: TextField(
              controller: controller,
              autofocus: true,
              maxLength: spentForNameLimit,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (error.isNotEmpty) setState(() => error = '');
              },
              onSubmitted: (_) => submit(),
              decoration: InputDecoration(
                labelText: 'Name',
                hintText: 'Mum, Me + Anu...',
                errorText: error.isEmpty ? null : error,
              ),
            ),
            actions: [
              DialogActions(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: submit,
                    child: const Text('Add'),
                  ),
                ],
              ),
            ],
          );
        },
      );
    },
  ).whenComplete(controller.dispose);
}
