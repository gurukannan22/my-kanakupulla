import 'package:flutter/material.dart' hide Visibility;

import '../date_fields.dart';
import '../app_scope.dart';
import '../../domain/ledger.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account_detail.dart' show walletTileColors;
import '../../domain/money.dart' show parseRupees;
import 'bank_fields.dart';
import 'card_fields.dart';

Future<void> openAddAccount(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const AddAccountScreen(),
  ),
);

Future<void> openAddGoal(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => const AddGoalScreen(),
  ),
);

/// Parses an optional amount: empty means zero, otherwise like [parseRupees].
int? _optionalRupees(String input) =>
    input.trim().isEmpty || RegExp(r'^0+(\.0{1,2})?$').hasMatch(input.trim())
    ? 0
    : parseRupees(input);

String _newId(String prefix) =>
    '$prefix${DateTime.now().microsecondsSinceEpoch}';

class _FormPage extends StatelessWidget {
  const _FormPage({
    required this.formKey,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.saveLabel,
    required this.onSave,
    required this.children,
  });
  final GlobalKey<FormState> formKey;
  final String eyebrow, title, subtitle, saveLabel;
  final VoidCallback onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: K.canvas,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        tooltip: 'Close',
        icon: const Icon(Icons.close_rounded),
        onPressed: () => Navigator.pop(context),
      ),
    ),
    body: Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(
                    eyebrow: eyebrow,
                    title: title,
                    subtitle: subtitle,
                  ),
                  const SizedBox(height: 22),
                  ...children,
                ],
              ),
            ),
          ),
          const Divider(),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: FilledButton(onPressed: onSave, child: Text(saveLabel)),
          ),
        ],
      ),
    ),
  );
}

class _SpacePicker extends StatelessWidget {
  const _SpacePicker({required this.together, required this.onChanged});
  final bool together;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text('Workspace', style: K.label),
        const SizedBox(height: 8),
        Segmented<bool>(
          options: const {false: 'Personal', true: 'Together'},
          value: together,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Account

class AddAccountScreen extends StatefulWidget {
  const AddAccountScreen({super.key});
  @override
  State<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends State<AddAccountScreen> {
  static const _types = {
    'bank': 'Bank',
    'cash': 'Cash',
    'card': 'Credit card',
    'invest': 'Investment',
    'gold': 'Gold',
    'loan': 'Loan',
  };

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _balance = TextEditingController();
  final _card = CardDetailsDraft();
  final _bank = BankDetailsDraft();

  /// The name filled in from the picked bank, replaced if another is picked.
  String? _autoName;
  String _type = 'bank';
  int? _colorValue;
  bool? _together;

  bool get _owed => _type == 'card' || _type == 'loan';

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = AppScope.of(context);
    final together = app.linked && (_together ?? app.together);
    final paise = _optionalRupees(_balance.text)!;
    final name = _name.text.trim();
    app.addAccount(
      LedgerAccount(
        id: _newId('a'),
        name: name,
        kind: _owed ? AccountKind.liability : AccountKind.asset,
        ownerId: 'me',
        visibility: together ? Visibility.shared : Visibility.private,
        openingPaise: _owed ? -paise : paise,
        icon: _type,
        colorValue: _colorValue,
        cardDetails: _type == 'card' ? _card.build() : null,
        bankDetails: _type == 'bank' && !_bank.build().isEmpty
            ? _bank.build()
            : null,
      ),
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('$name added.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return _FormPage(
      formKey: _form,
      eyebrow: 'New account',
      title: 'Add an account.',
      subtitle: 'A place your money lives, or money you owe.',
      saveLabel: 'Add account',
      onSave: _save,
      children: [
        Text('Type', style: K.label),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(key: k, value: label) in _types.entries)
              ChoiceChip(
                avatar: Icon(accountIcon(k), size: 18),
                label: Text(label),
                selected: _type == k,
                showCheckmark: false,
                onSelected: (_) => setState(() => _type = k),
              ),
          ],
        ),
        const SizedBox(height: 20),
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: _type == 'card' ? 'Card name' : 'Account name',
          ),
          validator: (v) => (v == null || v.trim().isEmpty)
              ? 'Give the account a name'
              : null,
        ),
        const SizedBox(height: 14),
        TextFormField(
          controller: _balance,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: _owed ? 'Amount you owe now' : 'Current balance',
            prefixText: '₹ ',
            helperText: 'Leave empty to start at ₹0',
          ),
          validator: (v) => _optionalRupees(v ?? '') == null
              ? 'Enter an amount like 2500 or 99.50'
              : null,
        ),
        if (_type == 'card') ...[
          const SizedBox(height: 18),
          CardFields(draft: _card, onChanged: () => setState(() {})),
        ],
        if (_type == 'bank') ...[
          const SizedBox(height: 22),
          BankFields(
            draft: _bank,
            onChanged: () => setState(() {}),
            onBankPicked: (bank) {
              final current = _name.text.trim();
              if (current.isEmpty || current == _autoName) {
                _name.text = bank;
                _autoName = bank;
              }
            },
          ),
        ],
        if (app.linked)
          _SpacePicker(
            together: _together ?? app.together,
            onChanged: (v) => setState(() => _together = v),
          ),
        const SizedBox(height: 18),
        Text('Tile color', style: K.label),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final col in walletTileColors)
              InkWell(
                onTap: () => setState(() => _colorValue = col.toARGB32()),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: col,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _colorValue == col.toARGB32()
                          ? K.text
                          : Colors.transparent,
                      width: 2.5,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

// ------------------------------------------------------------------- Goal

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
        id: _newId('g'),
        workspaceId: together ? 'together' : 'me',
        title: name,
        targetPaise: parseRupees(_target.text)!,
        savedPaise: _optionalRupees(_saved.text)!,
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
    return _FormPage(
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
            final saved = _optionalRupees(v ?? '');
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
          _SpacePicker(
            together: _together ?? app.together,
            onChanged: (v) => setState(() => _together = v),
          ),
      ],
    );
  }
}
