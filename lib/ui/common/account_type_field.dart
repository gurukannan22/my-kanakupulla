import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'press_scale.dart';
import 'page_tint.dart';
import '../../domain/ledger.dart';
import '../../domain/investment_product.dart';
import '../theme.dart';
import '../../domain/term_deposit.dart';
import 'ledger_icons.dart';
import 'sheet_select_field.dart';
import 'control_animation.dart';

/// Select the broad account category first, then its investment product.
class AccountTypeField extends StatelessWidget {
  const AccountTypeField({
    super.key,
    required this.value,
    required this.onChanged,
    this.personal = true,
    this.kind,
    this.onlyTermDeposits = false,
    this.productOnly = false,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final bool personal;
  final AccountKind? kind;
  final bool onlyTermDeposits;

  /// Leaves the broad type out, where [AccountTypeTiles] already asks for it.
  final bool productOnly;

  static String _investmentCategory(String type) => switch (type) {
    'fd' || 'rd' || 'gold' => 'Deposits & gold',
    'ppf' ||
    'epf' ||
    'nps' ||
    'sukanya' ||
    'nsc' ||
    'kvp' ||
    'scss' ||
    'mis' ||
    'government' => 'Govt & savings',
    _ => 'Funds & market',
  };

  @override
  Widget build(BuildContext context) {
    final subtypes = {
      if (!onlyTermDeposits) 'invest': 'General investment',
      if (personal)
        for (final d in TermDepositType.values) d.icon: d.label,
      if (!onlyTermDeposits) ...{
        'gold': 'Gold',
        for (final p in InvestmentProduct.values) p.name: p.label,
      },
    };
    final category = subtypes.containsKey(value) ? 'invest' : value;
    final options = {
      if (!onlyTermDeposits && kind != AccountKind.liability) ...{
        'bank': 'Bank',
        'cash': 'Cash',
      },
      if (kind != AccountKind.liability) 'invest': 'Investment',
      if (!onlyTermDeposits && kind != AccountKind.asset) ...{
        'card': 'Credit card',
        'loan': 'Loan',
      },
    };
    final categoryOptions = {
      ...options,
      if (!options.containsKey(category)) category: 'Existing type',
    };
    return Column(
      children: [
        if (!productOnly)
          SheetSelectField<String>(
            key: ValueKey(category),
            value: category,
            labelText: 'Account type',
            prefixIcon: Icon(accountIcon(category)),
            searchable: false,
            options: [
              for (final option in categoryOptions.entries)
                SheetSelectOption(
                  value: option.key,
                  label: option.value,
                  leading: Icon(accountIcon(option.key), size: 18),
                ),
            ],
            onChanged: (type) {
              if (type != null && type != category) onChanged(type);
            },
          ),
        if (category == 'invest') ...[
          if (!productOnly) const SizedBox(height: K.s3),
          SheetSelectField<String>(
            key: ValueKey(('investment-type', value)),
            value: value,
            labelText: 'Investment type',
            prefixIcon: Icon(accountIcon(value)),
            searchable: true,
            searchHintText: 'Search investment types',
            options: [
              for (final entry in subtypes.entries)
                SheetSelectOption(
                  value: entry.key,
                  label: entry.value,
                  category: _investmentCategory(entry.key),
                  leading: Icon(accountIcon(entry.key), size: 18),
                ),
            ],
            onChanged: (type) {
              if (type != null) onChanged(type);
            },
          ),
        ],
      ],
    );
  }
}

/// The broad account types as tiles on the form's coloured header.
class AccountTypeTiles extends StatelessWidget {
  const AccountTypeTiles({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// An account type or one of the investment products.
  final String value;
  final ValueChanged<String> onChanged;

  static const _types = {
    'bank': 'Bank',
    'cash': 'Cash',
    'invest': 'Investment',
    'card': 'Credit card',
    'loan': 'Loan',
  };

  static const _colors = {
    'bank': Color(0xff0b4da2),
    'cash': Color(0xff8a5a12),
    'invest': Color(0xff1f6b4a),
    'card': Color(0xff9c3a12),
    'loan': Color(0xff8c2f55),
  };

  static String _broad(String type) =>
      _types.containsKey(type) ? type : 'invest';

  /// The colour a form for [type] opens in.
  static Color colorOf(String type) => _colors[_broad(type)]!;

  @override
  Widget build(BuildContext context) {
    final chosen = _broad(value);
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final tiles = [
      for (final MapEntry(key: type, value: label) in _types.entries)
        Semantics(
          button: true,
          selected: type == chosen,
          child: PressInk(
            borderRadius: BorderRadius.circular(K.s3),
            onTap: () {
              if (type == chosen) return;
              HapticFeedback.selectionClick();
              onChanged(type);
            },
            child: AnimatedContainer(
              duration: snapDurationOf(context),
              width: large ? 116 : null,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 3),
              decoration: BoxDecoration(
                color: type == chosen ? K.onTint : K.onTintTrack,
                borderRadius: BorderRadius.circular(K.s3),
              ),
              child: Column(
                children: [
                  Icon(
                    accountIcon(type),
                    size: 24,
                    color: type == chosen ? context.tint : K.onTint,
                  ),
                  const SizedBox(height: 5),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: K.label.copyWith(
                        fontSize: 12.5,
                        color: type == chosen ? context.tint : K.onTint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
    return Material(
      type: MaterialType.transparency,
      child: large
          ? Wrap(spacing: K.s2, runSpacing: K.s2, children: tiles)
          : Row(
              spacing: 6,
              children: [for (final tile in tiles) Expanded(child: tile)],
            ),
    );
  }
}
