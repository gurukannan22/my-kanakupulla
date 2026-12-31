import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/gold_price.dart';
import '../../domain/gold_weight.dart';
import '../theme.dart';
import 'amount_field.dart';
import 'app_services.dart';
import 'book_scope.dart';
import 'sheet_select_field.dart';

/// What a gold form holds while it is open.
class GoldHoldingDraft {
  GoldHoldingDraft([GoldHolding? holding])
    : weight = TextEditingController(
        text: holding == null
            ? ''
            : goldWeight(holding.weightMg).split(' ').first,
      ),
      _purity = holding?.purity;

  final TextEditingController weight;
  GoldPurity? _purity;

  /// The value this form filled in itself, which a new weight may replace.
  String _filled = '';

  /// Digital gold is always 24K. Jewellery, the most common physical gold, is
  /// usually 22K.
  GoldPurity purity({required bool digital}) =>
      digital ? GoldPurity.k24 : _purity ?? GoldPurity.k22;

  GoldHolding? build({required bool digital}) =>
      switch (parseGoldWeight(weight.text)) {
        final mg? => GoldHolding(mg, purity(digital: digital)),
        null => null,
      };

  void dispose() => weight.dispose();
}

/// The weight of a gold holding. With a [value] field it also fills in what
/// that gold is worth at today's price, unless the owner typed a value.
class GoldValueFields extends ConsumerStatefulWidget {
  const GoldValueFields({
    super.key,
    required this.draft,
    required this.digital,
    this.value,
    this.onChanged,
  });
  final GoldHoldingDraft draft;
  final bool digital;
  final TextEditingController? value;
  final VoidCallback? onChanged;

  @override
  ConsumerState<GoldValueFields> createState() => _GoldValueFieldsState();
}

class _GoldValueFieldsState extends ConsumerState<GoldValueFields> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
  }

  @override
  void didUpdateWidget(GoldValueFields old) {
    super.didUpdateWidget(old);
    if (old.digital != widget.digital || old.value != widget.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
    }
  }

  void _fill() {
    if (!mounted) return;
    final value = widget.value;
    if (value == null) return;
    final draft = widget.draft;
    if (value.text.isNotEmpty && value.text != draft._filled) return;
    final price = ref.read(goldPriceProvider).value;
    final holding = draft.build(digital: widget.digital);
    final text = price == null || holding == null
        ? ''
        : groupAmountText(rupeeInput(holding.worthAt(price))) ?? '';
    draft._filled = text;
    if (value.text != text) value.text = text;
  }

  void _changed() {
    setState(_fill);
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.value != null) {
      ref.listen(goldPriceProvider, (_, _) => _fill());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmountField(
          controller: widget.draft.weight,
          rupees: false,
          labelText: 'Weight (g)',
          helperText: 'Optional. The gold only, without stones.',
          onChanged: (_) => _changed(),
          validator: (text) =>
              (text ?? '').trim().isEmpty || parseGoldWeight(text!) != null
              ? null
              : 'Enter a weight like 8 or 2.75',
        ),
        if (!widget.digital) ...[
          const SizedBox(height: 14),
          SheetSelectField<GoldPurity>(
            value: widget.draft.purity(digital: false),
            labelText: 'Purity',
            searchable: false,
            options: [
              for (final purity in GoldPurity.values)
                SheetSelectOption(value: purity, label: purity.label),
            ],
            onChanged: (purity) {
              widget.draft._purity = purity;
              _changed();
            },
          ),
        ],
        if (widget.value != null) ...[
          const SizedBox(height: K.s2),
          GoldPriceLine(physical: !widget.digital),
        ],
      ],
    );
  }
}

/// Today's price for a gram, whose it is and what it leaves out.
class GoldPriceLine extends ConsumerWidget {
  const GoldPriceLine({super.key, this.physical = false, this.saved = false});
  final bool physical;

  /// Whether saved gold follows this price.
  final bool saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(goldPricesProvider) == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
      child: switch (ref.watch(goldPriceProvider)) {
        AsyncValue(value: final price?) => Text(
          '${money(price.sellPaise)} for a gram of 24K. '
          '${price.source} sell price, ${dayMonth(price.at)}, '
          '${TimeOfDay.fromDateTime(price.at).format(context)}. '
          '${physical ? 'A jeweller may pay less.' : 'Your app may pay a little more or less.'}',
          style: K.small,
        ),
        AsyncError() => Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              saved
                  ? 'Could not get the gold price. Your gold keeps its last value.'
                  : 'Could not get the gold price.',
              style: K.small,
            ),
            TextButton(
              onPressed: () => ref.invalidate(goldPriceProvider),
              child: const Text('Try again'),
            ),
          ],
        ),
        _ => Text('Getting the gold price…', style: K.small),
      },
    );
  }
}

/// Keeps weighed gold at today's price while a page that shows it is open.
class GoldUpkeep extends ConsumerWidget {
  const GoldUpkeep({super.key, required this.physical});
  final bool physical;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final price = ref.watch(goldPriceProvider).value;
    if (price != null && app.goldToRevalue(price).isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) app.updateGoldValues(price);
      });
    }
    return GoldPriceLine(physical: physical, saved: true);
  }
}
