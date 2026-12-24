import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/money.dart';

/// Groups a typed rupee amount as you type: 1250000.5 shows as 12,50,000.5.
/// Returns null when [raw] is not a plausible amount (the edit is rejected).
String? groupAmountText(String raw) {
  final digits = raw.replaceAll(',', '');
  if (!_editableAmount.hasMatch(digits)) return null;
  final decimal = digits.indexOf('.');
  final whole = decimal < 0 ? digits : digits.substring(0, decimal);
  final fraction = decimal < 0 ? '' : digits.substring(decimal);
  final head = whole.isEmpty && fraction.isNotEmpty
      ? '0'
      : groupIndianDigits(whole);
  return '$head$fraction';
}

/// Paise as text for an amount field, without needless zeros.
String rupeeInput(int paise) =>
    paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

final _editableAmount = RegExp(r'^\d{0,9}(?:\.\d{0,2})?$');

/// Groups a typed rupee amount as you type, keeping the cursor after the same
/// digit it was on before grouping.
class IndianAmountFormatter extends TextInputFormatter {
  const IndianAmountFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!newValue.composing.isCollapsed) return newValue;
    final formatted = groupAmountText(newValue.text);
    // Text that is not grouped (such as three decimals) is kept so the field's
    // validator can explain what is wrong.
    if (formatted == null) return newValue;
    final cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset
        : newValue.text.length;
    // Count the digits and dot before the cursor, then find the same count in
    // the grouped text, so separators never push the cursor onto a comma.
    final before = newValue.text
        .substring(0, cursor.clamp(0, newValue.text.length))
        .replaceAll(',', '');
    // A typed leading dot gains a '0' in front, which shifts the cursor.
    final leadingZero = before.startsWith('.');
    var seen = before.length + (leadingZero ? 1 : 0);
    var position = 0;
    while (seen > 0 && position < formatted.length) {
      if (formatted[position] != ',') seen--;
      position++;
    }
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: position),
    );
  }
}

/// Validator for a required rupee amount that must be greater than zero.
String? Function(String?) positiveRupees([
  String message = 'Enter a positive amount',
]) =>
    (value) => parseRupees(value ?? '') == null ? message : null;

/// The one amount input for rupee fields. It groups digits in Indian style,
/// shows the amount in words below the field, and keeps the ₹ prefix.
///
/// Pass [controller] to share a text controller, or [initialValue] for a field
/// that only reports changes through [onChanged]. Set [rupees] to false for
/// amounts that are not INR (such as grams), which turns off the prefix,
/// grouping and words.
class AmountField extends StatefulWidget {
  const AmountField({
    super.key,
    required this.labelText,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.onFieldSubmitted,
    this.validator,
    this.errorText,
    this.helperText,
    this.rupees = true,
    this.enabled = true,
    this.autofocus = false,
    this.selectAllOnFocus = false,
    this.textInputAction,
  }) : assert(controller == null || initialValue == null);

  final String labelText;
  final TextEditingController? controller;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldValidator<String>? validator;
  final String? errorText;

  /// Shown below the field when no words are available, such as an optional
  /// hint.
  final String? helperText;
  final bool rupees;
  final bool enabled;
  final bool autofocus;
  final bool selectAllOnFocus;
  final TextInputAction? textInputAction;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  TextEditingController? _own;

  TextEditingController get _controller =>
      widget.controller ?? (_own ??= TextEditingController());

  @override
  void initState() {
    super.initState();
    if (widget.initialValue != null) {
      final start = widget.initialValue!;
      _controller.text = widget.rupees
          ? (groupAmountText(start) ?? start)
          : start;
    } else if (widget.rupees && _controller.text.isNotEmpty) {
      _controller.text = groupAmountText(_controller.text) ?? _controller.text;
    }
    _controller.addListener(_refresh);
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    _own?.dispose();
    super.dispose();
  }

  void _refresh() => setState(() {});

  @override
  Widget build(BuildContext context) {
    final words = widget.rupees ? amountWordsFor(_controller.text) : null;
    return TextFormField(
      controller: _controller,
      enabled: widget.enabled,
      autofocus: widget.autofocus,
      selectAllOnFocus: widget.selectAllOnFocus,
      textInputAction: widget.textInputAction,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: widget.rupees ? const [IndianAmountFormatter()] : null,
      onChanged: widget.onChanged,
      onFieldSubmitted: widget.onFieldSubmitted,
      validator: widget.validator,
      decoration: InputDecoration(
        labelText: widget.labelText,
        prefixText: widget.rupees ? '₹ ' : null,
        errorText: widget.errorText,
        errorMaxLines: 3,
        helperText: words ?? widget.helperText,
        helperMaxLines: 4,
      ),
    );
  }
}
