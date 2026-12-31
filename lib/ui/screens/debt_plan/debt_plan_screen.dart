import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/debt_plan.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../../domain/planned_payment.dart' show paymentDay;
import '../../../domain/statistics.dart' show shortRupees;
import '../../common/account_identity.dart';
import '../../common/adaptive_pair.dart';
import '../../common/amount_dialog.dart';
import '../../common/amount_field.dart';
import '../../common/book_scope.dart';
import '../../common/deposit_fields.dart' show parseDepositRate;
import '../../common/detail_row.dart';
import '../../common/edit_row.dart';
import '../../common/empty_state.dart';
import '../../common/form_page.dart';
import '../../common/full_date.dart';
import '../../common/header_block.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/page_tint.dart';
import '../../common/person_circle.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/row_chevron.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../account_detail/account_detail_screen.dart';
import '../debt_records/debt_records_page.dart';
import '../explore/app_features.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../planner/plan_card.dart' show openPlan;
import '../reports/stat_charts.dart';

part 'debt_terms_page.dart';
part 'debt_plan_parts.dart';

/// "Debt-free by Jun 2028" once the owner has made a plan that gets there.
String? debtPlanSummary(AppController app, DateTime today) {
  if (app.debtPlan.monthly == null) return null;
  final view = _PlanView(app, today);
  final payoff = view.payoff;
  return payoff == null ? null : 'Debt-free by ${monthYear(payoff.day)}';
}

/// The plan worked out from today's balances.
class _PlanView {
  _PlanView(this.app, this.today, {this.once = 0})
    : balances = app.owedDebts(today, includePaid: true),
      plan = app.debtPlan;
  final AppController app;
  final DateTime today;
  final int once;
  final List<OwedDebt> balances;
  late final all = balances.where((d) => d.owed > 0).toList();
  final DebtPlan plan;

  late final debts = payOrder(all.where((d) => d.included), plan.first);
  late final left = all.where((d) => !d.included).toList();
  late final owed = debts.fold(0, (sum, d) => sum + d.owed);
  late final regular = regularPayments(debts);

  /// The regular payments have to be made whatever was entered.
  late final monthly = math.max(plan.monthly ?? 0, regular);

  DebtPayoff? pay({int extra = 0, int? lump, PayFirst? first}) => planDebts(
    balances,
    today: today,
    monthly: monthly + extra,
    first: first ?? plan.first,
    once: lump ?? once,
  );

  late final payoff = pay();
  late final gaps =
      payoff?.gaps ??
      upcomingRenewalGaps(
        balances,
        today: today,
        monthly: monthly,
        first: plan.first,
      );
  late final regularOnly = planDebts(
    balances,
    today: today,
    monthly: 0,
    rollOver: false,
  );

  /// Debts the regular payments alone never clear.
  late final stuck = [
    for (final d in debts)
      if (planDebts([d], today: today, monthly: 0, rollOver: false) == null) d,
  ];
}

class DebtPlanScreen extends ConsumerStatefulWidget implements TintedPage {
  const DebtPlanScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.debtPlan.color;

  @override
  ConsumerState<DebtPlanScreen> createState() => _DebtPlanScreenState();
}

class _DebtPlanScreenState extends ConsumerState<DebtPlanScreen> {
  int _once = 0;
  bool _more = false;
  DateTime? _target;
  int? _slot;

  /// Kept until the book changes, as they read every record.
  (AppController, int, DateTime)? _readAt;
  _PlanView? _view;
  int? _usualLeft;
  SpareMoney? _spare;

  _PlanView _read(AppController app, DateTime today) {
    final at = (app, app.durableRevision, today);
    if (_readAt != at) {
      _readAt = at;
      _view = null;
      _usualLeft = app.usualMonthlyLeft(today);
      _spare = app.spareMoney(today);
    }
    return _view ??= _PlanView(app, today, once: _once);
  }

  void _setOnce(int amount) => setState(() {
    _once = amount;
    _view = null;
    _slot = null;
  });

  void _save(AppController app, DebtPlan plan) {
    setState(() => _slot = null);
    app.saveDebtPlan(plan);
  }

  Future<void> _editMonthly(_PlanView view) async {
    final amount = await amountDialog(
      context,
      'Each month towards debts',
      initial: view.monthly > 0 ? view.monthly : null,
      label: 'EMIs, minimums and extra',
      action: 'Save',
    );
    if (amount != null && mounted) {
      _save(view.app, view.app.debtPlan.copyWith(monthly: amount));
    }
  }

  Future<void> _editOnce(_PlanView view) async {
    final amount = await amountDialog(
      context,
      'One-time payment today',
      initial: _once,
      maximum: view.owed,
      allowZero: true,
      action: 'See the difference',
    );
    if (amount != null && mounted) _setOnce(amount);
  }

  Future<void> _pickTarget(DateTime today) async {
    final first = today.add(const Duration(days: 1));
    final day = await showDatePicker(
      context: context,
      initialDate: _target ?? DateTime(today.year + 1, today.month, today.day),
      firstDate: first,
      lastDate: DateTime(today.year + 50),
    );
    if (day != null && mounted) setState(() => _target = day);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    final view = _read(app, today);
    final payoff = view.payoff, monthly = view.monthly;
    String shown(int paise) => app.showBalance ? _rupees(paise) : K.masked;

    if (view.all.isEmpty) {
      return SubPage(
        title: AppFeature.debtPlan.title,
        children: const [
          EmptyState(
            icon: Icons.celebration_outlined,
            title: 'You owe nothing',
            message: 'Cards, loans, gold pledges and money you borrowed show up here with the fastest way to clear them.',
          ),
        ],
      );
    }

    final left = monthsInWords(
      payoff == null ? 0 : monthsBetween(today, payoff.day),
    );
    return SubPage(
      title: AppFeature.debtPlan.title,
      hero: payoff == null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HeaderFigure(
                  label: 'You owe',
                  figure: Text(shown(view.owed), style: K.heroAmount),
                  note: view.debts.isEmpty
                      ? 'Nothing is in the plan yet.'
                      : monthly == 0
                      ? 'Set what you can pay each month to see your debt-free date.'
                      : 'At ${shown(monthly)} a month these debts would never end.',
                ),
                if (view.left.isNotEmpty) ...[
                  const SizedBox(height: K.s3),
                  _leftOutHeader(view, shown),
                ],
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                HeaderFigure(
                  label: 'Debt-free by',
                  figure: Text(monthYear(payoff.day), style: K.heroAmount),
                  note: left == null ? 'This month' : 'In $left',
                ),
                if (view.left.isNotEmpty) ...[
                  const SizedBox(height: K.s3),
                  _leftOutHeader(view, shown),
                ],
                const SizedBox(height: K.s4),
                HeaderPair([
                  ('You owe', shown(view.owed)),
                  ('You pay each month', shown(monthly)),
                ]),
              ],
            ),
      bottom: view.debts.isEmpty
          ? null
          : FilledButton(
              onPressed: () => _editMonthly(view),
              child: Text(
                app.debtPlan.monthly == null
                    ? 'Set monthly amount'
                    : 'Change monthly amount',
              ),
            ),
      children: [
        ..._notices(view, shown),
        if (view.debts.isNotEmpty) ...[
          _payNow(view, shown),
          const SizedBox(height: K.s4),
        ],
        if (view.debts.isNotEmpty) ...[
          ..._faster(view, shown),
          const SizedBox(height: K.s4),
        ],
        if (view.debts.isNotEmpty)
          MenuRow(
            icon: Icons.tune_rounded,
            title: 'More choices',
            subtitle: 'Order, a date to finish by and a chart',
            trailing: Icon(
              _more ? Icons.expand_less_rounded : Icons.expand_more_rounded,
              color: K.faint,
              semanticLabel: _more ? 'Hide' : 'Show',
            ),
            onTap: () => setState(() => _more = !_more),
          ),
        const SizedBox(height: K.s3),
        if (_more) ...[
          if (view.debts.length > 1 && payoff != null) ...[
            ..._order(view, shown),
            const SizedBox(height: K.s4),
          ],
          if (view.debts.isNotEmpty) ...[
            ..._tryOut(view, shown, today),
            const SizedBox(height: K.s4),
          ],
          if (payoff != null && payoff.steps.length > 2 && app.showBalance) ...[
            _chart(view, payoff),
            const SizedBox(height: K.s4),
          ],
        ],
        if (view.left.isNotEmpty && (_more || view.debts.isEmpty)) ...[
          const SectionTitle(
            'Not in this plan',
            subtitle: 'Cards you clear in full cost no interest',
          ),
          for (final d in view.left)
            MenuRow(
              icon: _icon(d),
              leading: _DebtBadge(d, app),
              title: d.name,
              subtitle: 'Owed ${shown(d.owed)}',
              value: TextButton(
                style: AdaptivePair.buttonStyle(context),
                onPressed: () => _save(app, _include(app.debtPlan, d, true)),
                child: Text('Add', semanticsLabel: 'Add ${d.name}'),
              ),
              onTap: () => pushPage(context, DebtTermsPage(d)),
            ),
          const SizedBox(height: K.s4),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'These are estimates. They assume the same rates, no new card spending, and no late, GST or prepayment charges. Check with the lender before a large payment.',
            style: K.small,
          ),
        ),
      ],
    );
  }

  Widget _leftOutHeader(_PlanView view, String Function(int) shown) {
    final app = view.app;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final d in view.left)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s1),
            child: AdaptivePair(
              primary: Text(
                'Leaves out ${d.name} (${shown(d.owed)})',
                style: K.headerNote,
              ),
              secondary: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: K.onTint,
                  backgroundColor: K.onTintTrack,
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: K.s3),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(K.rPill),
                  ),
                ),
                onPressed: () => _save(app, _include(app.debtPlan, d, true)),
                child: Text('Include', semanticsLabel: 'Include ${d.name}'),
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _notices(_PlanView view, String Function(int) shown) {
    final payoff = view.payoff, only = view.regularOnly;
    final chosen = view.plan.monthly;
    final todayKey = paymentDay(view.today);
    final notices = [
      if (chosen != null && chosen < view.regular)
        Notice(
          'Your regular payments add up to ${shown(view.regular)}, so the plan uses that instead of ${shown(chosen)}.',
          tone: K.noticeWarn,
        ),
      if (payoff != null)
        if (only != null)
          ?(switch (_gain(only, payoff, shown)) {
            final gain? => Notice(
              '$gain than making only the regular payments.',
              tone: K.badgeGreen,
              icon: Icons.trending_down_rounded,
            ),
            null => null,
          })
        else if (view.stuck.isNotEmpty)
          Notice(
            'With only the regular payments, ${_names(view.stuck)} would never be cleared. This plan clears everything.',
            tone: K.badgeGreen,
            icon: Icons.trending_down_rounded,
          ),
      for (final gap in view.gaps.take(2))
        Notice(
          gap.day.isBefore(todayKey)
              ? '${gap.debt.name}: about ${shown(gap.interest + gap.fee)} is overdue from its renewal on ${fullDate(gap.day)}.'
              : '${gap.debt.name}: set aside about ${shown(gap.short)} more for its renewal on ${fullDate(gap.day)}.',
          tone: K.noticeWarn,
          icon: Icons.event_outlined,
        ),
    ];
    return [
      for (final notice in notices) ...[notice, const SizedBox(height: K.s2)],
    ];
  }

  Widget _payNow(_PlanView view, String Function(int) shown) {
    final app = view.app, payoff = view.payoff;
    final todayKey = paymentDay(view.today);
    int dueNow(OwedDebt d) =>
        payoff == null ? nextPaymentDue(d, view.today) : payoff.now[d.id] ?? 0;
    final total = view.debts.fold(0, (sum, d) => sum + dueNow(d));
    final paid = view.balances.any((d) => d.included && d.paidThisMonth > 0);
    final extra = view.monthly > view.regular || _once > 0;
    String? dueLabel(OwedDebt d) {
      final due = d.due;
      if (due == null) return d.overdue ? 'Overdue' : null;
      final day = paymentDay(due);
      final late = d.overdue || day.isBefore(todayKey);
      if (d.source == DebtSource.pledge) {
        return late
            ? 'Renewal overdue · ${fullDate(due)}'
            : 'Renews ${fullDate(due)}';
      }
      return late ? 'Overdue · due ${fullDate(due)}' : 'Due ${fullDate(due)}';
    }

    bool soon(OwedDebt d) {
      final due = d.due;
      return d.overdue ||
          (due != null && paymentDay(due).difference(todayKey).inDays <= 30);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          paid ? 'Still to pay this month' : 'Pay this month',
          subtitle: extra && view.debts.length > 1 && payoff != null
              ? 'Extra money goes to ${view.debts.first.name} first'
              : null,
          note: total == 0 ? null : shown(total),
        ),
        ...divided([
          for (final d in view.debts)
            MenuRow(
              icon: _icon(d),
              leading: _DebtBadge(d, app),
              title: d.name,
              // One date a row: what is due soon, or else when it ends.
              subtitle:
                  (soon(d) ? dueLabel(d) : null) ??
                  switch (payoff?.cleared[d.id]) {
                    final day? => 'Done by ${monthYear(day)}',
                    null => dueLabel(d),
                  },
              value: Column(
                crossAxisAlignment: AdaptivePair.isLarge(context)
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  MoneyLabel(switch (dueNow(d)) {
                    0 =>
                      d.paidThisMonth > 0
                          ? 'Paid'
                          : payoff != null
                          ? 'Later'
                          : 'No fixed due',
                    final now => shown(now),
                  }, style: K.amount),
                  MoneyLabel('${shown(d.owed)} left', style: K.small),
                ],
              ),
              onTap: () => pushPage(context, DebtTermsPage(d)),
            ),
        ]),
      ],
    );
  }

  List<Widget> _order(_PlanView view, String Function(int) shown) {
    final chosen = view.plan.first;
    final byRate = view.pay(first: PayFirst.interest);
    final bySize = view.pay(first: PayFirst.smallest);
    String? note;
    if (byRate != null && bySize != null) {
      final saved = bySize.interest - byRate.interest;
      final sooner = monthsInWords(
        monthsBetween(bySize.cleared.values.first, byRate.cleared.values.first),
      );
      final cost = saved >= 100
          ? 'costs about ${shown(saved)} more interest'
          : 'costs about the same';
      note = chosen == PayFirst.interest
          ? saved >= 100
                ? 'Saves about ${shown(saved)} of interest compared with the smallest balance first.'
                : 'Both orders cost about the same here.'
          : sooner == null
          ? 'This order $cost.'
          : 'Your first debt ends $sooner sooner, and this order $cost.';
    }
    return [
      const SectionTitle('Which one first'),
      PillChoices(
        options: [for (final f in PayFirst.values) f.label],
        selected: chosen.label,
        onSelected: (label) => _save(
          view.app,
          view.app.debtPlan.copyWith(
            first: PayFirst.values.firstWhere((f) => f.label == label),
          ),
        ),
      ),
      if (note != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(K.rowPad, K.s1, K.rowPad, 0),
          child: Text(note, style: K.small),
        ),
    ];
  }

  /// One larger monthly amount and one payment today, at most, and the rates
  /// that are still missing.
  List<Widget> _faster(_PlanView view, String Function(int) shown) {
    final app = view.app, payoff = view.payoff, monthly = view.monthly;
    final rows = <Widget>[];
    void row(IconData icon, String title, String? about, VoidCallback? onTap) =>
        rows.add(
          MenuRow(icon: icon, title: title, subtitle: about, onTap: onTap),
        );

    const step = 50000;
    final usual = (_usualLeft ?? 0) ~/ step * step;
    if (usual >= monthly + step) {
      final faster = view.pay(extra: usual - monthly);
      row(
        Icons.savings_outlined,
        'Pay ${shown(usual)} a month',
        [
          if (faster != null) 'Debt-free by ${monthYear(faster.day)}',
          'You usually have about this much left, before savings',
        ].join('. '),
        () => _save(app, app.debtPlan.copyWith(monthly: usual)),
      );
    }
    if (rows.isEmpty && payoff != null && monthly > 0) {
      for (final extra in extraSteps(monthly)) {
        final faster = view.pay(extra: extra);
        final gain = faster == null ? null : _gain(payoff, faster, shown);
        if (gain == null) continue;
        row(
          Icons.add_rounded,
          'Pay ${shown(extra)} more a month',
          gain,
          () => _save(app, app.debtPlan.copyWith(monthly: monthly + extra)),
        );
        break;
      }
    }
    if (_spare case final spare? when _once == 0) {
      final amount = math.min(spare.amount, view.owed);
      final faster = view.pay(lump: amount);
      final gain = payoff == null || faster == null
          ? null
          : _gain(payoff, faster, shown);
      if (gain != null) {
        row(
          Icons.account_balance_wallet_outlined,
          'Pay ${shown(amount)} today from ${spare.account.name}',
          '$gain. Your usual spending and planned payments stay covered.',
          () => _setOnce(amount),
        );
      }
    }
    final assumed = view.debts.where((d) => d.rateAssumed).toList();
    if (assumed.isNotEmpty) {
      row(
        Icons.percent_rounded,
        assumed.length == 1
            ? 'Add the interest rate of ${assumed.single.name}'
            : 'Add the interest rates of ${assumed.length} debts',
        'The plan guesses them for now',
        () => pushPage(context, DebtTermsPage(assumed.first)),
      );
    }

    final once = _once == 0 ? null : view.pay(lump: 0);
    return [
      if (rows.isNotEmpty || _once > 0) const SectionTitle('Finish sooner'),
      ...divided(rows),
      if (_once > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(K.rowPad, K.s2, K.rowPad, 0),
          child: AdaptivePair(
            primary: Text(
              [
                'This plan counts ${shown(_once)} paid today',
                if (once != null && payoff != null)
                  _gain(once, payoff, shown) ?? 'No real difference',
                'Record it once you have paid.',
              ].join('. '),
              style: K.small,
            ),
            secondary: TextButton(
              style: AdaptivePair.buttonStyle(context),
              onPressed: () => _setOnce(0),
              child: const Text('Clear'),
            ),
          ),
        ),
    ];
  }

  /// A one-time payment, a date to finish by and a cheaper way to owe a card.
  List<Widget> _tryOut(
    _PlanView view,
    String Function(int) shown,
    DateTime today,
  ) {
    final app = view.app, payoff = view.payoff, monthly = view.monthly;
    final first = view.debts.first;
    final card = view.debts
        .where((d) => d.source == DebtSource.card && d.rateBps >= 2400)
        .firstOrNull;
    final cardEnds = card == null ? null : payoff?.cleared[card.id];
    final target = _target;
    final needed = target == null
        ? null
        : monthlyToFinishBy(
            view.balances,
            today: today,
            target: target,
            first: view.plan.first,
          );
    final rounded = needed == null ? null : (needed / 10000).ceil() * 10000;
    return [
      const SectionTitle('Try a change'),
      EditRow(
        'One-time payment',
        _once == 0 ? 'Try an amount' : shown(_once),
        note: _once == 0 ? null : 'To ${first.name}, in the plan above',
        onTap: () => _editOnce(view),
      ),
      const SegmentGap(),
      EditRow(
        'Be debt-free by',
        target == null ? 'Choose a date' : fullDate(target),
        onTap: () => _pickTarget(today),
      ),
      if (target != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: rounded == null || rounded <= monthly
              ? Text(
                  rounded == null
                      ? 'That date is too soon to work out a monthly amount.'
                      : '${shown(monthly)} a month is enough for this date.',
                  style: K.small,
                )
              : AdaptivePair(
                  primary: Text(
                    'Needs ${shown(rounded)} a month, ${shown(rounded - monthly)} more than now.',
                    style: K.small,
                  ),
                  secondary: TextButton(
                    style: AdaptivePair.buttonStyle(context),
                    onPressed: () =>
                        _save(app, app.debtPlan.copyWith(monthly: rounded)),
                    child: const Text('Use this'),
                  ),
                ),
        ),
      if (card != null &&
          cardEnds != null &&
          monthsBetween(today, cardEnds) >= 3)
        MenuRow(
          icon: Icons.support_agent_rounded,
          title: 'Ask for an EMI on ${card.name}',
          subtitle:
              'It costs about ${shown(card.owed * card.rateBps ~/ 120000)} of interest a month now. A card EMI often has a lower rate, so compare the rate and the fee.',
        ),
    ];
  }

  Widget _chart(_PlanView view, DebtPayoff payoff) {
    final only = view.regularOnly;
    final longest = only != null && only.steps.length > payoff.steps.length
        ? only
        : payoff;
    final every = (longest.steps.length / 48).ceil();
    List<({DateTime day, int owed})> thin(DebtPayoff p) => [
      for (var i = 0; i < p.steps.length; i += every) p.steps[i],
      if ((p.steps.length - 1) % every != 0) p.steps.last,
    ];
    final slots = thin(longest), plan = thin(payoff);
    final regular = only == null ? null : thin(only);
    final selected = _slot;
    final at = selected != null && selected < slots.length ? selected : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'What you will owe',
          note: at == null
              ? null
              : '${monthYear(slots[at].day)} · ${shortRupees(at < plan.length ? plan[at].owed : 0)}',
        ),
        const SizedBox(height: K.s2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: StatChart(
            fromZero: true,
            selected: at,
            onSelected: (i) => setState(() => _slot = i),
            slots: [
              for (final s in slots)
                (short: monthYear(s.day), tiny: null, full: monthYear(s.day)),
            ],
            series: [
              StatSeries('This plan', context.tintInk, [
                for (final s in plan) s.owed,
              ]),
              if (regular != null)
                StatSeries('Regular payments only', K.faint, [
                  for (final s in regular) s.owed,
                ], dashed: true),
            ],
          ),
        ),
      ],
    );
  }
}
