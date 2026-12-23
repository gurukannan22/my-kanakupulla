import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'press_scale.dart';

/// Horizontal Liquid Glass capsule filter chips.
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
                    color: o == selected
                        ? K.pick(const Color(0xff3a3a3a), K.navy)
                        : K.soft,
                    borderRadius: BorderRadius.circular(K.rPill),
                    border: Border.all(
                      color: o == selected ? K.button : K.border,
                      width: 1,
                    ),
                    boxShadow: o == selected
                        ? const [
                            BoxShadow(
                              color: Color(0x1013281d),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    o,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: o == selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: o == selected ? K.text : K.muted,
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
