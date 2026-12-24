import 'package:flutter/material.dart';

import '../theme.dart';
import 'press_scale.dart';

/// A visible, keyboard-focusable form control. Clear is a separate action.
class PickerField extends StatefulWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.value,
    required this.onOpen,
    this.helperText,
    this.onClear,
    this.clearTooltip,
  });

  final String label, value;
  final String? helperText, clearTooltip;
  final VoidCallback onOpen;
  final VoidCallback? onClear;

  @override
  State<PickerField> createState() => _PickerFieldState();
}

class _PickerFieldState extends State<PickerField> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: AlignmentDirectional.centerEnd,
    children: [
      Semantics(
        button: true,
        label: widget.label,
        value: widget.value,
        onTap: widget.onOpen,
        child: ExcludeSemantics(
          child: PressInk(
            borderRadius: BorderRadius.circular(K.rSm),
            onFocusChange: (focused) {
              if (mounted) setState(() => _focused = focused);
            },
            onTap: widget.onOpen,
            child: InputDecorator(
              isFocused: _focused,
              decoration: InputDecoration(
                labelText: widget.label,
                floatingLabelBehavior: FloatingLabelBehavior.always,
                helperText: widget.helperText,
                helperMaxLines: 4,
                // The clear button covers the calendar icon's place.
                suffixIcon: widget.onClear != null
                    ? const SizedBox(width: 48)
                    : const Icon(Icons.calendar_today_outlined, size: 20),
              ),
              child: Text(
                widget.value,
                style: Theme.of(context).textTheme.bodyLarge,
              ),
            ),
          ),
        ),
      ),
      if (widget.onClear != null)
        IconButton(
          tooltip: widget.clearTooltip ?? 'Clear ${widget.label.toLowerCase()}',
          onPressed: widget.onClear,
          icon: const Icon(Icons.close_rounded, size: 20),
        ),
    ],
  );
}
