import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/gold_loan.dart';
import '../../../domain/gold_weight.dart';
import '../../../domain/ledger.dart';
import '../../../domain/loan_type.dart';
import '../../../domain/money.dart';
import '../../../domain/planner.dart';
import '../../common/account_identity.dart';
import '../../common/app_services.dart';
import '../../common/bank_fields.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/empty_state.dart';
import '../../common/eyebrow.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
import '../../common/loan_fields.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/sheet_select_field.dart';
import '../../common/sub_page.dart';
import '../../theme.dart' show K;
import '../planner/payment_shortfall.dart';
import '../planner/plan_presentation.dart';
import '../../common/full_date.dart';
import '../../common/press_scale.dart';
import '../../common/control_animation.dart';

part 'pledge_form.dart';
part 'pledge_payment_form.dart';
part 'payoff_screen.dart';

void _open(BuildContext context, Widget page) {
  HapticFeedback.selectionClick();
  pushPage(context, page);
}

String _value(AppController app, int p) =>
    app.showBalance ? planAmount(p) : K.masked;

DateTime get _today => DateUtils.dateOnly(DateTime.now());

Widget _dateField(
  BuildContext context,
  String label,
  DateTime value,
  ValueChanged<DateTime> change, {
  DateTime? first,
  DateTime? last,
}) {
  return PressInk(
    borderRadius: BorderRadius.circular(K.rSm),
    onTap: () async {
      final min = first ?? DateTime(1900), max = last ?? DateTime(2200);
      final picked = await showDatePicker(
        context: context,
        firstDate: min,
        lastDate: max,
        initialDate: value.isBefore(min)
            ? min
            : value.isAfter(max)
            ? max
            : value,
      );
      if (picked != null && context.mounted) change(picked);
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: K.label),
                const SizedBox(height: 2),
                Text(fullDate(value), style: K.bodyStrong),
              ],
            ),
          ),
          Icon(Icons.calendar_today_outlined, size: 18, color: K.muted),
        ],
      ),
    ),
  );
}

Widget _field(
  String label,
  ValueChanged<String> change, {
  String initial = '',
  bool numeric = false,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: TextFormField(
    initialValue: initial,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    decoration: InputDecoration(labelText: label),
    onChanged: change,
  ),
);

void _message(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

void _cancelReminder(WidgetRef ref, GoldLoan loan) {
  ref
      .read(deviceServicesProvider)
      ?.cancelReminder(
        PlannerItem(
          id: loan.id,
          workspace: 'me',
          type: PlanType.loan,
          title: loan.title,
          date: loan.terms.last.renewal,
        ),
      )
      .catchError((_) {});
}

class _ResponsivePair extends StatelessWidget {
  const _ResponsivePair({
    required this.primary,
    required this.secondaryBuilder,
  });

  final Widget primary;
  final Widget Function(bool stacked) secondaryBuilder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stack =
          constraints.maxWidth < 230 ||
          MediaQuery.textScalerOf(context).scale(14) > 19;
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            primary,
            const SizedBox(height: 8),
            secondaryBuilder(true),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: primary),
          const SizedBox(width: 12),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .44),
            child: secondaryBuilder(false),
          ),
        ],
      );
    },
  );
}

class GoldLoansScreen extends ConsumerStatefulWidget {
  const GoldLoansScreen({super.key});
  @override
  ConsumerState<GoldLoansScreen> createState() => _GoldLoansState();
}

class _GoldLoansState extends ConsumerState<GoldLoansScreen> {
  String? borrower;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final today = _today;
    final loans = app.goldLoans;
    final borrowers = loans.map((l) => l.borrower).toSet().toList();
    final selected = loans
        .where((l) => borrower == null || l.borrower == borrower)
        .toList();

    bool isClosed(GoldLoan loan) {
      final b = loan.balance(today);
      return b.principal + b.interest == 0;
    }

    final activeLoans = selected.where((l) => !isClosed(l)).toList()
      ..sort((a, b) => a.terms.last.renewal.compareTo(b.terms.last.renewal));
    final closedLoans = selected.where(isClosed).toList();

    final totalPrincipal = activeLoans.fold(
      0,
      (sum, l) => sum + l.balance(today).principal,
    );
    final totalInterest = activeLoans.fold(
      0,
      (sum, l) => sum + l.balance(today).interest,
    );
    final totalDue = totalPrincipal + totalInterest;
    final totalMg = activeLoans.fold(
      0,
      (sum, l) => sum + l.pieces.fold(0, (s, p) => s + p.mg),
    );
    final dueSoonCount = activeLoans
        .where(
          (l) => !l.terms.last.renewal.isAfter(
            today.add(const Duration(days: 30)),
          ),
        )
        .length;

    Widget buildLoanCard(GoldLoan loan) {
      final balance = loan.balance(today);
      final closed = balance.principal + balance.interest == 0;
      final renewal = DateUtils.dateOnly(loan.terms.last.renewal);
      final overdue = !closed && renewal.isBefore(today);
      final dueSoon =
          !closed &&
          !overdue &&
          !renewal.isAfter(today.add(const Duration(days: 30)));
      final weightMg = loan.pieces.fold(0, (s, p) => s + p.mg);
      final rateText = '${loan.terms.last.rateBps / 100}% p.a.';
      final metaParts = [
        loan.lender,
        if (weightMg > 0) goldWeight(weightMg),
        if (loan.reference.isNotEmpty) loan.reference,
      ];

      final Widget statusWidget;
      if (loan.collected != null) {
        statusWidget = KBadge('Gold collected', tone: K.badgeGreen);
      } else if (closed) {
        statusWidget = KBadge('Collection pending', tone: K.badgeAmber);
      } else if (overdue) {
        statusWidget = KBadge('Renewal overdue', tone: K.badgeRed);
      } else if (dueSoon) {
        statusWidget = KBadge(
          'Renews ${planDateLabel(renewal, now: today)}',
          tone: K.badgeAmber,
        );
      } else {
        statusWidget = Text(
          'Renews ${planDateLabel(renewal, now: today)}',
          style: K.small,
        );
      }

      return KCard(
        padding: EdgeInsets.zero,
        borderColor: overdue
            ? K.destructive.withValues(alpha: .45)
            : dueSoon
            ? K.badgeAmber.fg.withValues(alpha: .45)
            : K.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PressInk(
              onTap: () => _open(context, GoldPledgeScreen(loan.id)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ProductBadge.pledge(loan.lender, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _ResponsivePair(
                        primary: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              loan.title,
                              style: K.title.copyWith(
                                color: closed ? K.muted : K.text,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              metaParts.join(' · '),
                              style: K.small,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                        secondaryBuilder: (stacked) => Column(
                          crossAxisAlignment: stacked
                              ? CrossAxisAlignment.start
                              : CrossAxisAlignment.end,
                          children: [
                            if (!closed) ...[
                              MoneyLabel(
                                _value(
                                  app,
                                  balance.principal + balance.interest,
                                ),
                                style: K.amount,
                              ),
                              const SizedBox(height: 4),
                            ],
                            statusWidget,
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 2),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: K.muted,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!closed) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Principal ${_value(app, balance.principal)} · Interest ${_value(app, balance.interest)} · $rateText',
                      style: K.small,
                    ),
                    TextButton.icon(
                      onPressed: () => _open(context, _PaymentForm(loan.id)),
                      icon: const Icon(Icons.payments_outlined, size: 17),
                      label: const Text('Record payment'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    return SubPage(
      title: 'Gold loans',
      subtitle: loans.isEmpty
          ? 'Private gold pledges and interest'
          : [
              '${activeLoans.length} active',
              if (totalMg > 0) goldWeight(totalMg),
              if (closedLoans.isNotEmpty) '${closedLoans.length} closed',
            ].join(' · '),
      actions: [
        if (loans.isNotEmpty)
          IconButton(
            tooltip: 'Compare payoff plans',
            icon: const Icon(Icons.timeline_rounded),
            onPressed: () => _open(
              context,
              _PayoffScreen(selected.map((l) => l.id).toList()),
            ),
          ),
        if (app.workspace == 'me')
          IconButton(
            tooltip: 'Add pledge',
            icon: const Icon(Icons.add_rounded),
            onPressed: () => _open(context, const PledgeForm()),
          ),
      ],
      children: [
        if (loans.isEmpty)
          EmptyState(
            title: 'No gold pledges yet',
            message: 'Start with the principal and unpaid interest on your latest pledge receipt.',
            icon: Icons.diamond_outlined,
            actionLabel: app.workspace == 'me' ? 'Add pledge' : null,
            onAction: app.workspace == 'me'
                ? () => _open(context, const PledgeForm())
                : null,
          )
        else ...[
          KCard(
            borderColor: K.border,
            padding: const EdgeInsets.all(14),
            child: _ResponsivePair(
              primary: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    activeLoans.isEmpty
                        ? 'All pledges closed'
                        : 'Outstanding pledges',
                    style: K.bodyStrong,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    activeLoans.isEmpty
                        ? '${closedLoans.length} closed'
                        : 'Principal ${_value(app, totalPrincipal)} · Interest ${_value(app, totalInterest)}',
                    style: K.small,
                  ),
                ],
              ),
              secondaryBuilder: (stacked) => activeLoans.isEmpty
                  ? const SizedBox.shrink()
                  : MoneyLabel(_value(app, totalDue), style: K.h2),
            ),
          ),
          if (dueSoonCount > 0) ...[
            const SizedBox(height: 10),
            Notice(
              '$dueSoonCount ${dueSoonCount == 1 ? 'pledge needs' : 'pledges need'} renewal review within 30 days.',
              tone: K.noticeWarn,
              icon: Icons.event_available_outlined,
            ),
          ],
          if (borrowers.length > 1) ...[
            const SizedBox(height: 14),
            PillChoices(
              options: ['All borrowers', ...borrowers],
              selected: borrower ?? 'All borrowers',
              onSelected: (v) =>
                  setState(() => borrower = v == 'All borrowers' ? null : v),
            ),
          ],
          const SizedBox(height: 18),
          if (activeLoans.isNotEmpty) ...[
            if (closedLoans.isNotEmpty)
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 10),
                child: Eyebrow('Active pledges'),
              ),
            for (var i = 0; i < activeLoans.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              buildLoanCard(activeLoans[i]),
            ],
          ],
          if (closedLoans.isNotEmpty) ...[
            if (activeLoans.isNotEmpty) const SizedBox(height: 20),
            const Padding(
              padding: EdgeInsets.only(left: 4, bottom: 10),
              child: Eyebrow('Closed'),
            ),
            for (var i = 0; i < closedLoans.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              buildLoanCard(closedLoans[i]),
            ],
          ],
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => _open(
                  context,
                  _PayoffScreen(selected.map((l) => l.id).toList()),
                ),
                icon: const Icon(Icons.timeline_rounded),
                label: const Text('Compare payoff plans'),
              ),
              if (app.workspace == 'me')
                FilledButton.icon(
                  onPressed: () => _open(context, const PledgeForm()),
                  icon: const Icon(Icons.add),
                  label: const Text('Add pledge'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class GoldPledgeScreen extends ConsumerStatefulWidget {
  const GoldPledgeScreen(this.id, {super.key});
  final String id;
  @override
  ConsumerState<GoldPledgeScreen> createState() => _PledgeDetailState();
}

class _PledgeDetailState extends ConsumerState<GoldPledgeScreen> {
  DateTime day = _today;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final loan = app.goldLoans.where((l) => l.id == widget.id).firstOrNull;
    if (loan == null) {
      return const SubPage(title: 'Gold loan unavailable', children: []);
    }
    final terms = loan.terms.last;
    final balance = loan.balance(day);
    final current = loan.balance(_today);
    final closed = current.principal + current.interest == 0;
    final asOf = loan.terms.lastWhere(
      (t) => !DateUtils.dateOnly(t.start).isAfter(day),
    );
    final renewalBalance = loan.balance(asOf.renewal);
    final renewalDate = DateUtils.dateOnly(asOf.renewal);
    final overdue = !closed && renewalDate.isBefore(_today);
    final dueSoon =
        !closed &&
        !overdue &&
        !renewalDate.isAfter(_today.add(const Duration(days: 30)));
    final weeks = math.max(
      1,
      (renewalDate.difference(_today).inDays / 7).ceil(),
    );
    final month = loan.payments
        .where(
          (p) => p.date.year == _today.year && p.date.month == _today.month,
        )
        .toList();
    final monthPrincipal = month.fold(0, (s, p) => s + p.principal);
    final monthInterest = month.fold(0, (s, p) => s + p.interest);
    final totalWeight = loan.pieces.fold(0, (s, p) => s + p.mg);
    final sortedPayments = loan.payments.toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    final KBadge statusBadge;
    if (loan.collected != null) {
      statusBadge = KBadge('Gold collected', tone: K.badgeGreen);
    } else if (closed) {
      statusBadge = KBadge('Collection pending', tone: K.badgeAmber);
    } else if (overdue) {
      statusBadge = KBadge('Renewal overdue', tone: K.badgeRed);
    } else if (dueSoon) {
      statusBadge = KBadge('Renewal due soon', tone: K.badgeAmber);
    } else {
      statusBadge = KBadge('Active', tone: K.badgeGreen);
    }

    return SubPage(
      title: loan.title,
      subtitle: [
        loan.lender,
        loan.branch,
        loan.reference,
      ].where((s) => s.isNotEmpty).join(' · '),
      actions: [
        if (app.workspace == 'me')
          IconButton(
            tooltip: 'Edit pledge',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _open(context, PledgeForm.edit(loan)),
          ),
      ],
      children: [
        KCard(
          borderColor: overdue
              ? K.destructive.withValues(alpha: .45)
              : dueSoon
              ? K.badgeAmber.fg.withValues(alpha: .45)
              : K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProductBadge.pledge(loan.lender, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ResponsivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Gold pledge · ${loan.lender}', style: K.title),
                          const SizedBox(height: 2),
                          Text(
                            'Started ${fullDate(loan.startDate)} · ${asOf.rateBps / 100}% p.a.',
                            style: K.small,
                          ),
                        ],
                      ),
                      secondaryBuilder: (_) => statusBadge,
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text('Estimated to close', style: K.label),
              const SizedBox(height: 4),
              MoneyLabel(
                _value(app, balance.principal + balance.interest),
                style: K.h1,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 20,
                runSpacing: 8,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Principal', style: K.small),
                      const SizedBox(height: 2),
                      MoneyLabel(
                        _value(app, balance.principal),
                        style: K.bodyStrong,
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Unpaid interest', style: K.small),
                      const SizedBox(height: 2),
                      MoneyLabel(
                        _value(app, balance.interest),
                        style: K.bodyStrong.copyWith(
                          color: balance.interest > 0
                              ? K.badgeAmber.fg
                              : K.text,
                        ),
                      ),
                    ],
                  ),
                  if (totalWeight > 0)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Gold weight', style: K.small),
                        const SizedBox(height: 2),
                        Text(goldWeight(totalWeight), style: K.bodyStrong),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (!closed) ...[
          FilledButton.icon(
            onPressed: () => _open(context, _PaymentForm(loan.id)),
            icon: const Icon(Icons.payments_outlined),
            label: const Text('Preview or record payment'),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: () => _open(context, PledgeForm.renew(loan)),
                icon: const Icon(Icons.autorenew_rounded),
                label: const Text('Record renewal'),
              ),
              OutlinedButton.icon(
                onPressed: () => _open(context, _PayoffScreen([loan.id])),
                icon: const Icon(Icons.timeline_rounded),
                label: const Text('Plan payoff'),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.notifications_outlined),
                label: const Text('Set renewal reminder'),
                onPressed: () async {
                  final due = DateUtils.dateOnly(terms.renewal);
                  if (!due.isAfter(_today)) {
                    _message(
                      context,
                      'Renewal is due. Review the pledge terms.',
                    );
                    return;
                  }
                  final defaultDate = due.subtract(const Duration(days: 7));
                  final date = await showDatePicker(
                    context: context,
                    initialDate: defaultDate.isBefore(_today)
                        ? _today
                        : defaultDate,
                    firstDate: _today,
                    lastDate: due,
                  );
                  if (date == null || !context.mounted) return;
                  var saved = false;
                  try {
                    saved =
                        await ref
                            .read(deviceServicesProvider)
                            ?.scheduleReminder(
                              PlannerItem(
                                id: loan.id,
                                workspace: 'me',
                                type: PlanType.loan,
                                title: loan.title,
                                date: date,
                              ),
                            ) ??
                        false;
                  } catch (_) {
                    saved = false;
                  }
                  if (context.mounted) {
                    _message(
                      context,
                      saved
                          ? 'Renewal reminder set'
                          : 'Could not schedule this reminder.',
                    );
                  }
                },
              ),
            ],
          ),
        ] else if (loan.collected == null)
          FilledButton.icon(
            onPressed: () => app.collectGold(loan),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('Mark gold collected'),
          )
        else
          Notice(
            'Gold collected on ${fullDate(loan.collected!)}',
            tone: K.badgeGreen,
            icon: Icons.check_circle_outline_rounded,
          ),
        if (month.isNotEmpty) ...[
          const SizedBox(height: 14),
          Notice(
            'Paid this month · Principal ${_value(app, monthPrincipal)} · Interest ${_value(app, monthInterest)}',
            tone: K.badgeGreen,
            icon: Icons.check_circle_outline_rounded,
          ),
        ],
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('ESTIMATE & RENEWAL'),
        ),
        KCard(
          borderColor: K.border,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: Column(
            children: [
              _dateField(
                context,
                'Estimate as of',
                day,
                (d) => setState(() => day = d),
                first: loan.terms.first.start,
              ),
              const Divider(height: 1),
              DetailRow('Principal', _value(app, balance.principal)),
              const Divider(height: 1),
              DetailRow(
                'Estimated unpaid interest',
                _value(app, balance.interest),
              ),
              const Divider(height: 1),
              DetailRow(
                'Estimated to close',
                _value(app, balance.principal + balance.interest),
              ),
              const Divider(height: 1),
              DetailRow('Interest due', fullDate(asOf.interestDue)),
              const Divider(height: 1),
              DetailRow('Renew by', fullDate(asOf.renewal)),
              const Divider(height: 1),
              DetailRow(
                'Estimated interest at renewal',
                _value(app, renewalBalance.interest),
              ),
              const Divider(height: 1),
              DetailRow(
                'To pay at renewal',
                '${_value(app, renewalBalance.interest + asOf.fee)} incl. fee',
              ),
              if (!closed &&
                  asOf == terms &&
                  !terms.renewal.isBefore(_today)) ...[
                const Divider(height: 1),
                DetailRow(
                  'To set aside by renewal',
                  '${_value(app, ((renewalBalance.interest + terms.fee) / weeks).ceil())}/week',
                ),
              ],
            ],
          ),
        ),
        if (loan.pieces.isNotEmpty) ...[
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow('PLEDGED GOLD · ${goldWeight(totalWeight)}'),
          ),
          KCard(
            borderColor: K.border,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < loan.pieces.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 60),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: K.badgeAmber.bg,
                            borderRadius: BorderRadius.circular(K.rSm),
                          ),
                          child: Icon(
                            Icons.diamond_outlined,
                            size: 18,
                            color: K.badgeAmber.fg,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(loan.pieces[i].name, style: K.bodyStrong),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          goldWeight(loan.pieces[i].mg),
                          style: K.bodyStrong.copyWith(color: K.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('PLEDGE TERMS'),
        ),
        KCard(
          borderColor: K.border,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, term) in loan.terms.reversed.indexed) ...[
                if (i > 0) const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ResponsivePair(
                        primary: Text(
                          '${fullDate(term.start)} · ${term.rateBps / 100}% per year',
                          style: K.bodyStrong,
                        ),
                        secondaryBuilder: (_) => Text(
                          'Renew ${fullDate(term.renewal)}',
                          style: K.small,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          'Expected fee ${_value(app, term.fee)}',
                          if (term.paidFee > 0)
                            'Fee paid ${_value(app, term.paidFee)}',
                          term.note,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        style: K.small,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('PAYMENT HISTORY'),
        ),
        if (sortedPayments.isEmpty)
          const Notice('No payments recorded for this pledge yet.')
        else
          KCard(
            borderColor: K.border,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, p) in sortedPayments.indexed) ...[
                  if (i > 0) const Divider(height: 1),
                  Builder(
                    builder: (context) {
                      final account = app.accounts
                          .where((a) => a.id == p.account)
                          .firstOrNull;
                      final totalPaid = p.principal + p.interest;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: _ResponsivePair(
                          primary: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${fullDate(p.date)} · ${p.payer}',
                                style: K.bodyStrong,
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  if (account != null) ...[
                                    AccountBadge(account, size: 16),
                                    const SizedBox(width: 6),
                                  ],
                                  Expanded(
                                    child: Text(
                                      '${account?.name ?? p.account} · Principal ${_value(app, p.principal)} · Interest ${_value(app, p.interest)}',
                                      style: K.small,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          secondaryBuilder: (_) => MoneyLabel(
                            _value(app, totalPaid),
                            style: K.amount,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
