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
  Widget build(BuildContext context) => InputDecorator(
    isFocused: _focused,
    decoration: InputDecoration(
      labelText: widget.label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      helperText: widget.helperText,
      helperMaxLines: 4,
      contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 4),
    ),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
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
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.value,
                            style: Theme.of(context).textTheme.bodyLarge,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Icon(Icons.calendar_today_outlined, size: 20),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.onClear != null)
          IconButton(
            tooltip:
                widget.clearTooltip ?? 'Clear ${widget.label.toLowerCase()}',
            onPressed: widget.onClear,
            icon: const Icon(Icons.clear),
          ),
      ],
    ),
  );
}
