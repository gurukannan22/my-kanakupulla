import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/dialog_actions.dart';
import '../../common/form_page.dart';
import '../../common/segment_gap.dart';
import '../../common/edit_row.dart';
import '../../common/menu_row.dart';
import '../../common/section_title.dart';
import '../../common/header_block.dart';
import '../../common/soft_button.dart';
import '../../common/picker_field.dart';
import '../../common/adaptive_pair.dart';
import '../../common/amount_field.dart';
import '../../common/color_strip.dart';
import '../../common/calendar_date_field.dart';
import '../explore/app_features.dart';
import '../../../application/app_controller.dart';
import '../../../domain/gold_loan.dart';
import '../../../domain/gold_weight.dart';
import '../../../domain/ledger.dart';
import '../../../domain/loan_type.dart';
import '../../../domain/money.dart';
import '../../../domain/planner.dart';
import '../../common/add_action.dart';
import '../../common/account_identity.dart';
import '../../common/app_services.dart';
import '../../common/bank_fields.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/empty_state.dart';
import '../../common/loan_fields.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/sheet_select_field.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../planner/payment_shortfall.dart';
import '../planner/plan_presentation.dart';
import '../../common/full_date.dart';
import '../../common/press_scale.dart';
import '../../common/control_animation.dart';
import '../../common/page_tint.dart';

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
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: PickerField(
      label: label,
      value: fullDate(value),
      onOpen: () async {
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
    ),
  );
}

Widget _field(
  String label,
  ValueChanged<String> change, {
  String initial = '',
  bool numeric = false,
  bool amount = false,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: amount
      ? AmountField(labelText: label, initialValue: initial, onChanged: change)
      : TextFormField(
          initialValue: initial,
          keyboardType: numeric
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          decoration: InputDecoration(labelText: label),
          onChanged: change,
        ),
);

/// Two fields side by side.
Widget _pair(Widget a, Widget b) =>
    AdaptivePair(top: true, primary: a, secondary: b);

void _message(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

void _cancelReminder(WidgetRef ref, GoldLoan loan) {
  final device = ref.read(deviceServicesProvider);
  device?.cancelReminder(renewalReminder(loan)).catchError((_) {});
  device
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

/// Asks for a reminder a week before the renewal, replacing the last one.
void _remindOfRenewal(WidgetRef ref, String id) {
  final loan = ref
      .read(bookControllerProvider)
      .goldLoans
      .where((l) => l.id == id)
      .firstOrNull;
  if (loan == null) return;
  ref
      .read(deviceServicesProvider)
      ?.scheduleReminder(renewalReminder(loan))
      .ignore();
}

/// A pledge's weight in milligrams.
int _weight(GoldLoan loan) => loan.pieces.fold(0, (s, p) => s + p.mg);

/// One pledge in the gold colour, with its renewal and payment below.
class PledgeStrip extends StatelessWidget {
  const PledgeStrip(this.loan, {super.key, required this.app});
  final GoldLoan loan;
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final today = _today;
    final balance = loan.balance(today);
    final renewal = DateUtils.dateOnly(loan.terms.last.renewal);
    final overdue = renewal.isBefore(today);
    final soon = !renewal.isAfter(today.add(const Duration(days: 30)));
    final weight = _weight(loan);
    final ink = soon ? K.destructive : K.text;
    return ColorStrip(
      color: AppFeature.goldLoans.color,
      leading: ProductBadge.pledge(loan.lender, size: 38),
      title: loan.title,
      subtitle: [
        if (!loan.title.contains(loan.lender)) loan.lender,
        if (weight > 0) goldWeight(weight),
        if (loan.reference.isNotEmpty) loan.reference,
      ].join(' · '),
      amount: _value(app, balance.principal + balance.interest),
      onTap: () => _open(context, GoldPledgeScreen(loan.id)),
      foot: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, K.s4, 0),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.event_outlined, size: 19, color: ink),
                const SizedBox(width: K.s2),
                Flexible(
                  child: Text(
                    overdue
                        ? 'Renewal overdue'
                        : 'Renews ${planDateLabel(renewal, now: today)}',
                    style: K.label.copyWith(
                      color: ink,
                      fontWeight: soon ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            TextButton(
              style: AdaptivePair.buttonStyle(context),
              onPressed: () => _open(context, _PaymentForm(loan.id)),
              child: const Text('Record payment'),
            ),
          ],
        ),
      ),
    );
  }
}

class GoldLoansScreen extends ConsumerStatefulWidget implements TintedPage {
  const GoldLoansScreen({super.key});
  @override
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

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
    final totalMg = activeLoans.fold(0, (sum, l) => sum + _weight(l));
    final dueSoonCount = activeLoans
        .where(
          (l) => !l.terms.last.renewal.isAfter(
            today.add(const Duration(days: 30)),
          ),
        )
        .length;

    void addPledge() => _open(context, const PledgeForm());
    final mine = app.workspace == 'me';

    return SubPage(
      title: 'Gold loans',
      hero: loans.isEmpty
          ? null
          : activeLoans.isEmpty
          ? Text('All pledges closed', style: K.h2.copyWith(color: K.onTint))
          : HeaderFigure(
              label: 'Outstanding pledges',
              figure: Text(_value(app, totalDue), style: K.heroAmount),
              note:
                  'Principal ${_value(app, totalPrincipal)} · Interest ${_value(app, totalInterest)}',
            ),
      bottom: loans.isEmpty
          ? null
          : SoftButton(
              icon: Icons.timeline_rounded,
              label: 'Payoff plans',
              onPressed: () => _open(
                context,
                _PayoffScreen(selected.map((l) => l.id).toList()),
              ),
            ),
      add: mine
          ? AddAction(
              label: 'Pledge',
              tooltip: 'Add pledge',
              onPressed: addPledge,
            )
          : null,
      children: [
        if (loans.isEmpty)
          EmptyState(
            title: 'No gold pledges yet',
            message: 'Start with the principal and unpaid interest on your latest pledge receipt.',
            icon: Icons.diamond_outlined,
            actionLabel: mine ? 'Add pledge' : null,
            onAction: mine ? addPledge : null,
          )
        else ...[
          if (borrowers.length > 1) ...[
            PillChoices(
              options: ['All borrowers', ...borrowers],
              selected: borrower ?? 'All borrowers',
              onSelected: (v) =>
                  setState(() => borrower = v == 'All borrowers' ? null : v),
            ),
            const SizedBox(height: K.s3),
          ],
          if (dueSoonCount > 0) ...[
            Notice(
              '$dueSoonCount ${dueSoonCount == 1 ? 'pledge needs' : 'pledges need'} renewal review within 30 days.',
              tone: K.noticeWarn,
              icon: Icons.event_available_outlined,
            ),
            const SizedBox(height: K.s2),
          ],
          if (activeLoans.isNotEmpty) ...[
            SectionTitle(
              'Active pledges',
              note: [
                '${activeLoans.length} active',
                if (totalMg > 0) goldWeight(totalMg),
              ].join(' · '),
            ),
            for (final loan in activeLoans)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PledgeStrip(loan, app: app),
              ),
            const SizedBox(height: K.s3),
          ],
          if (closedLoans.isNotEmpty) ...[
            SectionTitle('Closed', note: '${closedLoans.length} closed'),
            for (final loan in closedLoans)
              MenuRow(
                icon: Icons.diamond_outlined,
                leading: ProductBadge.pledge(loan.lender, size: 42),
                title: loan.title,
                subtitle: loan.collected != null
                    ? 'Gold collected'
                    : 'Collection pending',
                onTap: () => _open(context, GoldPledgeScreen(loan.id)),
              ),
          ],
        ],
      ],
    );
  }
}

class GoldPledgeScreen extends ConsumerStatefulWidget implements TintedPage {
  const GoldPledgeScreen(this.id, {super.key});
  final String id;
  @override
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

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

    final (String, Tone)? status = loan.collected != null
        ? null
        : closed
        ? ('Collection pending', K.noticeWarn)
        : overdue
        ? ('Renewal overdue', K.badgeRed)
        : dueSoon
        ? ('Renewal due soon', K.noticeWarn)
        : null;
    final mine = app.workspace == 'me';

    Future<void> remind() async {
      final due = DateUtils.dateOnly(terms.renewal);
      if (!due.isAfter(_today)) {
        _message(context, 'Renewal is due. Review the pledge terms.');
        return;
      }
      final defaultDate = due.subtract(const Duration(days: 7));
      final date = await showDatePicker(
        context: context,
        initialDate: defaultDate.isBefore(_today) ? _today : defaultDate,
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
          saved ? 'Renewal reminder set' : 'Could not schedule this reminder.',
        );
      }
    }

    final renewalButton = closed
        ? null
        : FilledButton.icon(
            onPressed: () => _open(context, PledgeForm.renew(loan)),
            icon: const Icon(Icons.autorenew_rounded, size: 20),
            label: const FittedBox(child: Text('Record renewal')),
          );

    return SubPage(
      title: loan.title,
      subtitle: [
        if (!loan.title.contains(loan.lender)) loan.lender,
        loan.branch,
        loan.reference,
        if (totalWeight > 0) goldWeight(totalWeight),
      ].where((s) => s.isNotEmpty).join(' · '),
      hero: HeaderFigure(
        label: 'Estimated to close',
        figure: Text(
          _value(app, balance.principal + balance.interest),
          style: K.heroAmount,
        ),
        note:
            'Principal ${_value(app, balance.principal)} · Unpaid interest ${_value(app, balance.interest)}',
      ),
      actions: [
        if (mine)
          IconButton(
            tooltip: 'Edit pledge',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => _open(context, PledgeForm.edit(loan)),
          ),
      ],
      bottom: closed
          ? loan.collected == null
                ? FilledButton(
                    onPressed: () => app.collectGold(loan),
                    child: const Text('Mark gold collected'),
                  )
                : null
          : Row(
              children: [
                Expanded(
                  child: SoftButton(
                    label: 'Plan payoff',
                    onPressed: () => _open(context, _PayoffScreen([loan.id])),
                  ),
                ),
                const SizedBox(width: K.s2),
                Expanded(
                  child: FilledButton(
                    onPressed: () => _open(context, _PaymentForm(loan.id)),
                    child: const FittedBox(child: Text('Record payment')),
                  ),
                ),
              ],
            ),
      children: [
        if (status case final s?) ...[
          Notice(s.$1, tone: s.$2, icon: Icons.event_available_outlined),
          const SizedBox(height: K.s2),
        ],
        if (loan.collected case final day?) ...[
          Notice(
            'Gold collected on ${fullDate(day)}',
            tone: K.badgeGreen,
            icon: Icons.check_circle_outline_rounded,
          ),
          const SizedBox(height: K.s2),
        ],
        if (month.isNotEmpty) ...[
          Notice(
            'Paid this month · Principal ${_value(app, monthPrincipal)} · Interest ${_value(app, monthInterest)}',
            tone: K.badgeGreen,
            icon: Icons.check_circle_outline_rounded,
          ),
          const SizedBox(height: K.s2),
        ],
        const SectionTitle('Estimate & renewal'),
        ...divided([
          EditRow(
            'Estimate as of',
            fullDate(day),
            onTap: () async {
              final first = loan.terms.first.start;
              final picked = await showDatePicker(
                context: context,
                initialDate: day.isBefore(first) ? first : day,
                firstDate: first,
                lastDate: DateTime(2200),
              );
              if (picked != null && context.mounted) {
                setState(() => day = picked);
              }
            },
          ),
          DetailRow('Started', fullDate(loan.startDate)),
          DetailRow('Interest due', fullDate(asOf.interestDue)),
          DetailRow('Renew by', fullDate(asOf.renewal)),
          DetailRow(
            'Estimated interest at renewal',
            _value(app, renewalBalance.interest),
          ),
          DetailRow('Expected fee', _value(app, asOf.fee)),
          DetailRow(
            'To pay at renewal',
            '${_value(app, renewalBalance.interest + asOf.fee)} incl. fee',
          ),
          if (!closed && asOf == terms && !terms.renewal.isBefore(_today))
            DetailRow(
              'To set aside by renewal',
              '${_value(app, ((renewalBalance.interest + terms.fee) / weeks).ceil())}/week',
            ),
        ]),
        if (renewalButton != null) ...[
          const SizedBox(height: K.s2),
          AdaptivePair(
            even: true,
            primary: renewalButton,
            secondary: SoftButton(
              icon: Icons.notifications_outlined,
              label: 'Add reminder',
              onPressed: remind,
            ),
          ),
        ],
        const SizedBox(height: K.s4),
        if (loan.pieces.isNotEmpty) ...[
          SectionTitle('Pledged gold', note: goldWeight(totalWeight)),
          for (final piece in loan.pieces)
            MenuRow(
              icon: Icons.diamond_outlined,
              color: AppFeature.goldLoans.color,
              title: piece.name,
              value: Text(goldWeight(piece.mg), style: K.title),
            ),
          const SizedBox(height: K.s4),
        ],
        const SectionTitle('Pledge terms'),
        ...divided([
          for (final term in loan.terms.reversed)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: K.rowPad,
                vertical: K.s3,
              ),
              child: AdaptivePair(
                primary: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(fullDate(term.start), style: K.body),
                    Text(
                      [
                        'Renew ${fullDate(term.renewal)}',
                        'Expected fee ${_value(app, term.fee)}',
                        if (term.paidFee > 0)
                          'Fee paid ${_value(app, term.paidFee)}',
                        if (term.note.isNotEmpty) term.note,
                      ].join(' · '),
                      style: K.small,
                    ),
                  ],
                ),
                secondary: Text(
                  '${term.rateBps / 100}% per year',
                  style: K.title,
                ),
              ),
            ),
        ]),
        const SizedBox(height: K.s4),
        const SectionTitle('Payment history'),
        if (sortedPayments.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text(
              'No payments recorded for this pledge yet.',
              style: K.small,
            ),
          ),
        for (final p in sortedPayments)
          Builder(
            builder: (context) {
              final account = app.accounts
                  .where((a) => a.id == p.account)
                  .firstOrNull;
              return MenuRow(
                icon: Icons.payments_outlined,
                leading: account == null
                    ? null
                    : AccountBadge(account, size: 42),
                title: '${fullDate(p.date)} · ${p.payer}',
                subtitle:
                    '${account?.name ?? p.account} · Principal ${_value(app, p.principal)} · Interest ${_value(app, p.interest)}',
                value: MoneyLabel(
                  _value(app, p.principal + p.interest),
                  style: K.amount,
                ),
              );
            },
          ),
      ],
    );
  }
}
