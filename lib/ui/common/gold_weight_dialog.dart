import 'package:flutter/material.dart';

import '../../domain/gold_weight.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';

Future<int?> goldWeightDialog(
  BuildContext context, {
  required bool optional,
}) async {
  final form = GlobalKey<FormState>();
  var weight = '';
  return showSnappyDialog<int>(
    context: context,
    builder: (dialog) => AlertDialog(
      scrollable: true,
      title: Text(optional ? 'Gold acquired' : 'Add gold'),
      content: Form(
        key: form,
        child: TextFormField(
          selectAllOnFocus: true,
          decoration: InputDecoration(
            labelText: 'Weight in grams',
            helperText: optional ? 'Skip if no gold was acquired yet.' : null,
            helperMaxLines: 2,
            suffixText: 'g',
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (value) => parseGoldWeight(value ?? '') == null
              ? 'Enter a weight like 2.75'
              : null,
          onChanged: (value) => weight = value,
        ),
      ),
      actions: [
        DialogActions(
          children: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            if (optional)
              TextButton(
                onPressed: () => Navigator.pop(dialog, 0),
                child: const Text('Skip for now'),
              ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialog, parseGoldWeight(weight));
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ],
    ),
  );
}
