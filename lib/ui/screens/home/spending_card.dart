import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/k_card.dart';
import '../../common/money_label.dart';
import '../../theme.dart';

class SpendingCard extends ConsumerWidget {
  const SpendingCard({super.key, this.framed = true});

  /// False when a parent card already supplies the frame.
  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final reduced = MediaQuery.disableAnimationsOf(context);
    final transactions = app.transactions;
    final shares = expenseShares(transactions);
    final categories = expenseCategories(transactions);
    final byCategory = <String, int>{};
    for (final t in transactions) {
      if (t.kind != TransactionKind.expense) continue;
      if (t.date.year != app.month.year || t.date.month != app.month.month) {
        continue;
      }
      byCategory.update(
        categories[t]!,
        (v) => v + (shares[t] ?? 0),
        ifAbsent: () => (shares[t] ?? 0),
      );
    }
    final net = byCategory.values.fold<int>(0, (sum, amount) => sum + amount);
    final entries = byCategory.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sliceTotal = entries.fold<int>(0, (sum, e) => sum + e.value);
    if (byCategory.isEmpty) {
      return const EmptyState(
        title: 'Nothing spent yet',
        message: 'Expenses you add this month will show up here.',
      );
    }
    final topEntries = entries.length <= 5
        ? entries
        : [
            ...entries.take(4),
            MapEntry(
              'Other categories',
              entries.skip(4).fold<int>(0, (s, e) => s + e.value),
            ),
          ];
    final prevMonth = DateTime(app.month.year, app.month.month - 1);
    final prevTotal = transactions
        .where(
          (t) =>
              t.kind == TransactionKind.expense &&
              t.date.year == prevMonth.year &&
              t.date.month == prevMonth.month,
        )
        .fold<int>(0, (sum, t) => sum + (shares[t] ?? 0));
    final deltaPct = !app.showBalance || prevTotal <= 0
        ? null
        : ((net - prevTotal) * 100 / prevTotal).round();
    const palette = [
      Color(0xff3b6c54),
      Color(0xff557a9a),
      Color(0xffa67648),
      Color(0xff80668f),
      Color(0xff82934f),
    ];
    final colors = palette.take(topEntries.length).toList();
    final fractions = [
      for (final entry in topEntries) entry.value / sliceTotal,
    ];

    final legend = LayoutBuilder(
      builder: (context, box) {
        // Amounts need room; drop them on narrow or large-text layouts.
        final withAmounts =
            app.showBalance &&
            box.maxWidth >= 200 * MediaQuery.textScalerOf(context).scale(1);
        return Column(
          children: [
            for (final (i, entry) in topEntries.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: colors[i],
                          borderRadius: BorderRadius.circular(K.rBar),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Text(
                        entry.key.isEmpty ? 'Other' : entry.key,
                        style: K.label.copyWith(color: K.text),
                      ),
                    ),
                    const SizedBox(width: 10),
                    if (withAmounts)
                      Flexible(
                        flex: 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: MoneyLabel(
                            money(entry.value),
                            style: K.label.copyWith(
                              color: K.text,
                              fontWeight: FontWeight.w600,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 38),
                      child: Text(
                        '${(entry.value * 100 / sliceTotal).round()}%',
                        textAlign: TextAlign.end,
                        style: K.small.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
    final chart = ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: 104,
          child: reduced
              ? CustomPaint(
                  painter: _DonutPainter(fractions, colors, 1),
                  child: const SizedBox.expand(),
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 280),
                  curve: kEnterCurve,
                  builder: (_, progress, _) => CustomPaint(
                    painter: _DonutPainter(fractions, colors, progress),
                    child: const SizedBox.expand(),
                  ),
                ),
        ),
      ),
    );
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptivePair(
          primary: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Net spending', style: K.label),
              const SizedBox(height: 2),
              SnappySwitcher(
                child: MoneyLabel(
                  app.showBalance ? money(net, showPaise: true) : K.masked,
                  key: ValueKey((app.showBalance, net)),
                  style: K.h2,
                ),
              ),
            ],
          ),
          secondary: deltaPct == null
              ? const SizedBox.shrink()
              : DecoratedBox(
                  decoration: BoxDecoration(
                    color: deltaPct > 0
                        ? K.badgeRed.bg
                        : deltaPct < 0
                        ? K.badgeGreen.bg
                        : K.soft,
                    borderRadius: BorderRadius.circular(K.rSm),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    child: Text(
                      '${deltaPct > 0
                          ? '+'
                          : deltaPct < 0
                          ? '−'
                          : ''}'
                      '${deltaPct.abs()}% vs prior month',
                      style: K.small.copyWith(
                        color: deltaPct > 0
                            ? K.badgeRed.fg
                            : deltaPct < 0
                            ? K.badgeGreen.fg
                            : K.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 12),
        if (topEntries.isEmpty)
          Text(
            net < 0
                ? 'Refunds exceeded spending this month.'
                : 'No net spending to chart this month.',
            style: K.small,
          )
        else ...[
          LayoutBuilder(
            builder: (context, limits) {
              if (limits.maxWidth < 250 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: chart),
                    const SizedBox(height: 10),
                    legend,
                  ],
                );
              }
              return Row(
                children: [
                  chart,
                  const SizedBox(width: K.s5),
                  Expanded(child: legend),
                ],
              );
            },
          ),
          if (net != sliceTotal) ...[
            const SizedBox(height: 8),
            Text(
              'Refunds reduce the total. Only categories with net spending are charted.',
              style: K.small,
            ),
          ],
        ],
      ],
    );
    return framed ? KCard(child: content) : content;
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.fractions, this.colors, this.progress);
  final List<double> fractions;
  final List<Color> colors;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 14.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    canvas.drawArc(
      rect,
      0,
      2 * math.pi,
      false,
      Paint()
        ..color = K.track.withValues(alpha: .45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    var start = -math.pi / 2;
    const gap = .04;
    final scale = progress.clamp(0.0, 1.0);
    for (var i = 0; i < fractions.length; i++) {
      final sweep = fractions[i] * 2 * math.pi * scale;
      final drawSweep = math.max(0.0, sweep - gap);
      if (drawSweep > 0) {
        canvas.drawArc(
          rect,
          start + gap / 2,
          drawSweep,
          false,
          Paint()
            ..color = colors[i]
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.butt,
        );
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress ||
      old.fractions.toString() != fractions.toString();
}
