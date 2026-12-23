import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'press_scale.dart';

/// One sliding selection surface and accessible 48-point segments.
class Segmented<T> extends StatefulWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  State<Segmented<T>> createState() => _SegmentedState<T>();
}

class _SegmentedState<T> extends State<Segmented<T>>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: _target,
  );
  bool _reduced = false;

  double get _target {
    final count = widget.options.length;
    if (count < 2) return 0;
    final index = widget.options.keys.toList().indexOf(widget.value);
    return index < 0 ? -1 : -1 + 2 * index / (count - 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _position.value = _target;
  }

  @override
  void didUpdateWidget(covariant Segmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value &&
        listEquals(
          oldWidget.options.keys.toList(),
          widget.options.keys.toList(),
        )) {
      return;
    }
    if (_reduced) {
      _position.value = _target;
    } else {
      _position.animateWith(
        SpringSimulation(
          controlSpring,
          _position.value,
          _target,
          _position.velocity,
          tolerance: controlTolerance,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: K.hover,
        borderRadius: BorderRadius.circular(K.rMd),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _position,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: K.pick(const Color(0xff3a404d), K.surface),
                    borderRadius: BorderRadius.all(Radius.circular(K.rSm)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x14141c18),
                        blurRadius: 5,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                builder: (context, child) => Align(
                  alignment: Alignment(_position.value.clamp(-1.0, 1.0), 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / widget.options.length,
                    heightFactor: 1,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final entry in widget.options.entries)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: entry.key == widget.value,
                    child: Material(
                      type: MaterialType.transparency,
                      child: PressInk(
                        borderRadius: BorderRadius.circular(K.rSm),
                        onTap: () {
                          if (entry.key == widget.value) return;
                          HapticFeedback.selectionClick();
                          widget.onChanged(entry.key);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 6,
                          ),
                          alignment: Alignment.center,
                          child: AnimatedDefaultTextStyle(
                            duration: kSnapDuration,
                            curve: Curves.ease,
                            textAlign: TextAlign.center,
                            style: K.title.copyWith(
                              color: entry.key == widget.value
                                  ? K.text
                                  : K.muted,
                            ),
                            child: Text(entry.value),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
