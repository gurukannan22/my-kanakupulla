import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../common/page_tint.dart';
import '../../common/header_block.dart';
import '../../../domain/statistics.dart';
import '../../common/control_animation.dart';
import '../../theme.dart';

/// Chart colours, checked for contrast and colour blindness in both themes.
abstract final class ChartColors {
  static Color get moneyIn =>
      K.pick(const Color(0xff2f9e83), const Color(0xff1e8a6a));
  static Color get moneyOut =>
      K.pick(const Color(0xffdd7830), const Color(0xffd36a1c));

  /// Three parts of one whole, always in this order.
  static Color get first =>
      K.pick(const Color(0xff6a4fb0), const Color(0xff9d86e0));
  static Color get second =>
      K.pick(const Color(0xff00a888), const Color(0xff1e8a6a));
  static Color get third => moneyOut;
}

/// One place on the time axis: [short] under the chart, [full] when picked.
/// [tiny] replaces [short] where there is little room.
typedef StatSlot = ({String short, String? tiny, String full});

class StatSeries {
  const StatSeries(
    this.name,
    this.color,
    this.values, {
    this.dashed = false,
    this.below = false,
  });
  final String name;
  final Color color;

  /// May be shorter than the axis when a period has not finished.
  final List<int> values;
  final bool dashed;

  /// Drawn downwards from zero, so money out faces money in.
  final bool below;

  int drawn(int i) => below ? -values[i] : values[i];
}

/// Values over time as bars or lines on one axis. Tap or drag to pick a slot;
/// tapping it again goes back to the whole period.
class StatChart extends StatelessWidget {
  const StatChart({
    super.key,
    required this.slots,
    required this.series,
    required this.selected,
    required this.onSelected,
    this.bars = false,
    this.fromZero = false,
    this.eachLabel = false,
    this.height = 148,
  });
  final List<StatSlot> slots;
  final List<StatSeries> series;
  final int? selected;
  final ValueChanged<int?> onSelected;
  final bool bars, fromZero, eachLabel;
  final double height;

  ({int low, int high}) get _axis {
    final values = [
      for (final s in series)
        for (var i = 0; i < s.values.length; i++) s.drawn(i),
    ];
    if (values.isEmpty) return (low: 0, high: 100);
    if (!bars && !fromZero) return axisRange(values);
    final least = values.reduce(math.min), most = values.reduce(math.max);
    return (
      low: least < 0 ? -axisTop(-least) : 0,
      high: most > 0 || least >= 0 ? axisTop(most) : 0,
    );
  }

  String _spoken(int i) => [
    slots[i].full,
    for (final s in series)
      if (i < s.values.length) '${s.name} ${money(s.values[i])}',
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final (:low, :high) = _axis;
    // On the coloured top everything is drawn in white.
    final header = OnHeader.of(context);
    final quiet = header ? K.small.copyWith(color: K.onTintMuted) : K.small;
    final series = header
        ? [
            for (final s in this.series)
              StatSeries(
                s.name,
                K.onTint,
                s.values,
                dashed: s.dashed,
                below: s.below,
              ),
          ]
        : this.series;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final last = slots.length - 1;
    final at = selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (series.length > 1) ...[
          Wrap(
            spacing: K.s4,
            runSpacing: K.s1,
            children: [
              for (final s in series)
                ChartKey(s.name, s.color, dashed: s.dashed),
            ],
          ),
          const SizedBox(height: K.s3),
        ],
        ExcludeSemantics(child: Text(shortRupees(high), style: quiet)),
        const SizedBox(height: K.s1),
        SizedBox(
          height: height,
          child: LayoutBuilder(
            builder: (context, box) {
              int slot(Offset p) =>
                  (p.dx / box.maxWidth * slots.length).floor().clamp(0, last);
              return Semantics(
                label: 'Chart of ${series.map((s) => s.name).join(', ')}',
                value: at == null ? 'Whole period' : _spoken(at),
                increasedValue: at == null || at < last
                    ? _spoken(at == null ? 0 : at + 1)
                    : null,
                decreasedValue: at == null
                    ? _spoken(last)
                    : at > 0
                    ? _spoken(at - 1)
                    : null,
                onIncrease: at == null || at < last
                    ? () => onSelected(at == null ? 0 : at + 1)
                    : null,
                onDecrease: at == null || at > 0
                    ? () => onSelected(at == null ? last : at - 1)
                    : null,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    final i = slot(d.localPosition);
                    onSelected(i == selected ? null : i);
                  },
                  onHorizontalDragUpdate: (d) {
                    final i = slot(d.localPosition);
                    if (i != selected) onSelected(i);
                  },
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: reduced ? 1 : 0, end: 1),
                      duration: const Duration(milliseconds: 280),
                      curve: kEnterCurve,
                      builder: (_, progress, _) => CustomPaint(
                        size: Size.infinite,
                        painter: _ChartPainter(
                          slots: slots.length,
                          series: series,
                          low: low,
                          high: high,
                          selected: at,
                          progress: progress,
                          bars: bars,
                          grid: header ? K.onTintFill : K.divider,
                          base: header ? K.onTintFill : K.border,
                          mark: header ? K.onTintFill : K.soft,
                          guide: header ? K.onTintMuted : K.outline,
                          surface: header ? context.tint : K.canvas,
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
        if (low != 0) ...[
          ExcludeSemantics(
            child: Text(
              shortRupees(series.any((s) => s.below) ? -low : low),
              style: quiet,
            ),
          ),
          const SizedBox(height: K.s1),
        ],
        ExcludeSemantics(child: _labels(quiet, header)),
      ],
    );
  }

  Widget _labels(TextStyle quiet, bool header) {
    if (eachLabel || slots.length <= 7) {
      return Row(
        children: [
          for (final (i, s) in slots.indexed)
            Expanded(
              child: _SlotLabel(
                s,
                selected: i == selected,
                style: quiet,
                strong: header ? K.onTint : K.text,
              ),
            ),
        ],
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final i in [0, slots.length ~/ 2, slots.length - 1])
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(slots[i].short, style: quiet),
            ),
          ),
      ],
    );
  }
}

class _SlotLabel extends StatelessWidget {
  const _SlotLabel(
    this.slot, {
    required this.selected,
    required this.style,
    required this.strong,
  });
  final TextStyle style;
  final Color strong;
  final StatSlot slot;
  final bool selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final narrow =
          box.maxWidth < MediaQuery.textScalerOf(context).scale(12) * 2.2;
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          narrow ? slot.tiny ?? slot.short : slot.short,
          style: selected
              ? style.copyWith(color: strong, fontWeight: FontWeight.w700)
              : style,
        ),
      );
    },
  );
}

class _ChartPainter extends CustomPainter {
  const _ChartPainter({
    required this.slots,
    required this.series,
    required this.low,
    required this.high,
    required this.selected,
    required this.progress,
    required this.bars,
    required this.grid,
    required this.base,
    required this.mark,
    required this.guide,
    required this.surface,
  });
  final int slots, low, high;
  final List<StatSeries> series;
  final int? selected;
  final double progress;
  final bool bars;
  final Color grid, base, mark, guide, surface;

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / slots;
    double y(num v) => size.height * (1 - (v - low) / (high - low));
    final line = Paint()..strokeWidth = 1;
    if (bars && selected != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(slot * selected!, 0, slot, size.height),
          Radius.circular(math.min(K.rSm, slot / 2)),
        ),
        Paint()..color = mark,
      );
    }
    for (final at in [0.0, size.height / 2, size.height]) {
      canvas.drawLine(
        Offset(0, at),
        Offset(size.width, at),
        line..color = grid,
      );
    }
    if (low <= 0 && high >= 0) {
      canvas.drawLine(
        Offset(0, y(0)),
        Offset(size.width, y(0)),
        line..color = base,
      );
    }
    bars ? _paintBars(canvas, slot, y) : _paintLines(canvas, size, slot, y);
  }

  void _paintBars(Canvas canvas, double slot, double Function(num) y) {
    const gap = 2.0;
    final widest = slots <= 8 ? 30.0 : 14.0;
    // Facing bars share a column; others stand side by side.
    final facing = series.any((s) => s.below);
    final across = facing ? 1 : series.length;
    final width = ((slot - 3 - gap * (across - 1)) / across).clamp(2.0, widest);
    final group = width * across + gap * (across - 1);
    for (final (at, s) in series.indexed) {
      final n = facing ? 0 : at;
      for (var i = 0; i < s.values.length; i++) {
        final v = s.drawn(i);
        if (v == 0) continue;
        final left = slot * (i + .5) - group / 2 + n * (width + gap);
        // A small amount still shows as a sliver.
        final reach = math.max(2.0, (y(v) - y(0)).abs() * progress);
        final round = Radius.circular(math.min(K.rBar, width / 2));
        final up = v > 0;
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(left, up ? y(0) - reach : y(0), width, reach),
            topLeft: up ? round : Radius.zero,
            topRight: up ? round : Radius.zero,
            bottomLeft: up ? Radius.zero : round,
            bottomRight: up ? Radius.zero : round,
          ),
          Paint()..color = s.color,
        );
      }
    }
  }

  void _paintLines(
    Canvas canvas,
    Size size,
    double slot,
    double Function(num) y,
  ) {
    Offset point(StatSeries s, int i) => Offset(slot * (i + .5), y(s.drawn(i)));
    if (selected != null) {
      final x = slot * (selected! + .5);
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = guide
          ..strokeWidth = 1,
      );
    }
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(-8, -8, size.width * progress + 8, size.height + 8),
    );
    // The first series is the one being read, so it is drawn on top.
    for (final s in series.reversed) {
      if (s.values.isEmpty) continue;
      final paint = Paint()
        ..color = s.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;
      final path = Path()..moveTo(point(s, 0).dx, point(s, 0).dy);
      for (var i = 1; i < s.values.length; i++) {
        path.lineTo(point(s, i).dx, point(s, i).dy);
      }
      if (s == series.first && !s.dashed) {
        final end = point(s, s.values.length - 1);
        final floor = low < 0 && high > 0 ? y(0) : size.height;
        canvas.drawPath(
          Path.from(path)
            ..lineTo(end.dx, floor)
            ..lineTo(point(s, 0).dx, floor)
            ..close(),
          Paint()..color = s.color.withValues(alpha: .16),
        );
      }
      if (s.dashed) {
        for (final metric in path.computeMetrics()) {
          for (var d = 0.0; d < metric.length; d += 8) {
            canvas.drawPath(metric.extractPath(d, d + 4), paint);
          }
        }
      } else {
        canvas.drawPath(path, paint);
      }
      final dot = selected ?? s.values.length - 1;
      if (dot < s.values.length && (selected != null || s == series.first)) {
        canvas.drawCircle(point(s, dot), 6, Paint()..color = surface);
        canvas.drawCircle(point(s, dot), 4, Paint()..color = s.color);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.series != series ||
      old.selected != selected ||
      old.progress != progress ||
      old.surface != surface;
}

/// A coloured dot, or a short dashed line, with its name.
class ChartKey extends StatelessWidget {
  const ChartKey(this.label, this.color, {super.key, this.dashed = false});
  final String label;
  final Color color;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    Widget mark(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(K.rBar),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (dashed) ...[
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            mark(4, 3),
          ],
        ] else
          mark(10, 10),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: OnHeader.of(context)
                ? K.label.copyWith(color: K.onTint)
                : K.label,
          ),
        ),
      ],
    );
  }
}

/// A change as a bar from a line in the middle: more to the right, less to the
/// left. The figure beside it says the same with a sign.
class StatDelta extends StatelessWidget {
  const StatDelta(this.part, this.color, {super.key});

  /// From -1 to 1, as a part of the largest change shown.
  final double part;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 12,
      child: SpringValue(
        value: part.clamp(-1.0, 1.0),
        builder: (_, value, _) => CustomPaint(
          size: Size.infinite,
          painter: _DeltaPainter(value, color, K.track, K.outline),
        ),
      ),
    ),
  );
}

class _DeltaPainter extends CustomPainter {
  const _DeltaPainter(this.part, this.color, this.track, this.zero);
  final double part;
  final Color color, track, zero;

  @override
  void paint(Canvas canvas, Size size) {
    const bar = 8.0;
    final top = (size.height - bar) / 2, middle = size.width / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, top, size.width, bar),
        const Radius.circular(bar / 2),
      ),
      Paint()..color = track,
    );
    if (part != 0) {
      // A small change still shows as a sliver.
      final reach = math.min(middle, math.max(3.0, middle * part.abs()));
      final end = Radius.circular(math.min(bar / 2, reach));
      final up = part > 0;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(up ? middle : middle - reach, top, reach, bar),
          topLeft: up ? Radius.zero : end,
          bottomLeft: up ? Radius.zero : end,
          topRight: up ? end : Radius.zero,
          bottomRight: up ? end : Radius.zero,
        ),
        Paint()..color = color,
      );
    }
    canvas.drawRect(
      Rect.fromLTWH(middle - 1, 0, 2, size.height),
      Paint()..color = zero,
    );
  }

  @override
  bool shouldRepaint(_DeltaPainter old) =>
      old.part != part || old.color != color || old.track != track;
}

/// One share of a whole as a ring, with the percentage in the middle.
class StatRing extends StatelessWidget {
  const StatRing({
    super.key,
    required this.percent,
    required this.color,
    required this.label,
  });
  final int percent;
  final Color color;

  /// What the percentage is of, for a screen reader.
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label, $percent percent',
    excludeSemantics: true,
    child: SizedBox.square(
      dimension: 116,
      child: SpringValue(
        value: (percent / 100).clamp(0.0, 1.0),
        builder: (_, value, _) => CustomPaint(
          painter: _RingPainter(value.clamp(0.0, 1.0), color, K.track),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('$percent%', style: K.h2),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.part, this.color, this.track);
  final double part;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    const width = 12.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final box = (Offset.zero & size).deflate(width / 2);
    canvas.drawArc(box, 0, math.pi * 2, false, paint..color = track);
    if (part <= 0) return;
    canvas.drawArc(
      box,
      -math.pi / 2,
      math.pi * 2 * part,
      false,
      paint
        ..color = color
        ..strokeCap = part < 1 ? StrokeCap.round : StrokeCap.butt,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.part != part || old.color != color || old.track != track;
}

/// Parts of one whole in a single bar, with a gap between them.
class StatStrip extends StatelessWidget {
  const StatStrip(this.parts, {super.key});
  final List<({int amount, Color color})> parts;

  @override
  Widget build(BuildContext context) {
    final shown = parts.where((p) => p.amount > 0).toList();
    final total = shown.fold(0, (sum, p) => sum + p.amount);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 22,
          child: Row(
            spacing: 3,
            children: [
              for (final p in shown)
                Expanded(
                  flex: math.max(1, p.amount * 1000 ~/ total),
                  child: ColoredBox(
                    color: p.color,
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
