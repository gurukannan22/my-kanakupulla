import 'package:flutter/material.dart';

import '../../../domain/statistics.dart';
import '../../common/control_animation.dart';
import '../../theme.dart';

/// Chart colours, checked for contrast and colour blindness in both themes.
abstract final class ChartColors {
  static Color get moneyIn =>
      K.pick(const Color(0xff2f9e83), const Color(0xff1e8a6a));
  static Color get moneyOut =>
      K.pick(const Color(0xffdd7830), const Color(0xffd36a1c));
}

/// Income and spending side by side for each month. Tap a month to select it.
class MonthBars extends StatelessWidget {
  const MonthBars({
    super.key,
    required this.months,
    required this.selected,
    required this.onSelected,
  });
  final List<MonthStat> months;
  final DateTime selected;
  final ValueChanged<DateTime> onSelected;

  @override
  Widget build(BuildContext context) {
    var highest = 0;
    for (final m in months) {
      if (m.income > highest) highest = m.income;
      if (m.expense > highest) highest = m.expense;
    }
    final top = axisTop(highest);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: K.s4,
          runSpacing: K.s1,
          children: [
            ChartKey('Income', ChartColors.moneyIn),
            ChartKey('Spending', ChartColors.moneyOut),
          ],
        ),
        const SizedBox(height: K.s3),
        ExcludeSemantics(child: Text(shortRupees(top), style: K.small)),
        const SizedBox(height: K.s1),
        SizedBox(
          height: 148,
          child: Stack(
            children: [
              Positioned.fill(
                child: CustomPaint(painter: _Grid(K.divider, K.border)),
              ),
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final m in months)
                      Expanded(
                        child: _Month(
                          stat: m,
                          top: top,
                          selected: m.month == selected,
                          onTap: () => onSelected(m.month),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: K.s1),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final m in months)
                Expanded(
                  child: _MonthLabel(m.month, selected: m.month == selected),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A coloured dot with its name.
class ChartKey extends StatelessWidget {
  const ChartKey(this.label, this.color, {super.key});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(K.rBar),
        ),
      ),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: K.label)),
    ],
  );
}

class _MonthLabel extends StatelessWidget {
  const _MonthLabel(this.month, {required this.selected});
  final DateTime month;
  final bool selected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final name = monthShort(month.month);
      final narrow =
          box.maxWidth < MediaQuery.textScalerOf(context).scale(12) * 2.2;
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          narrow ? name.substring(0, 1) : name,
          style: selected
              ? K.small.copyWith(color: K.text, fontWeight: FontWeight.w700)
              : K.small,
        ),
      );
    },
  );
}

class _Month extends StatelessWidget {
  const _Month({
    required this.stat,
    required this.top,
    required this.selected,
    required this.onTap,
  });
  final MonthStat stat;
  final int top;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label:
        '${monthYear(stat.month)}, income ${money(stat.income)}, '
        'spending ${money(stat.expense)}',
    excludeSemantics: true,
    onTap: onTap,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.rSm),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: selected ? K.navy : null,
          borderRadius: BorderRadius.circular(K.rSm),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final width = ((box.maxWidth - 6) / 2).clamp(3.0, 14.0);
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _bar(stat.income, ChartColors.moneyIn, width, box.maxHeight),
                const SizedBox(width: 2),
                _bar(stat.expense, ChartColors.moneyOut, width, box.maxHeight),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _bar(int paise, Color color, double width, double height) {
    final part = paise <= 0 ? 0.0 : (paise / top).clamp(0.0, 1.0);
    return SpringValue(
      value: part,
      builder: (_, value, _) => Container(
        width: width,
        // A small amount still shows as a sliver.
        height: part == 0 ? 0 : (value * height).clamp(2.0, height),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.vertical(top: Radius.circular(K.rBar)),
        ),
      ),
    );
  }
}

class _Grid extends CustomPainter {
  const _Grid(this.line, this.base);
  final Color line, base;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..strokeWidth = 1;
    for (final (part, color) in [(0.0, line), (.5, line), (1.0, base)]) {
      final y = size.height * part;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        paint..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_Grid old) => old.line != line || old.base != base;
}
