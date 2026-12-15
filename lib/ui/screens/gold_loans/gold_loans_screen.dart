import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/gold_loan.dart';
import '../../../domain/gold_weight.dart';
import '../../common/bank_fields.dart';
import '../../common/bank_logo.dart';
import '../../theme.dart' show K;
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/planner.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../planner/plan_presentation.dart';
import '../planner/payment_shortfall.dart';

part 'pledge_form.dart';
part 'pledge_payment_form.dart';
part 'payoff_screen.dart';

void _open(BuildContext context, Widget page) =>
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
String _value(AppController app, int p) =>
    app.showBalance ? planAmount(p) : '₹ ••••';
DateTime get _today => DateUtils.dateOnly(DateTime.now());
Widget _dateField(
  BuildContext context,
  String label,
  DateTime value,
  ValueChanged<DateTime> change, {
  DateTime? first,
  DateTime? last,
}) {
  return ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(calendarDate(value)),
    trailing: const Icon(Icons.calendar_today_outlined),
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
    final loans = app.goldLoans;
    final borrowers = loans.map((l) => l.borrower).toSet();
    final selected = loans
        .where((l) => borrower == null || l.borrower == borrower)
        .toList();
    return SubPage(
      title: 'Gold loans',
      children: [
        if (app.workspace == 'me')
          FilledButton.icon(
            onPressed: () => _open(context, const _PledgeForm()),
            icon: const Icon(Icons.add),
            label: const Text('Add pledge'),
          ),
        if (loans.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            children: [
              for (final name in <String?>[null, ...borrowers])
                ChoiceChip(
                  label: Text(name ?? 'All borrowers'),
                  selected: borrower == name,
                  onSelected: (_) => setState(() => borrower = name),
                ),
            ],
          ),
          for (final loan in selected)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.diamond_outlined, color: K.badgeAmber.fg),
              title: Text(loan.title),
              subtitle: Text(
                '${loan.lender} · ${loan.collected != null
                    ? 'Gold collected'
                    : loan.balance(_today).principal + loan.balance(_today).interest == 0
                    ? 'Collection pending'
                    : 'Renews ${planDateLabel(loan.terms.last.renewal)}'}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _open(context, GoldPledgeScreen(loan.id)),
            ),
          OutlinedButton(
            onPressed: () => _open(
              context,
              _PayoffScreen(selected.map((l) => l.id).toList()),
            ),
            child: const Text('Compare payoff plans'),
          ),
        ] else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Start with the principal and unpaid interest on your latest pledge receipt.',
            ),
          ),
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
    final terms = loan.terms.last, balance = loan.balance(day);
    final current = loan.balance(_today);
    final closed = current.principal + current.interest == 0;
    final asOf = loan.terms.lastWhere(
      (t) => !DateUtils.dateOnly(t.start).isAfter(day),
    );
    final renewalBalance = loan.balance(asOf.renewal);
    final weeks = math.max(
      1,
      (DateUtils.dateOnly(asOf.renewal).difference(_today).inDays / 7).ceil(),
    );
    final month = loan.payments.where(
      (p) => p.date.year == _today.year && p.date.month == _today.month,
    );
    return SubPage(
      title: loan.title,
      subtitle: [
        loan.lender,
        loan.branch,
        loan.reference,
      ].where((s) => s.isNotEmpty).join(' · '),
      children: [
        Card(
          color: K.badgeAmber.bg,
          child: ListTile(
            leading: Icon(Icons.diamond_outlined, color: K.badgeAmber.fg),
            title: Text('Gold pledge · ${loan.lender}'),
            subtitle: Text('Started ${calendarDate(loan.startDate)}'),
            trailing: BankLogo(loan.lender, size: 36),
          ),
        ),
        for (final p in loan.pieces)
          ListTile(title: Text(p.name), trailing: Text(goldWeight(p.mg))),
        _dateField(
          context,
          'Estimate as of',
          day,
          (d) => setState(() => day = d),
          first: loan.terms.first.start,
        ),
        Text('Principal  ${_value(app, balance.principal)}'),
        Text('Estimated unpaid interest  ${_value(app, balance.interest)}'),
        Text(
          'Estimated to close  ${_value(app, balance.principal + balance.interest)}',
        ),
        Text('Interest due  ${calendarDate(asOf.interestDue)}'),
        Text(
          'Estimated interest at renewal  ${_value(app, renewalBalance.interest)}',
        ),
        Text('Renew by  ${calendarDate(asOf.renewal)}'),
        Text(
          'Estimated at renewal  ${_value(app, renewalBalance.interest + asOf.fee)} including fee',
        ),
        if (!closed && asOf == terms && !terms.renewal.isBefore(_today))
          Text(
            'To set aside by renewal · ${_value(app, ((renewalBalance.interest + terms.fee) / weeks).ceil())}/week',
          ),
        if (month.isNotEmpty)
          Text(
            'Paid this month · Principal ${_value(app, month.fold(0, (s, p) => s + p.principal))} · Interest ${_value(app, month.fold(0, (s, p) => s + p.interest))}',
          ),
        if (!closed) ...[
          FilledButton(
            onPressed: () => _open(context, _PaymentForm(loan.id)),
            child: const Text('Preview or record payment'),
          ),
          OutlinedButton(
            onPressed: () => _open(context, _PledgeForm(loan: loan)),
            child: const Text('Record renewal'),
          ),
          OutlinedButton(
            onPressed: () => _open(context, _PayoffScreen([loan.id])),
            child: const Text('Plan payoff'),
          ),
          TextButton.icon(
            icon: const Icon(Icons.notifications_outlined),
            label: const Text('Set renewal reminder'),
            onPressed: () async {
              final due = DateUtils.dateOnly(terms.renewal);
              if (!due.isAfter(_today)) {
                _message(context, 'Renewal is due. Review the pledge terms.');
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
        ] else if (loan.collected == null)
          FilledButton(
            onPressed: () => app.collectGold(loan),
            child: const Text('Mark gold collected'),
          )
        else
          Text('Gold collected · ${calendarDate(loan.collected!)}'),
        const Divider(),
        const Text('Pledge history'),
        for (final term in loan.terms.reversed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '${calendarDate(term.start)} · ${term.rateBps / 100}% per year',
            ),
            subtitle: Text(
              [
                'Renewal ${calendarDate(term.renewal)}',
                'Expected fee ${_value(app, term.fee)}',
                if (term.paidFee > 0) 'Fee paid ${_value(app, term.paidFee)}',
                term.note,
              ].where((s) => s.isNotEmpty).join(' · '),
            ),
          ),
        for (final p
            in (loan.payments.toList()
              ..sort((a, b) => b.date.compareTo(a.date))))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${calendarDate(p.date)} · ${p.payer}'),
            subtitle: Text(
              '${app.accounts.where((a) => a.id == p.account).firstOrNull?.name ?? p.account} · Principal ${_value(app, p.principal)} · Interest ${_value(app, p.interest)}',
            ),
          ),
      ],
    );
  }
}
