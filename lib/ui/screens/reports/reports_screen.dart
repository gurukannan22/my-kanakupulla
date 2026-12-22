import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/statistics.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/segmented.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../debts/debts_screen.dart';
import '../planner/plan_presentation.dart';
import '../trackers/trackers_screen.dart';
import 'category_records_screen.dart';
import 'month_bars.dart';
import 'worth_chart.dart';

part 'cash_statistics.dart';
part 'report_value.dart';
part 'worth_statistics.dart';

/// Where money goes, what is owned and what is owed.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key, this.showWorth = false});

  /// Opens on assets and debts instead of income and spending.
  final bool showWorth;

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late bool _worth = widget.showWorth;
  int _count = 6;

  @override
  Widget build(BuildContext context) => SubPage(
    title: 'Statistics',
    children: [
      Segmented<bool>(
        options: const {false: 'Income and spending', true: 'Assets and debts'},
        value: _worth,
        onChanged: (v) => setState(() => _worth = v),
      ),
      const SizedBox(height: K.s4),
      if (_worth)
        _WorthStatistics(count: _count, onCount: _setCount)
      else
        _CashStatistics(count: _count, onCount: _setCount),
    ],
  );

  void _setCount(int count) => setState(() => _count = count);
}

/// Switches a chart between half a year and a year.
class _RangeButton extends StatelessWidget {
  const _RangeButton({required this.count, required this.onCount});
  final int count;
  final ValueChanged<int> onCount;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => onCount(count == 6 ? 12 : 6),
    child: Text(count == 6 ? 'Show 12 months' : 'Show 6 months'),
  );
}

/// Takes the place of a chart while amounts are hidden.
class _HiddenAmounts extends ConsumerWidget {
  const _HiddenAmounts();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Charts are hidden along with your amounts.', style: K.body),
      const SizedBox(height: K.s2),
      OutlinedButton.icon(
        onPressed: ref.read(bookControllerProvider).toggleBalance,
        icon: const Icon(Icons.visibility_outlined, size: 18),
        label: const Text('Show amounts'),
      ),
    ],
  );
}

/// Name and amount above a bar showing its part of the largest value.
class _AmountBar extends StatelessWidget {
  const _AmountBar({
    required this.label,
    required this.amount,
    required this.part,
    required this.color,
    this.note,
  });
  final String label, amount;
  final double part;
  final Color color;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: K.s3,
        children: [
          Text(label, style: K.bodyStrong),
          MoneyLabel(amount, style: K.bodyStrong),
        ],
      ),
      const SizedBox(height: 6),
      SpringValue(
        value: part.clamp(0.0, 1.0),
        builder: (_, value, _) => Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: part <= 0 ? 0 : value.clamp(.01, 1.0),
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(K.rBar),
                ),
              ),
            ),
          ),
        ),
      ),
      if (note != null) ...[
        const SizedBox(height: K.s1),
        Text(note!, style: K.small),
      ],
    ],
  );
}
