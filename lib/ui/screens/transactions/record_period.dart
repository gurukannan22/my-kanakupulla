import 'package:flutter/material.dart';

import '../../../domain/account_credit.dart';
import '../../../domain/ledger.dart';
import '../../common/control_animation.dart';
import '../../common/page_tint.dart';
import '../../common/press_scale.dart';
import '../../theme.dart';

const _months = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

String shortMonth(DateTime month) => _months[month.month - 1].substring(0, 3);

/// The dates Records shows: a month to step through, a fixed range that ends
/// today, dates the owner picked, or everything.
@immutable
class RecordPeriod {
  const RecordPeriod._all()
    : month = null,
      preset = AccountRecordRange.all,
      dates = null;
  const RecordPeriod.month(DateTime this.month) : preset = null, dates = null;
  const RecordPeriod.preset(AccountRecordRange this.preset)
    : month = null,
      dates = null;
  const RecordPeriod.dates(DateTimeRange this.dates)
    : month = null,
      preset = null;
  static const all = RecordPeriod._all();

  final DateTime? month;
  final AccountRecordRange? preset;
  final DateTimeRange? dates;

  /// This month, or the latest one with records when it has none yet.
  static RecordPeriod latest(Iterable<LedgerTransaction> all, DateTime today) {
    final now = DateTime(today.year, today.month);
    DateTime? last;
    for (final t in all) {
      final date = t.date.toLocal();
      final month = DateTime(date.year, date.month);
      if (month == now) return RecordPeriod.month(now);
      if (last == null ||
          (month.isBefore(now)
              ? last.isAfter(now) || month.isAfter(last)
              : last.isAfter(now) && month.isBefore(last))) {
        last = month;
      }
    }
    return RecordPeriod.month(last ?? now);
  }

  bool includes(DateTime day, DateTime today) {
    final m = month;
    if (m != null) return day.year == m.year && day.month == m.month;
    final d = dates;
    if (d != null) return !day.isBefore(d.start) && !day.isAfter(d.end);
    return preset!.includes(day, today);
  }

  String title(DateTime today) {
    final m = month;
    if (m != null) {
      final name = _months[m.month - 1];
      return m.year == today.year ? name : '$name ${m.year}';
    }
    final d = dates;
    if (d != null) return '${dayMonth(d.start)} – ${dayMonth(d.end)}';
    return switch (preset!) {
      AccountRecordRange.all => 'All time',
      AccountRecordRange.week => 'Last 7 days',
      AccountRecordRange.month => 'Last 30 days',
      AccountRecordRange.quarter => 'Last 12 weeks',
      AccountRecordRange.halfYear => 'Last 6 months',
      AccountRecordRange.year => 'Last 1 year',
    };
  }

  @override
  bool operator ==(Object other) =>
      other is RecordPeriod &&
      other.month == month &&
      other.preset == preset &&
      other.dates == dates;

  @override
  int get hashCode => Object.hash(month, preset, dates);
}

/// Asks for a period; null when closed without a choice.
Future<RecordPeriod?> pickRecordPeriod(
  BuildContext context, {
  required RecordPeriod current,
}) async {
  final today = DateUtils.dateOnly(DateTime.now());
  final month = RecordPeriod.month(
    current.month ?? DateTime(today.year, today.month),
  );
  final picked = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (context) {
      Widget choice(String label, Object value, {required bool on}) =>
          Semantics(
            button: true,
            selected: on,
            child: PressInk(
              borderRadius: BorderRadius.circular(K.rSm),
              onTap: () => Navigator.pop(context, value),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: K.s2),
                child: Row(
                  children: [
                    Icon(
                      on
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: on ? context.tintInk : K.muted,
                    ),
                    const SizedBox(width: K.s4),
                    Expanded(child: Text(label, style: K.title)),
                  ],
                ),
              ),
            ),
          );
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(K.s4, 0, K.s4, K.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(K.s2, 0, K.s2, K.s2),
              child: Text('Change period', style: K.h2),
            ),
            choice(month.title(today), month, on: current == month),
            for (final p in AccountRecordRange.values)
              choice(
                RecordPeriod.preset(p).title(today),
                RecordPeriod.preset(p),
                on: current.preset == p,
              ),
            choice('Custom range…', 'custom', on: current.dates != null),
          ],
        ),
      );
    },
  );
  if (picked is RecordPeriod) return picked;
  if (picked == null || !context.mounted) return null;
  final dates = await showDateRangePicker(
    context: context,
    firstDate: DateTime(1900),
    lastDate: DateTime(2200, 12, 31),
    initialDateRange: current.dates,
  );
  return dates == null ? null : RecordPeriod.dates(dates);
}
