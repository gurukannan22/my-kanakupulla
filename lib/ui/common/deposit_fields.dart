import 'package:flutter/material.dart';

import '../../domain/money.dart';
import '../../domain/planner.dart';
import 'calendar_date_field.dart';

String depositRateText(int rate) {
  final fraction = rate % 100;
  return fraction == 0
      ? '${rate ~/ 100}'
      : '${rate ~/ 100}.${fraction.toString().padLeft(2, '0')}';
}

int? parseDepositRate(String text) {
  final value = text.trim();
  if (!RegExp(r'^\d{1,3}(\.\d{1,2})?$').hasMatch(value)) return null;
  final rate = parseRupees(value, allowZero: true);
  return rate != null && rate <= 10000 ? rate : null;
}

class DepositFields extends StatefulWidget {
  const DepositFields({
    super.key,
    required this.maturity,
    required this.annualRate,
    required this.onMaturity,
    required this.onAnnualRate,
    this.maturityLocked = false,
  });

  final DateTime? maturity;
  final String annualRate;
  final ValueChanged<DateTime?> onMaturity;
  final ValueChanged<String> onAnnualRate;
  final bool maturityLocked;

  @override
  State<DepositFields> createState() => _DepositFieldsState();
}

class _DepositFieldsState extends State<DepositFields> {
  static const _presets = {
    3: '3 months',
    6: '6 months',
    12: '1 year',
    0: 'Custom date',
  };
  late int? _preset = widget.maturity == null ? null : 0;

  void _select(int months) {
    setState(() => _preset = months);
    if (months == 0) return;
    final today = DateUtils.dateOnly(DateTime.now());
    widget.onMaturity(nextMonth(today, months, today.day));
  }

  @override
  Widget build(BuildContext context) {
    final date = widget.maturity;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.maturityLocked)
          Text(
            'Maturity date: ${MaterialLocalizations.of(context).formatMediumDate(date!)}',
          )
        else ...[
          const Text('Maturity date'),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final option in _presets.entries)
                ChoiceChip(
                  label: Text(option.value),
                  selected: _preset == option.key,
                  onSelected: (_) => _select(option.key),
                ),
            ],
          ),
          if (_preset == 0)
            CalendarDateField(
              label: 'Custom maturity date',
              value: date,
              onSelected: widget.onMaturity,
              onClear: () => widget.onMaturity(null),
            )
          else if (date != null)
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Matures ${MaterialLocalizations.of(context).formatMediumDate(date)}',
                  ),
                ),
                IconButton(
                  tooltip: 'Clear maturity date',
                  onPressed: () {
                    setState(() => _preset = null);
                    widget.onMaturity(null);
                  },
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
        ],
        const SizedBox(height: 12),
        TextFormField(
          initialValue: widget.annualRate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Annual interest rate (optional)',
            suffixText: '%',
          ),
          onChanged: widget.onAnnualRate,
          validator: (value) =>
              value != null &&
                  value.trim().isNotEmpty &&
                  parseDepositRate(value) == null
              ? 'Enter a rate from 0 to 100 with up to two decimals'
              : null,
        ),
      ],
    );
  }
}
