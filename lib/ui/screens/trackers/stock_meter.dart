import 'package:flutter/material.dart';

import '../../../domain/tracked_plan.dart';
import '../../common/k_progress.dart';
import '../../theme.dart';
import 'tracker_presentation.dart';

/// How much is left of something that is used up, coloured by urgency.
class StockMeter extends StatelessWidget {
  const StockMeter(this.stock, {super.key, required this.today});
  final SupplyStock stock;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final left = stock.leftOn(today);
    final full = stock.pack > stock.left ? stock.pack : stock.left;
    final days = stock.daysLeftOn(today);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        KProgress(
          left / full,
          fill: days == 0
              ? K.destructive
              : days <= stock.reorderDays
              ? K.badgeAmber.fg
              : null,
        ),
        const SizedBox(height: 6),
        Text(
          '${quantityWithUnit(left, stock.unit)} left, '
          '${quantityText(stock.perDay)} used each day',
          style: K.small,
        ),
      ],
    );
  }
}
