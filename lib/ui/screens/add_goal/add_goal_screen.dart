import 'package:flutter/material.dart';

import '../explore/app_features.dart';
import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/goal_path.dart';
import '../../../domain/gold_weight.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/creation_fields.dart';
import '../../common/form_page.dart';
import '../../common/ledger_icons.dart';
import '../../common/space_picker.dart';
import '../../common/notice.dart';
import '../../theme.dart';
import '../goal_detail/goal_detail_screen.dart';
import '../goal_detail/goal_path_section.dart';
import '../../common/press_scale.dart';
import '../../common/amount_field.dart';
import '../../common/page_tint.dart';

Future<void> openAddGoal(BuildContext context, {Goal? existing}) =>
    Navigator.of(context).push(
      SnappyPageRoute(
        fullscreenDialog: true,
        builder: (_) => AddGoalScreen(existing: existing),
      ),
    );

class AddGoalScreen extends ConsumerStatefulWidget implements TintedPage {
  const AddGoalScreen({super.key, this.existing});
  final Goal? existing;
  @override
  Color pageTint(BuildContext context) => AppFeature.goals.color;

  @override
  ConsumerState<AddGoalScreen> createState() => _AddGoalScreenState();
}

class _AddGoalScreenState extends ConsumerState<AddGoalScreen> {
  static const _icons = {
    'flag': 'General',
    'shield': 'Safety net',
    'travel': 'Travel',
    'home': 'Home',
    'laptop': 'Gadget',
  };

  bool _hasEdits = false;
  void _edit(VoidCallback change) => setState(() {
    _hasEdits = true;
    change();
  });

  void _markEdited() {
    if (!_hasEdits) _edit(() {});
  }

  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.title);
  late final _target = TextEditingController(text: _initialTarget());
  late final _saved = TextEditingController(text: _initialSaved());
  late final _note = TextEditingController(text: widget.existing?.detail);
  late String _icon = widget.existing?.icon ?? 'flag';
  late DateTime? targetDate = widget.existing?.targetDate;
  bool? _together;
  late bool _gold = widget.existing?.isGold ?? false;

  final _amountDrafts = <bool, (String, String)>{};

  void _switchUnits(bool gold) {
    _amountDrafts[_gold] = (_target.text, _saved.text);
    _gold = gold;
    final (target, saved) = _amountDrafts[gold] ?? ('', '');
    _target.text = target;
    _saved.text = saved;
  }

  String? _initialTarget() {
    final goal = widget.existing;
    if (goal == null) return null;
    return goal.isGold
        ? goldWeight(goal.targetUnits).split(' ').first
        : '${goal.targetPaise ~/ 100}.${(goal.targetPaise % 100).toString().padLeft(2, '0')}';
  }

  String? _initialSaved() {
    final goal = widget.existing;
    if (goal == null) return null;
    final saved = ref.read(bookControllerProvider).enteredGoalSaving(goal);
    if (saved == 0) return null;
    return goal.isGold
        ? goldWeight(saved).split(' ').first
        : '${saved ~/ 100}.${(saved % 100).toString().padLeft(2, '0')}';
  }

  /// Transfers and deposits linked to the goal, counted on top of the entry.
  int get _linkedSaving {
    final goal = widget.existing;
    return goal == null
        ? 0
        : goal.savedUnits -
              ref.read(bookControllerProvider).enteredGoalSaving(goal);
  }

  @override
  void dispose() {
    for (final c in [_name, _target, _saved, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final app = ref.read(bookControllerProvider);
    final together = app.linked && (_together ?? app.together);
    final name = _name.text.trim();
    final target = _gold
        ? parseGoldWeight(_target.text)!
        : parseRupees(_target.text)!;
    final existing = widget.existing;
    Goal? added;
    if (existing != null) {
      final saved = app.editGoal(
        existing,
        title: name,
        target: target,
        note: _note.text,
        icon: _icon,
        targetDate: targetDate,
        saved: _gold
            ? parseGoldWeight(_saved.text, allowZero: true) ?? 0
            : optionalRupees(_saved.text)!,
      );
      if (!saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The goal changed. Reopen it to edit.')),
        );
        return;
      }
    } else {
      app.addGoal(
        added = Goal(
          id: newFormId('g'),
          workspaceId: together ? 'together' : 'me',
          title: name,
          targetPaise: _gold ? 0 : target,
          savedPaise: _gold ? 0 : optionalRupees(_saved.text)!,
          targetGoldMg: _gold ? target : null,
          savedGoldMg: _gold
              ? parseGoldWeight(_saved.text, allowZero: true) ?? 0
              : 0,
          detail: _note.text.trim().isEmpty
              ? _icons[_icon] ?? ''
              : _note.text.trim(),
          icon: _gold ? 'gold' : _icon,
          targetDate: targetDate,
        ),
      );
    }
    final messenger = ScaffoldMessenger.of(context);
    // Its page says how to reach a goal with a date.
    if (added != null && added.targetDate != null && added.active) {
      Navigator.pushReplacement(
        context,
        SnappyPageRoute<void>(
          builder: (_) =>
              GoalDetailScreen(id: added!.id, workspace: added.workspaceId),
        ),
      );
    } else {
      Navigator.pop(context);
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          existing == null ? 'Goal "$name" created.' : 'Goal updated.',
        ),
      ),
    );
  }

  /// What the goal would need as it is typed now.
  String? get _advice {
    final date = targetDate;
    final target = _gold
        ? parseGoldWeight(_target.text)
        : parseRupees(_target.text);
    final saved = _gold
        ? parseGoldWeight(_saved.text, allowZero: true) ?? 0
        : optionalRupees(_saved.text) ?? 0;
    if (date == null || target == null || saved >= target) return null;
    final goal = Goal(
      id: '',
      workspaceId: 'me',
      title: '',
      detail: '',
      targetPaise: _gold ? 0 : target,
      savedPaise: _gold ? 0 : saved,
      targetGoldMg: _gold ? target : null,
      savedGoldMg: _gold ? saved : 0,
      targetDate: date,
    );
    final path = goalPath(goal, DateTime.now());
    return path == null ? null : goalPathLine(goal, path);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final editing = widget.existing != null;
    return FormPage(
      formKey: _form,
      hasEdits: _hasEdits,
      onChanged: _markEdited,
      title: editing ? 'Edit goal' : 'New goal',
      subtitle: null,
      saveLabel: editing ? 'Save changes' : 'Create goal',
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
        if (!_gold) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text('Icon', style: K.title),
          ),
          const SizedBox(height: K.s2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final MapEntry(key: k, value: label) in _icons.entries)
                Expanded(
                  child: _IconChoice(
                    icon: goalIcon(k),
                    label: label,
                    selected: _icon == k,
                    onTap: () => _edit(() => _icon = k),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        CalendarDateField(
          label: 'Target date',
          value: targetDate,
          onSelected: (value) => _edit(() => targetDate = value),
          onClear: () => _edit(() => targetDate = null),
        ),
        const SizedBox(height: 14),
        if (!editing && (!app.linked || !(_together ?? app.together))) ...[
          SwitchListTile(
            title: const Text('Track gold in grams'),
            value: _gold,
            onChanged: (gold) => _edit(() => _switchUnits(gold)),
          ),
          const SizedBox(height: 12),
        ],
        AmountField(
          controller: _target,
          rupees: !_gold,
          labelText: _gold ? 'Target weight (g)' : 'Target amount',
          validator: (v) => _gold
              ? parseGoldWeight(v ?? '') == null
                    ? 'Enter a weight like 100 or 2.75'
                    : null
              : parseRupees(v ?? '') == null
              ? 'Enter a target like 50000'
              : null,
        ),
        const SizedBox(height: 14),
        AmountField(
          controller: _saved,
          rupees: !_gold,
          labelText: _gold ? 'Gold saved so far (g)' : 'Saved so far',
          helperText: switch (_linkedSaving) {
            > 0 && final linked when app.showBalance =>
              'Linked transfers add ${_gold ? goldWeight(linked) : money(linked)} to this',
            > 0 => 'Linked transfers are added to this',
            _ => 'Optional',
          },
          validator: (v) {
            final raw = (v ?? '').trim();
            final saved = _gold
                ? (raw.isEmpty ? 0 : parseGoldWeight(raw, allowZero: true))
                : optionalRupees(raw);
            if (saved == null) {
              return _gold
                  ? 'Enter a weight like 2.75'
                  : 'Enter an amount like 2500 or 99.50';
            }
            final target = _gold
                ? parseGoldWeight(_target.text)
                : parseRupees(_target.text);
            if (!editing && target != null && saved > target) {
              return 'Saved cannot exceed target';
            }
            return null;
          },
        ),
        const SizedBox(height: 14),
        if (!editing)
          ListenableBuilder(
            listenable: Listenable.merge([_target, _saved]),
            builder: (context, _) => switch (_advice) {
              final advice? => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Notice(advice, icon: Icons.lightbulb_outline_rounded),
              ),
              null => const SizedBox.shrink(),
            },
          ),
        TextFormField(
          controller: _note,
          decoration: const InputDecoration(
            labelText: 'Note',
            hintText: 'e.g. Target Dec 2027',
            helperText: 'Optional',
          ),
        ),
        if (_gold)
          ListTile(
            leading: Icon(goalIcon('gold')),
            title: const Text('Gold goal'),
          ),
        if (!editing && app.linked)
          SpacePicker(
            together: _together ?? app.together,
            onChanged: (v) => _edit(() {
              _together = v;
              if (v && _gold) _switchUnits(false);
            }),
          ),
      ],
    );
  }
}

/// A round icon with its name below; the chosen one takes the page colour.
class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rSm),
      onTap: onTap,
      child: Column(
        children: [
          CircleAvatar(
            radius: 25,
            backgroundColor: selected ? context.tint : K.soft,
            child: Icon(icon, color: selected ? K.onTint : K.text, size: 24),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              style: K.label.copyWith(
                color: K.text,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
