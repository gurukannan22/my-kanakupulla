import 'package:flutter/material.dart';

import '../theme.dart';

/// One row of 32px pill choices inside 44px touch targets; scrolls sideways.
class PillChoices extends StatelessWidget {
  const PillChoices({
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
          Semantics(
            button: true,
            selected: o == selected,
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => onSelected(o),
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Center(
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 13),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: o == selected
                            ? K.pick(const Color(0xff27344d), K.navy)
                            : K.surface,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: o == selected ? K.button : K.border,
                        ),
                      ),
                      child: Text(
                        o,
                        style: K.small.copyWith(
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
            ),
          ),
      ],
    ),
  );
}
