import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/adaptive_pair.dart';
import '../../common/animated_money.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/page_tint.dart';
import '../../theme.dart';

class NetWorthCard extends ConsumerWidget {
  const NetWorthCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ink = context.tintInk;
    final app = ref.watch(bookStateProvider).controller;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final accounts = app.accounts;
    final tx = recordsToday(app.transactions);
    final now = netWorth(accounts, tx);
    final month = app.month;
    int worthBefore(DateTime day) =>
        netWorth(accounts, tx.where((t) => t.date.isBefore(day)));
    final before = worthBefore(month);
    final change = now - before;
    // Split today's figure so it reads as what you have minus what you owe.
    var owned = 0, owed = 0;
    for (final a in accounts) {
      final bal = netWorth([a], tx);
      if (bal >= 0) {
        owned += bal;
      } else {
        owed -= bal;
      }
    }
    final lastDay = month.subtract(const Duration(days: 1));
    final months = [
      for (var i = 5; i >= 0; i--)
        monthShort(DateTime(month.year, month.month - i).month).toUpperCase(),
    ];
    final balances = [
      for (var i = 5; i >= 0; i--)
        worthBefore(DateTime(month.year, month.month - i + 1)),
    ];
    final trend = trendHeights(balances);
    final hidden = !app.showBalance;
    final pct = before == 0 ? null : (change * 100 / before.abs()).round();
    final figureStyle = K.h1.copyWith(
      fontSize: 28,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: K.s2,
          runSpacing: K.s1,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SnappySwitcher(
                alignment: Alignment.centerLeft,
                child: hidden
                    ? Text(
                        '₹ ••••••',
                        key: const ValueKey(true),
                        style: figureStyle,
                      )
                    : AnimatedMoney(
                        now,
                        key: const ValueKey(false),
                        style: figureStyle,
                        fit: false,
                      ),
              ),
            ),
            if (!hidden && pct != null) ...[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: change >= 0 ? K.badgeGreen.bg : K.badgeRed.bg,
                  borderRadius: BorderRadius.circular(K.rSm),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Text(
                    switch ((change, pct)) {
                      (0, _) => 'No change this month',
                      (_, 0) =>
                        '${change > 0 ? 'Up' : 'Down'} under 1% this month',
                      _ => '${pct > 0 ? '+' : '−'}${pct.abs()}% this month',
                    },
                    style: K.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: change >= 0 ? K.badgeGreen.fg : K.badgeRed.fg,
                    ),
                  ),
                ),
              ),
            ],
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
                    ? CustomPaint(painter: _SparklinePainter(trend, 1, ink))
                    : TweenAnimationBuilder<double>(
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 280),
                        curve: kEnterCurve,
                        builder: (_, progress, _) => CustomPaint(
                          painter: _SparklinePainter(trend, progress, ink),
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
          const SizedBox(height: K.s3),
          _Figure('You have', money(owned)),
          _Figure('You owe', money(owed)),
          // With no change the badge above already says it.
          if (change != 0)
            _Figure('Balance on ${dayMonth(lastDay)}', money(before)),
        ] else
          Text('Amounts are hidden.', style: K.small),
      ],
    );
  }
}

/// One figure under the chart, with its amount at the right edge.
class _Figure extends StatelessWidget {
  const _Figure(this.label, this.amount);
  final String label, amount;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: K.s1),
      child: AdaptivePair(
        primary: Text(label, style: K.body),
        secondary: Text(amount, style: K.bodyStrong),
      ),
    ),
  );
}

/// Where each balance sits in the chart, from 0 (bottom) to 1 (top). The chart
/// spans at least a tenth of the largest balance, so a small change stays a
/// gentle slope instead of filling the whole height.
List<double> trendHeights(List<int> balances) {
  final low = balances.reduce(math.min), high = balances.reduce(math.max);
  final span = math.max(high - low, math.max(high.abs(), low.abs()) / 10);
  if (span == 0) return [for (final _ in balances) 0.5];
  final middle = (high + low) / 2;
  return [for (final v in balances) 0.5 + 0.7 * (v - middle) / span];
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.values, this.progress, this.color);
  final Color color;
  final List<double> values;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = K.divider.withValues(alpha: .75)
      ..strokeWidth = 1;
    for (final y in [size.height * .2, size.height * .55, size.height * .9]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guide);
    }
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
          colors: [color.withValues(alpha: .22), color.withValues(alpha: 0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
    if (p > 0.94) {
      canvas.drawCircle(pts.last, 3.5, Paint()..color = color);
    }
    if (p < 1.0) {
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.values != values || old.progress != progress || old.color != color;
}
