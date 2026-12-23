import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'press_scale.dart';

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
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final o in options)
            Semantics(
              button: true,
              selected: o == selected,
              child: PressInk(
                borderRadius: BorderRadius.circular(K.rPill),
                onTap: () {
                  if (o == selected) return;
                  HapticFeedback.selectionClick();
                  onSelected(o);
                },
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Center(
                      child: AnimatedContainer(
                        duration: reduced ? Duration.zero : kSnapDuration,
                        curve: kSnapCurve,
                        height: 32,
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: o == selected ? K.navy : K.surface,
                          borderRadius: BorderRadius.circular(K.rPill),
                          border: Border.all(
                            color: o == selected ? K.button : K.border,
                          ),
                        ),
                        child: AnimatedDefaultTextStyle(
                          duration: kSnapDuration,
                          curve: Curves.ease,
                          style: K.small.copyWith(
                            fontWeight: o == selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: o == selected ? K.text : K.muted,
                          ),
                          child: Text(o),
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
}
