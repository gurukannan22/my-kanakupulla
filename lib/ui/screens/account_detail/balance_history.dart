part of 'account_detail_screen.dart';

class _BalanceHistory extends StatelessWidget {
  const _BalanceHistory({required this.points});

  final List<(DateTime, int)> points;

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
          const SizedBox(height: 10),
          Semantics(
            image: true,
            label:
                'Balance history from ${money(start.$2, showPaise: true)} to ${money(end.$2, showPaise: true)}',
            child: RepaintBoundary(
              child: SizedBox(
                width: double.infinity,
                height: 112,
                child: CustomPaint(
                  painter: _BalanceHistoryPainter(points, context.tintInk),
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
  const _BalanceHistoryPainter(this.points, this.color);
  final Color color;

  final List<(DateTime, int)> points;

  @override
  void paint(Canvas canvas, Size size) {
    final low = points.map((point) => point.$2).reduce(math.min);
    final high = points.map((point) => point.$2).reduce(math.max);
    final start = points.first.$1;
    final duration = points.last.$1.difference(start).inMicroseconds;
    double yFor(int amount) =>
        size.height *
        (high == low ? .5 : .9 - .8 * (amount - low) / (high - low));

    var y = yFor(points.first.$2);
    final line = Path()..moveTo(0, y);
    for (final (date, amount) in points.skip(1)) {
      final x = size.width * date.difference(start).inMicroseconds / duration;
      line.lineTo(x, y);
      y = yFor(amount);
      line.lineTo(x, y);
    }
    canvas.drawPath(
      Path.from(line)
        ..lineTo(size.width, y)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = color.withValues(alpha: .12),
    );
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
      oldDelegate.points != points || oldDelegate.color != color;
}
