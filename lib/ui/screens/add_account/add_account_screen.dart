import 'package:flutter/material.dart' hide Visibility;

import '../../../domain/ledger.dart';
import '../../common/account_tile_color.dart';
import '../../common/app_scope.dart';
import '../../common/bank_fields.dart';
import '../../common/calendar_date_field.dart';
import '../../common/card_fields.dart';
import '../../common/creation_fields.dart';
import '../../common/form_page.dart';
import '../../common/ledger_icons.dart';
import '../../common/space_picker.dart';
import '../../theme.dart';

Future<void> openAddAccount(
  BuildContext context, {
  String initialType = 'bank',
}) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => AddAccountScreen(initialType: initialType),
  ),
);

class AddAccountScreen extends StatefulWidget {
  const AddAccountScreen({super.key, this.initialType = 'bank'});
  final String initialType;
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
    'jewellery': 'Jewellery advance',
    'loan': 'Loan',
  };

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _balance = TextEditingController();
  final _card = CardDetailsDraft();
  final _bank = BankDetailsDraft();

  /// The name filled in from the picked bank, replaced if another is picked.
  String? _autoName;
  late String _type = widget.initialType;
  int? _colorValue;
  bool? _together;
  DateTime? _maturity;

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
    final paise = optionalRupees(_balance.text)!;
    final name = _name.text.trim();
    app.addAccount(
      LedgerAccount(
        id: newFormId('a'),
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
      maturity: _supportsMaturity && !together ? _maturity : null,
    );
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('$name added.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final together = app.linked && (_together ?? app.together);
    return FormPage(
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
              if (k != 'jewellery' || !together)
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
          validator: (v) => optionalRupees(v ?? '') == null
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
          SpacePicker(
            together: _together ?? app.together,
            onChanged: (v) => setState(() {
              _together = v;
              if (v && _type == 'jewellery') _type = 'bank';
            }),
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
        if (_supportsMaturity && !together) ...[
          const SizedBox(height: 16),
          CalendarDateField(
            label: 'Deposit maturity date (optional)',
            value: _maturity,
            onSelected: (value) => setState(() => _maturity = value),
            onClear: () => setState(() => _maturity = null),
          ),
        ],
      ],
    );
  }

  bool get _supportsMaturity => _type == 'bank' || _type == 'invest';
}
