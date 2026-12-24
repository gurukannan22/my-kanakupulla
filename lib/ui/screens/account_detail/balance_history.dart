part of 'account_detail_screen.dart';

class _BalanceHistory extends StatelessWidget {
  const _BalanceHistory({required this.points, this.putIn});

  final List<(DateTime, int)> points;

  /// For an investment, the owner's own money in it at each of [points].
  final List<(DateTime, int)>? putIn;

  @override
  Widget build(BuildContext context) {
    final start = points.first;
    final end = points.last;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(money(end.$2, showPaise: true), style: K.h3),
          if (putIn != null) ...[
            const SizedBox(height: K.s2),
            Wrap(
              spacing: K.s4,
              runSpacing: K.s1,
              children: [
                ChartKey('Worth', context.tintInk),
                ChartKey('Money put in', K.muted, dashed: true),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Semantics(
            image: true,
            label:
                'Balance history from ${money(start.$2, showPaise: true)} to ${money(end.$2, showPaise: true)}'
                '${putIn == null ? '' : ', with ${money(putIn!.last.$2, showPaise: true)} put in'}',
            child: RepaintBoundary(
              child: SizedBox(
                width: double.infinity,
                height: 112,
                child: CustomPaint(
                  painter: _BalanceHistoryPainter(
                    points,
                    context.tintInk,
                    putIn,
                    K.muted,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 4,
            children: [
              Text(
                '${fullDate(start.$1)} · ${money(start.$2, showPaise: true)}',
                style: K.small,
              ),
              Text(
                fullDate(DateTime(end.$1.year, end.$1.month, end.$1.day - 1)),
                style: K.small,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BalanceHistoryPainter extends CustomPainter {
  const _BalanceHistoryPainter(
    this.points,
    this.color,
    this.putIn,
    this.putInColor,
  );
  final Color color, putInColor;
  final List<(DateTime, int)>? putIn;

  final List<(DateTime, int)> points;

  @override
  void paint(Canvas canvas, Size size) {
    final amounts = [
      for (final p in [...points, ...?putIn]) p.$2,
    ];
    final low = amounts.reduce(math.min), high = amounts.reduce(math.max);
    final start = points.first.$1;
    final duration = points.last.$1.difference(start).inMicroseconds;
    double yFor(int amount) =>
        size.height *
        (high == low ? .5 : .9 - .8 * (amount - low) / (high - low));

    Path steps(List<(DateTime, int)> points) {
      var y = yFor(points.first.$2);
      final line = Path()..moveTo(0, y);
      for (final (date, amount) in points.skip(1)) {
        final x = size.width * date.difference(start).inMicroseconds / duration;
        line.lineTo(x, y);
        y = yFor(amount);
        line.lineTo(x, y);
      }
      return line;
    }

    final line = steps(points), y = yFor(points.last.$2);
    canvas.drawPath(
      Path.from(line)
        ..lineTo(size.width, y)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = color.withValues(alpha: .12),
    );
    if (putIn != null) {
      final dash = Paint()
        ..color = putInColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      for (final metric in steps(putIn!).computeMetrics()) {
        for (var d = 0.0; d < metric.length; d += 8) {
          canvas.drawPath(metric.extractPath(d, d + 4), dash);
        }
      }
    }
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(Offset(size.width - 3, y), 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BalanceHistoryPainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.putIn != putIn ||
      oldDelegate.color != color;
}
