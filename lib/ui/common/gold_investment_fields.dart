import 'package:flutter/material.dart';

import '../../domain/gold_investment.dart';
import 'calendar_date_field.dart';

class GoldTypeField extends StatelessWidget {
  const GoldTypeField({
    super.key,
    required this.type,
    required this.onChanged,
    required this.personal,
    this.allowUnclassified = false,
  });

  final GoldInvestmentType? type;
  final ValueChanged<GoldInvestmentType?> onChanged;
  final bool personal, allowUnclassified;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    key: ValueKey(type),
    isExpanded: true,
    initialValue: type?.icon ?? (allowUnclassified ? '' : null),
    decoration: const InputDecoration(labelText: 'Gold type'),
    items: [
      if (allowUnclassified)
        const DropdownMenuItem(value: '', child: Text('Gold (unclassified)')),
      for (final option in GoldInvestmentType.values)
        if (personal || option != GoldInvestmentType.offlinePlan)
          DropdownMenuItem(value: option.icon, child: Text(option.label)),
    ],
    onChanged: (value) => onChanged(GoldInvestmentType.fromIcon(value ?? '')),
    validator: (value) =>
        value == null && !allowUnclassified ? 'Choose a gold type' : null,
  );
}

class OfflineGoldPlanFields extends StatelessWidget {
  const OfflineGoldPlanFields({
    super.key,
    required this.details,
    required this.onChanged,
  });

  final OfflineGoldPlanDetails details;
  final ValueChanged<OfflineGoldPlanDetails> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextFormField(
        initialValue: details.jeweller,
        textCapitalization: TextCapitalization.words,
        maxLength: 120,
        decoration: const InputDecoration(
          labelText: 'Jeweller name',
          counterText: '',
        ),
        onChanged: (name) => onChanged(
          OfflineGoldPlanDetails(
            jeweller: name,
            reference: details.reference,
            maturity: details.maturity,
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextFormField(
        initialValue: details.reference,
        maxLength: 120,
        decoration: const InputDecoration(
          labelText: 'Policy or reference number',
          counterText: '',
        ),
        onChanged: (reference) => onChanged(
          OfflineGoldPlanDetails(
            jeweller: details.jeweller,
            reference: reference,
            maturity: details.maturity,
          ),
        ),
      ),
      const SizedBox(height: 12),
      CalendarDateField(
        label: 'Plan maturity date',
        value: details.maturity,
        onSelected: (date) => onChanged(
          OfflineGoldPlanDetails(
            jeweller: details.jeweller,
            reference: details.reference,
            maturity: date,
          ),
        ),
        onClear: () => onChanged(
          OfflineGoldPlanDetails(
            jeweller: details.jeweller,
            reference: details.reference,
          ),
        ),
      ),
    ],
  );
}
