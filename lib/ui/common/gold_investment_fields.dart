import 'package:flutter/material.dart';

import '../../domain/gold_investment.dart';
import '../../domain/gold_plan_jewellers.dart';
import '../theme.dart';
import 'calendar_date_field.dart';
import 'jeweller_picker.dart';
import 'ledger_icons.dart';
import 'sheet_select_field.dart';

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
  Widget build(BuildContext context) => SheetSelectField<String>(
    key: ValueKey(type),
    value: type?.icon ?? (allowUnclassified ? '' : null),
    labelText: 'Gold type',
    searchable: false,
    options: [
      if (allowUnclassified)
        const SheetSelectOption(
          value: '',
          label: 'Gold (unclassified)',
          leading: Icon(Icons.diamond_outlined, size: 18),
        ),
      for (final option in GoldInvestmentType.values)
        if (personal ||
            (option != GoldInvestmentType.offlinePlan &&
                option != GoldInvestmentType.physical))
          SheetSelectOption(
            value: option.icon,
            label: option.label,
            leading: Icon(goldTypeIcon(option), size: 18),
          ),
    ],
    onChanged: (value) => onChanged(GoldInvestmentType.fromIcon(value ?? '')),
    validator: (value) =>
        value == null && !allowUnclassified ? 'Choose a gold type' : null,
  );
}

class OfflineGoldPlanFields extends StatefulWidget {
  const OfflineGoldPlanFields({
    super.key,
    required this.details,
    required this.onChanged,
  });

  final OfflineGoldPlanDetails details;
  final ValueChanged<OfflineGoldPlanDetails> onChanged;

  @override
  State<OfflineGoldPlanFields> createState() => _OfflineGoldPlanFieldsState();
}

class _OfflineGoldPlanFieldsState extends State<OfflineGoldPlanFields> {
  late final name = TextEditingController(text: widget.details.jeweller);

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void update({
    String? jeweller,
    String? scheme,
    String? planType,
    String? reference,
    DateTime? maturity,
    bool clearDate = false,
  }) {
    final old = widget.details;
    final changed = jeweller != null && old.jeweller != jeweller;
    widget.onChanged(
      OfflineGoldPlanDetails(
        jeweller: jeweller ?? old.jeweller,
        scheme: changed ? '' : scheme ?? old.scheme,
        planType: changed ? '' : planType ?? old.planType,
        reference: reference ?? old.reference,
        maturity: clearDate ? null : maturity ?? old.maturity,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = widget.details;
    final jeweller = goldPlanJewellers
        .where((j) => j.name == details.jeweller)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: name,
          textCapitalization: TextCapitalization.words,
          maxLength: 120,
          decoration: InputDecoration(
            labelText: 'Jeweller name',
            counterText: '',
            suffixIcon: IconButton(
              tooltip: 'Browse jewellers',
              icon: const Icon(Icons.search),
              onPressed: () async {
                final selected = await showJewellerPicker(context);
                if (selected == null || !mounted) return;
                name.text = selected;
                update(jeweller: selected);
              },
            ),
          ),
          onChanged: (v) => update(jeweller: v),
        ),
        if (jeweller != null) ...[
          Text(
            '${jeweller.region} · ${Uri.parse(jeweller.website).host}',
            style: K.small,
          ),
          for (final (label, value, options, setter) in [
            (
              'Scheme',
              details.scheme,
              jeweller.plans,
              (String v) => update(scheme: v),
            ),
            (
              'Plan type',
              details.planType,
              jeweller.types,
              (String v) => update(planType: v),
            ),
          ]) ...[
            const SizedBox(height: K.s3),
            SheetSelectField<String>(
              key: ValueKey((jeweller.name, label, value)),
              value: value,
              labelText: label,
              options: [
                const SheetSelectOption(value: '', label: 'Unspecified'),
                for (final option in {...options, if (value.isNotEmpty) value})
                  SheetSelectOption(value: option, label: option),
              ],
              onChanged: (v) => setter(v ?? ''),
            ),
          ],
        ],
        const SizedBox(height: K.s3),
        TextFormField(
          initialValue: details.reference,
          maxLength: 120,
          decoration: const InputDecoration(
            labelText: 'Policy or reference number',
            counterText: '',
          ),
          onChanged: (v) => update(reference: v),
        ),
        const SizedBox(height: K.s3),
        CalendarDateField(
          label: 'Plan maturity date',
          value: details.maturity,
          onSelected: (v) => update(maturity: v),
          onClear: () => update(clearDate: true),
        ),
      ],
    );
  }
}
