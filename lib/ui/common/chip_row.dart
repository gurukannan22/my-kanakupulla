import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'page_tint.dart';
import 'press_scale.dart';

/// Filter chips in one row that scrolls sideways.
class ChipRow extends StatelessWidget {
  const ChipRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Semantics(
              button: true,
              selected: o == selected,
              child: PressInk(
                borderRadius: BorderRadius.circular(K.rPill),
                onTap: () {
                  if (o != selected) HapticFeedback.selectionClick();
                  onSelected(o);
                },
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: o == selected ? context.tint : K.soft,
                    borderRadius: BorderRadius.circular(K.rPill),
                  ),
                  child: Text(
                    o,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: o == selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: o == selected ? K.onTint : K.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
