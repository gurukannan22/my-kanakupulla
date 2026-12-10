import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../theme.dart';

class NetWorthCard extends ConsumerWidget {
  const NetWorthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final accounts = app.accounts;
    final tx = app.transactions;
    final now = netWorth(accounts, tx);
    final before = netWorth(
      accounts,
      tx.where((t) => t.date.isBefore(app.month)),
    );
    final change = now - before;
    final lastDay = app.month.subtract(const Duration(days: 1));
    final months = [
      for (var i = 5; i >= 0; i--)
        monthShort(DateTime(app.month.year, app.month.month - i).month)
            .toUpperCase(),
    ];
    final balances = [
      for (var i = 5; i >= 0; i--)
        netWorth(
          accounts,
          tx.where(
            (t) => t.date.isBefore(
              DateTime(app.month.year, app.month.month - i + 1),
            ),
          ),
        ),
    ];
    final low = balances.reduce(math.min), high = balances.reduce(math.max);
    final trend = [
      for (final v in balances)
        high == low ? 0.5 : 0.15 + 0.7 * (v - low) / (high - low),
    ];
    final hidden = !app.showBalance;
    final pct = before == 0 ? null : (change * 100 / before.abs()).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('TODAY', style: K.eyebrow),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SnappySwitcher(
                  child: Text(
                    hidden ? '₹ ••••••' : money(now),
                    key: ValueKey((hidden, now)),
                    style: K.h1.copyWith(fontSize: 24),
                  ),
                ),
              ),
            ),
            if (!hidden && pct != null)
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'vs past period',
                      style: K.small,
                      textAlign: TextAlign.end,
                    ),
                    Text(
                      '${pct >= 0 ? '+' : '−'}${pct.abs()}%',
                      style: K.bodyStrong.copyWith(
                        color: pct >= 0 ? K.positive : K.destructive,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        if (!hidden) ...[
          ExcludeSemantics(
            child: RepaintBoundary(
              child: SizedBox(
                height: 110,
                width: double.infinity,
                child: reduced
                    ? CustomPaint(painter: _SparklinePainter(trend, 1))
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 360),
                        curve: kSnapCurve,
                        builder: (_, progress, _) => CustomPaint(
                          painter: _SparklinePainter(trend, progress),
                        ),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          ExcludeSemantics(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final labelWidth =
                    MediaQuery.textScalerOf(context).scale(11) * 3.5;
                final labels =
                    constraints.maxWidth >= labelWidth * months.length
                    ? months
                    : [months.first, months.last];
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final label in labels) Text(label, style: K.small),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Assets minus liabilities · balance on ${dayMonth(lastDay)} '
            '${lastDay.year} was ${money(before)}',
            style: K.small,
          ),
        ] else
          Text('Amounts are hidden.', style: K.small),
      ],
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values, this.progress);
  final List<double> values;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final pts = [
      for (var i = 0; i < values.length; i++)
        Offset(
          size.width * i / (values.length - 1),
          size.height * (1 - values[i]),
        ),
    ];
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final mx = (a.dx + b.dx) / 2;
      path.cubicTo(mx, a.dy, mx, b.dy, b.dx, b.dy);
    }
    final p = progress.clamp(0.0, 1.0);
    if (p < 1.0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width * p + 6, size.height));
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            K.button.withValues(alpha: .35),
            K.button.withValues(alpha: 0),
          ],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = K.button
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    if (p > 0.94) {
      canvas.drawCircle(pts.last, 3.5, Paint()..color = K.button);
    }
    if (p < 1.0) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.values != values || old.progress != progress;
}
