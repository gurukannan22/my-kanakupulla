import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../application/month_plan.dart';
import '../../../application/dues.dart';
import '../../../domain/month_plan.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../../domain/planner.dart' show PlanType;
import '../../../domain/reminder_plan.dart' show reminderTime;
import '../../../domain/statistics_period.dart' show localDay;
import '../../../domain/tracked_plan.dart' show monthPlanReminderPrefix;
import '../../common/account_identity.dart';
import '../../common/adaptive_pair.dart';
import '../../common/add_action.dart';
import '../../common/amount_field.dart';
import '../../common/animated_money.dart';
import '../../common/app_services.dart';
import '../../common/billing_day_field.dart';
import '../../common/book_scope.dart';
import '../../common/category_circle.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/form_page.dart';
import '../../common/header_block.dart';
import '../../common/keyboard_motion.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_row.dart';
import '../../common/notice.dart';
import '../../common/page_tint.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../common/row_inset.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/segmented.dart';
import '../../common/soft_button.dart';
import '../../common/sub_page.dart';
import '../../common/undo_snack.dart';
import '../../theme.dart';
import '../dues/dues_screen.dart';
import '../explore/app_features.dart';
import '../plan_editor/plan_editor.dart';
import '../planner/plan_hub.dart';

part 'change_sheet.dart';
part 'income_form.dart';
part 'month_plan_block.dart';
part 'month_plan_parts.dart';
part 'plan_reminder_screen.dart';

/// A month on one page: money in, less what must be paid, set aside and
/// spent day to day. It never adds a record.
class MonthPlanScreen extends ConsumerStatefulWidget implements TintedPage {
  const MonthPlanScreen({super.key, this.month});

  /// Any day of the month to open; this month when null.
  final DateTime? month;

  @override
  Color pageTint(BuildContext context) => AppFeature.budgets.color;

  @override
  ConsumerState<MonthPlanScreen> createState() => _MonthPlanScreenState();
}

class _MonthPlanScreenState extends ConsumerState<MonthPlanScreen> {
  late DateTime _month = switch (widget.month ?? DateTime.now()) {
    final day => DateTime(day.year, day.month),
  };
  final _plan = _PlanReader();

  void _move(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  void _change(MonthPlanView view, [MonthLine? line]) =>
      _openChange(context, ref.read(bookControllerProvider), view, line);

  Future<void> _add(MonthPlanView view) async {
    final choice = await showModalBottomSheet<MonthPart>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (sheet) => PageTint.scope(
        color: AppFeature.budgets.color,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    K.rowPad,
                    0,
                    K.rowPad,
                    K.s2,
                  ),
                  child: Text('Add to plan', style: K.h2),
                ),
                MenuRow(
                  icon: Icons.payments_outlined,
                  color: MonthPart.moneyIn.color,
                  title: 'Money coming in',
                  subtitle: 'Salary, rent or a one-time amount',
                  onTap: () => Navigator.pop(sheet, MonthPart.moneyIn),
                ),
                MenuRow(
                  icon: AppFeature.bills.icon,
                  color: AppFeature.bills.color,
                  title: 'Something to pay',
                  subtitle: 'A bill, an EMI or a SIP, once or repeating',
                  onTap: () => Navigator.pop(sheet, MonthPart.mustPay),
                ),
                MenuRow(
                  icon: AppFeature.goals.icon,
                  color: AppFeature.goals.color,
                  title: 'Something to save for',
                  subtitle: 'A goal with a date',
                  onTap: () => Navigator.pop(sheet, MonthPart.setAside),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case MonthPart.moneyIn:
        await pushPage<void>(context, IncomeForm(month: view.month));
      case MonthPart.setAside:
        openGoals(context);
      case _:
        await pushPage<void>(context, const PlanEditor(PlanType.bill));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final view = _plan.read(app, _month);
    final now = DateTime.now();
    final shown = app.showBalance;
    final open = view != null && !view.past;
    return SubPage(
      title: _planTitle(_month, now),
      actions: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: () => _move(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Semantics(
          label: '${monthName(_month.month)} ${_month.year}',
          liveRegion: true,
          excludeSemantics: true,
          child: Text(
            monthShort(_month.month),
            style: K.bodyStrong.copyWith(color: K.onTint),
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: () => _move(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
      hero: view == null ? null : _PlanFigure(view, shown: shown),
      bottom: open
          ? SizedBox(
              height: AddAction.size,
              child: SoftButton(
                label: 'Try a change',
                icon: Icons.tune_rounded,
                onPressed: () => _change(view),
              ),
            )
          : null,
      add: open
          ? AddAction(label: 'Add to plan', onPressed: () => _add(view))
          : null,
      children: view == null
          ? const [
              EmptyState(
                title: 'Only in your own book',
                message: 'Switch to Me to plan a month.',
                icon: Icons.event_note_outlined,
              ),
            ]
          : _body(app, view, now, shown),
    );
  }

  List<Widget> _body(
    AppController app,
    MonthPlanView view,
    DateTime now,
    bool shown,
  ) {
    final name = monthName(view.month.month);
    final empty = view.lines.every((l) => l.amount == 0 && l.usual == 0);
    final waiting = app.monthPlans.waiting(now) == view.month;
    return [
      if (empty)
        EmptyState(
          title: view.past ? 'Nothing in $name' : 'Nothing planned yet',
          message: view.past
              ? 'No income or spending was recorded in this month.'
              : 'Tap Add to plan to enter what comes in and what you have to '
                    'pay. Bills, EMIs, card bills and budgets you add '
                    'elsewhere show here by themselves.',
          icon: Icons.event_note_outlined,
        )
      else ...[
        if (shown) ...[_PlanBar(view.totals), const SizedBox(height: K.s3)],
        if (view.short case final short? when shown) ...[
          _ShortNotice(short),
          const SizedBox(height: K.s3),
        ],
        for (final part in MonthPart.values)
          if (view.of(part) case final lines when lines.isNotEmpty) ...[
            _PartTitle(part, view, shown: shown),
            for (final line in lines)
              _LineRow(
                line,
                view: view,
                shown: shown,
                onTap: view.past || (line.settled && line.incomeId == null)
                    ? null
                    : line.incomeId == null
                    ? () => _change(view, line)
                    : () => pushPage<void>(
                        context,
                        IncomeForm(
                          month: view.month,
                          existing: app.monthPlans.income[line.incomeId],
                        ),
                      ),
              ),
            const SizedBox(height: K.s2),
          ],
      ],
      if (!view.past) ...[
        const SizedBox(height: K.s3),
        if (view.finished)
          MenuRow(
            icon: Icons.check_rounded,
            color: MonthPart.moneyIn.color,
            title: 'Plan finished',
            subtitle: 'You can still change it.',
          )
        else ...[
          SizedBox(
            height: AddAction.size,
            child: SoftButton(
              label: 'Finish plan',
              icon: Icons.check_rounded,
              onPressed: () => _finish(app, view),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(K.rowPad, K.s2, K.rowPad, 0),
            child: Text(
              waiting
                  ? 'Stops the reminder for $name. You can still change it.'
                  : 'Keeps these totals, so you can compare them when the '
                        'month is over.',
              style: K.small,
            ),
          ),
        ],
        const SizedBox(height: K.s3),
      ],
      const SegmentGap(),
      MenuRow(
        icon: Icons.notifications_none_rounded,
        title: 'Plan reminder',
        subtitle: switch (app.monthPlans.remindDay) {
          null => 'Off',
          final day => 'On the ${_ordinal(day)} of each month',
        },
        onTap: () => pushPage<void>(context, const PlanReminderScreen()),
      ),
    ];
  }

  void _finish(AppController app, MonthPlanView view) {
    final before = app.monthPlans;
    app.finishMonthPlan(view.month);
    showUndo(
      ScaffoldMessenger.of(context),
      '${monthName(view.month.month)} is planned',
      () => app.saveMonthPlans(before),
    );
  }
}

/// Keeps the plan until the book, the day or the month changes, because it
/// reads every record.
class _PlanReader {
  (AppController, int, DateTime, DateTime, String)? _at;
  MonthPlanView? _view;

  MonthPlanView? read(AppController app, DateTime month) {
    final at = (
      app,
      app.durableRevision,
      month,
      localDay(DateTime.now()),
      app.workspace,
    );
    if (_at != at) {
      _at = at;
      _view = app.monthPlan(month);
    }
    return _view;
  }
}

String _planTitle(DateTime month, DateTime now) {
  final name = monthName(month.month);
  final ahead = (month.year - now.year) * 12 + month.month - now.month;
  return ahead == 0
      ? 'Plan this month'
      : ahead > 0
      ? 'Plan $name'
      : 'How $name went';
}

String _ordinal(int day) =>
    '$day${day ~/ 10 == 1 ? 'th' : switch (day % 10) {
            1 => 'st',
            2 => 'nd',
            3 => 'rd',
            _ => 'th',
          }}';
