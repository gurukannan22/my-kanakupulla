import 'package:flutter/material.dart';

import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/full_date.dart';
import '../../theme.dart';

IconData trackerIcon(PaymentPreset preset) => switch (preset) {
  PaymentPreset.ott => Icons.live_tv_outlined,
  PaymentPreset.app => Icons.auto_awesome_outlined,
  PaymentPreset.membership => Icons.card_membership_outlined,
  PaymentPreset.gym => Icons.fitness_center_rounded,
  PaymentPreset.mobile => Icons.smartphone_rounded,
  PaymentPreset.dth => Icons.tv_rounded,
  PaymentPreset.internet => Icons.wifi_rounded,
  PaymentPreset.medicine => Icons.medication_outlined,
  PaymentPreset.supply => Icons.inventory_2_outlined,
  PaymentPreset.insurance => Icons.health_and_safety_outlined,
  PaymentPreset.document => Icons.badge_outlined,
  _ => Icons.autorenew_rounded,
};

Tone trackerTone(TrackerKind kind) => switch (kind) {
  TrackerKind.subscription => K.lilac,
  TrackerKind.recharge => K.blue,
  TrackerKind.refill => K.sage,
  TrackerKind.renewal => K.sand,
};

/// "today", "tomorrow", "in 5 days" or "5 days ago".
String relativeDays(int days) => switch (days) {
  0 => 'today',
  1 => 'tomorrow',
  -1 => 'yesterday',
  < 0 => '${-days} days ago',
  _ => 'in $days days',
};

String quantityWithUnit(int quantity, String unit) =>
    unit.isEmpty ? quantityText(quantity) : '${quantityText(quantity)} $unit';

/// Paise as text for an amount field, without needless zeros.
String rupeeInput(int paise) =>
    paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

/// The one line that answers "when does this need me?".
String trackerHeadline(PlannerItem item, DateTime today) {
  final status = item.trackerStatus(today);
  if (status == TrackerStatus.dateNeeded) return 'Add the renewal date';
  if (status == TrackerStatus.stopped) return 'Stopped';
  final stock = item.payment.stock;
  if (stock != null) {
    final left = stock.daysLeftOn(today);
    return left == 0
        ? 'Finished. Time to buy more'
        : 'Enough for $left ${left == 1 ? 'day' : 'days'}';
  }
  final days = item.daysUntilDue(today)!;
  final when = relativeDays(days);
  return switch (item.trackerKind) {
    TrackerKind.renewal => days < 0 ? 'Expired $when' : 'Expires $when',
    TrackerKind.recharge => days < 0 ? 'Ended $when' : 'Recharge $when',
    _ when !item.repeats => days < 0 ? 'Ended $when' : 'Ends $when',
    _ when item.payment.autoPay => days < 0 ? 'Charged $when' : 'Charges $when',
    _ => days < 0 ? 'Was due $when' : 'Renews $when',
  };
}

/// The date behind [trackerHeadline].
String? trackerDateLine(PlannerItem item, DateTime today) {
  final status = item.trackerStatus(today);
  if (status == TrackerStatus.dateNeeded || status == TrackerStatus.stopped) {
    return null;
  }
  final date = fullDate(item.date!);
  return item.payment.stock == null ? date : 'Buy by $date';
}

/// Red once it has passed, amber when close, plain otherwise.
Color trackerStatusColor(TrackerStatus status) => switch (status) {
  TrackerStatus.overdue => K.destructive,
  TrackerStatus.soon || TrackerStatus.dateNeeded => K.badgeAmber.fg,
  _ => K.muted,
};
