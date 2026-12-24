import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'header_block.dart';
import 'page_tint.dart';
import 'press_scale.dart';

/// One row of 40px pill choices inside 48px touch targets; scrolls sideways.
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
    final header = OnHeader.of(context);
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
                  height: 48,
                  child: Padding(
                    padding: const EdgeInsets.only(right: K.s2),
                    child: Center(
                      child: AnimatedContainer(
                        duration: reduced ? Duration.zero : kSnapDuration,
                        curve: kSnapCurve,
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: o == selected
                              ? (header ? K.onTint : context.tint)
                              : (header ? K.onTintTrack : K.soft),
                          borderRadius: BorderRadius.circular(K.rPill),
                        ),
                        child: AnimatedDefaultTextStyle(
                          duration: kSnapDuration,
                          curve: Curves.ease,
                          style: K.small.copyWith(
                            fontWeight: o == selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: o == selected
                                ? (header ? context.tint : K.onTint)
                                : (header ? K.onTint : K.text),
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
