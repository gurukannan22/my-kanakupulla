import 'package:flutter/material.dart';

import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../common/app_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/creation_fields.dart';
import '../../common/form_page.dart';
import '../../common/ledger_icons.dart';
import '../../common/space_picker.dart';
import '../../theme.dart';

Future<void> openAddGoal(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const AddGoalScreen(),
  ),
);

class AddGoalScreen extends StatefulWidget {
  const AddGoalScreen({super.key});
  @override
  State<AddGoalScreen> createState() => _AddGoalScreenState();
}

class _AddGoalScreenState extends State<AddGoalScreen> {
  static const _icons = {
    'flag': 'General',
    'shield': 'Safety net',
    'travel': 'Travel',
    'home': 'Home',
    'laptop': 'Gadget',
  };

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _saved = TextEditingController();
  final _note = TextEditingController();
  String _icon = 'flag';
  DateTime? targetDate;
  bool? _together;

  @override
  void dispose() {
    for (final c in [_name, _target, _saved, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = AppScope.of(context);
    final together = app.linked && (_together ?? app.together);
    final name = _name.text.trim();
    app.addGoal(
      Goal(
        id: newFormId('g'),
        workspaceId: together ? 'together' : 'me',
        title: name,
        targetPaise: parseRupees(_target.text)!,
        savedPaise: optionalRupees(_saved.text)!,
        detail: _note.text.trim().isEmpty ? _icons[_icon]! : _note.text.trim(),
        icon: _icon,
        targetDate: targetDate,
      ),
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('Goal "$name" created.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return FormPage(
      formKey: _form,
      eyebrow: 'New goal',
      title: "What's next?",
      subtitle: 'Set a target and track your progress towards it.',
      saveLabel: 'Create goal',
      onSave: _save,
      children: [
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Goal name'),
          validator: (v) =>
              (v == null || v.trim().isEmpty) ? 'Give the goal a name' : null,
        ),
        const SizedBox(height: 14),
        CalendarDateField(
          label: 'Target date',
          value: targetDate,
          onSelected: (value) => setState(() => targetDate = value),
          onClear: () => setState(() => targetDate = null),
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _target,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Target amount',
            prefixText: '₹ ',
          ),
          validator: (v) =>
              parseRupees(v ?? '') == null ? 'Enter a target like 50000' : null,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _saved,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Saved so far',
            prefixText: '₹ ',
            helperText: 'Optional',
          ),
          validator: (v) {
            final saved = optionalRupees(v ?? '');
            if (saved == null) return 'Enter an amount like 2500 or 99.50';
            final target = parseRupees(_target.text);
            if (target != null && saved > target) {
              return 'Saved cannot exceed target';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(
            labelText: 'Note',
            hintText: 'e.g. Target Dec 2027',
            helperText: 'Optional',
          ),
        ),
        const SizedBox(height: 20),
        Text('Icon', style: K.label),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(key: k, value: label) in _icons.entries)
              ChoiceChip(
                avatar: Icon(goalIcon(k), size: 18),
                label: Text(label),
                selected: _icon == k,
                showCheckmark: false,
                onSelected: (_) => setState(() => _icon = k),
              ),
          ],
        ),
        if (app.linked)
          SpacePicker(
            together: _together ?? app.together,
            onChanged: (v) => setState(() => _together = v),
          ),
      ],
    );
  }
}
