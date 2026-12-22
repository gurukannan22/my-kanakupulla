import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../domain/statistics.dart';
import '../../common/control_animation.dart';
import '../../theme.dart';

/// Net worth at each month end. Tap or drag to read a month.
class WorthChart extends StatelessWidget {
  const WorthChart({
    super.key,
    required this.points,
    required this.selected,
    required this.onSelected,
  });
  final List<WorthPoint> points;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final values = [for (final p in points) p.worth];
    final low = values.reduce(math.min), high = values.reduce(math.max);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: Text(shortRupees(high), style: K.small)),
        const SizedBox(height: K.s1),
        SizedBox(
          height: 132,
          child: LayoutBuilder(
            builder: (context, box) {
              void pick(Offset at) {
                final index = (at.dx / box.maxWidth * points.length)
                    .floor()
                    .clamp(0, points.length - 1);
                if (index != selected) onSelected(index);
              }

              return Semantics(
                label:
                    'Net worth, ${monthYear(points[selected].month)}, '
                    '${money(points[selected].worth)}',
                increasedValue: selected < points.length - 1
                    ? monthYear(points[selected + 1].month)
                    : null,
                decreasedValue: selected > 0
                    ? monthYear(points[selected - 1].month)
                    : null,
                value: monthYear(points[selected].month),
                onIncrease: selected < points.length - 1
                    ? () => onSelected(selected + 1)
                    : null,
                onDecrease: selected > 0
                    ? () => onSelected(selected - 1)
                    : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (d) => pick(d.localPosition),
                  onHorizontalDragUpdate: (d) => pick(d.localPosition),
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: reduced ? 1 : 0, end: 1),
                      duration: const Duration(milliseconds: 360),
                      curve: kSnapCurve,
                      builder: (_, progress, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _WorthPainter(
                          values: values,
                          low: low,
                          high: high,
                          selected: selected,
                          progress: progress,
                          line: K.button,
                          surface: K.surface,
                          grid: K.divider,
                          guide: K.outline,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: K.s1),
        ExcludeSemantics(child: Text(shortRupees(low), style: K.small)),
        const SizedBox(height: K.s1),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final (i, p) in points.indexed)
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      points.length > 6
                          ? monthShort(p.month.month).substring(0, 1)
                          : monthShort(p.month.month),
                      style: i == selected
                          ? K.small.copyWith(
                              color: K.text,
                              fontWeight: FontWeight.w700,
                            )
                          : K.small,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WorthPainter extends CustomPainter {
  const _WorthPainter({
    required this.values,
    required this.low,
    required this.high,
    required this.selected,
    required this.progress,
    required this.line,
    required this.surface,
    required this.grid,
    required this.guide,
  });
  final List<int> values;
  final int low, high, selected;
  final double progress;
  final Color line, surface, grid, guide;

  @override
  void paint(Canvas canvas, Size size) {
    final rule = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final y in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), rule);
    }
    // Each month sits in the middle of its label.
    final slot = size.width / values.length;
    double height(int v) => high == low
        ? size.height / 2
        : size.height * (1 - (v - low) / (high - low));
    final points = [
      for (final (i, v) in values.indexed) Offset(slot * (i + .5), height(v)),
    ];
    final at = points[selected];
    canvas.drawLine(
      Offset(at.dx, 0),
      Offset(at.dx, size.height),
      Paint()
        ..color = guide
        ..strokeWidth = 1,
    );
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(-8, -8, size.width * progress + 8, size.height + 8),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(at, 7, Paint()..color = surface);
    canvas.drawCircle(at, 5, Paint()..color = line);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WorthPainter old) =>
      old.values != values ||
      old.selected != selected ||
      old.progress != progress ||
      old.line != line ||
      old.surface != surface;
}
