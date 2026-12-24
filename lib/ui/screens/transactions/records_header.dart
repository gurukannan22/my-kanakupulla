import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../domain/ledger.dart';
import '../../common/animated_money.dart';
import '../../common/control_animation.dart';
import '../../common/header_block.dart';
import '../../common/press_scale.dart';
import '../../common/record_presentation.dart';
import '../../theme.dart';
import 'record_period.dart';

/// Spending less refunds, and income with repayments. Transfers and balance
/// adjustments are neither.
({int spent, int received}) recordTotals(Iterable<LedgerTransaction> records) {
  var spent = 0, received = 0;
  for (final t in records) {
    if (t.balanceAdjustmentPaise != null) continue;
    final signed = recordSignedPaise(t);
    if (t.kind == TransactionKind.expense || t.refundOf != null) {
      spent -= signed;
    } else {
      received += signed;
    }
  }
  return (spent: spent, received: received);
}

/// The coloured top of Records: the period, its totals and, for one account,
/// six months of spending to step through.
class RecordsHeader extends StatelessWidget {
  const RecordsHeader({
    super.key,
    required this.records,
    required this.period,
    required this.today,
    required this.hidden,
    required this.onPickPeriod,
    required this.onMonth,
    required this.onSelect,
    this.accountRecords,
    this.previous,
    this.next,
  });
  final List<LedgerTransaction> records;
  final RecordPeriod period;
  final DateTime today;
  final bool hidden;
  final VoidCallback onPickPeriod;
  final ValueChanged<DateTime> onMonth;

  /// Starts choosing records; null when the list is empty.
  final VoidCallback? onSelect;

  /// Every record of the chosen account, or null on the page for all.
  final List<LedgerTransaction>? accountRecords;

  /// The months beside the shown one, while there are records that way.
  final DateTime? previous, next;

  @override
  Widget build(BuildContext context) {
    final totals = recordTotals(records);
    final net = records.fold<int>(0, (sum, t) => sum + recordSignedPaise(t));
    final one = accountRecords != null;
    final title = period.title(today);
    final count = '${records.length} record${records.length == 1 ? '' : 's'}';
    final figure = K.heroAmount.copyWith(fontSize: 34);

    Widget step(String tooltip, IconData icon, DateTime? month) => IconButton(
      tooltip: tooltip,
      color: K.onTint,
      disabledColor: K.onTint.withValues(alpha: .4),
      onPressed: month == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              onMonth(month);
            },
      icon: Icon(icon),
    );

    return HeaderBlock(
      padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s2, K.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Tooltip(
                    message: 'Change period',
                    child: PressInk(
                      borderRadius: BorderRadius.circular(K.rSm),
                      onTap: onPickPeriod,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 48),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                '$title · $count',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: K.headerNote,
                              ),
                            ),
                            const Icon(Icons.expand_more_rounded, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Select records',
                color: K.onTint,
                disabledColor: K.onTint.withValues(alpha: .4),
                onPressed: onSelect,
                icon: const Icon(Icons.checklist_rounded),
              ),
              if (period.month != null) ...[
                step('Previous month', Icons.chevron_left_rounded, previous),
                step('Next month', Icons.chevron_right_rounded, next),
              ],
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: K.s3),
            child: one
                ? Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    spacing: K.s5,
                    runSpacing: K.s2,
                    children: [
                      _Figure(
                        'Spent',
                        hidden
                            ? Text(K.masked, style: figure)
                            : AnimatedMoney(totals.spent, style: figure),
                      ),
                      _Figure(
                        'Received',
                        // Up to the baseline of the larger figure.
                        Padding(
                          padding: EdgeInsets.only(
                            bottom: MediaQuery.textScalerOf(context).scale(3),
                          ),
                          child: Text(
                            hidden ? K.masked : money(totals.received),
                            style: K.h2.copyWith(color: K.onTint),
                          ),
                        ),
                        end: true,
                      ),
                    ],
                  )
                : Semantics(
                    label: hidden
                        ? 'Net hidden'
                        : 'Net for $title: ${money(net, signed: net != 0)}',
                    excludeSemantics: true,
                    child: _Figure(
                      'Net',
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          hidden ? K.masked : money(net, signed: net != 0),
                          style: figure,
                        ),
                      ),
                    ),
                  ),
          ),
          if (accountRecords case final all? when !hidden && all.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: K.s4, right: K.s3),
              child: _MonthBars(
                records: all,
                shown: period.month,
                today: today,
                onMonth: onMonth,
              ),
            ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value, {this.end = false});
  final String label;
  final Widget value;
  final bool end;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(label, style: K.headerNote),
      value,
    ],
  );
}

/// Spending in six months; tapping a bar opens that month.
class _MonthBars extends StatelessWidget {
  const _MonthBars({
    required this.records,
    required this.shown,
    required this.today,
    required this.onMonth,
  });
  final List<LedgerTransaction> records;
  final DateTime? shown;
  final DateTime today;
  final ValueChanged<DateTime> onMonth;

  static const _tall = 62.0;

  @override
  Widget build(BuildContext context) {
    // The newest six months, or the six that end with an older shown one.
    final now = DateTime(today.year, today.month);
    final back = shown == null
        ? 0
        : (now.year - shown!.year) * 12 + now.month - shown!.month;
    final last = back >= 0 && back < 6 ? now : shown!;
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(last.year, last.month - i),
    ];
    final spent = {for (final m in months) m: 0};
    for (final t in records) {
      final date = t.date.toLocal();
      final month = DateTime(date.year, date.month);
      if (spent[month] case final sum?) {
        spent[month] = sum + recordTotals([t]).spent;
      }
    }
    final most = spent.values.fold(1, math.max);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final m in months)
          Expanded(
            child: Semantics(
              button: true,
              selected: m == shown,
              label: '${shortMonth(m)}, spent ${money(spent[m]!)}',
              excludeSemantics: true,
              onTap: () => onMonth(m),
              child: PressInk(
                borderRadius: BorderRadius.circular(K.rSm),
                onTap: () {
                  HapticFeedback.selectionClick();
                  onMonth(m);
                },
                child: Column(
                  children: [
                    SizedBox(
                      height: _tall,
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: SpringValue(
                          value: math.max(4, spent[m]! / most * _tall),
                          builder: (context, height, _) => Container(
                            width: 26,
                            height: height.clamp(0, _tall),
                            decoration: BoxDecoration(
                              color: m == shown
                                  ? K.onTint
                                  : K.onTint.withValues(alpha: .38),
                              borderRadius: BorderRadius.circular(K.rXs),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: K.s1 + 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        shortMonth(m),
                        style: K.label.copyWith(
                          color: m == shown ? K.onTint : K.onTintMuted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
