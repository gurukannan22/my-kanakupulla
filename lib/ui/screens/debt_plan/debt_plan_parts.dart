part of 'debt_plan_screen.dart';

/// An estimate, so without paise.
String _rupees(int paise) => money((paise / 100).round() * 100);

String _percent(int bps) =>
    '${bps % 100 == 0 ? bps ~/ 100 : (bps / 100).toStringAsFixed(2)}%';

String _rate(OwedDebt d) => d.rateBps == 0
    ? 'No interest'
    : '${_percent(d.rateBps)} a year${d.rateAssumed ? ' (assumed)' : ''}';

/// "SBI Card", "SBI Card and Car loan" or "SBI Card and 3 more".
String _names(List<OwedDebt> debts) => switch (debts) {
  [final a] => a.name,
  [final a, final b] => '${a.name} and ${b.name}',
  _ => '${debts.first.name} and ${debts.length - 1} more',
};

/// How [to] beats [from], such as "5 months sooner and ₹18,000 less interest".
/// Null when there is next to nothing in it.
String? _gain(DebtPayoff from, DebtPayoff to, String Function(int) shown) {
  final sooner = monthsInWords(monthsBetween(to.day, from.day));
  final saved = from.interest - to.interest;
  final parts = [
    if (sooner != null) '$sooner sooner',
    if (saved >= 10000) 'about ${shown(saved)} less interest',
  ];
  if (parts.isEmpty) return null;
  final text = parts.join(' and ');
  return text[0].toUpperCase() + text.substring(1);
}

DebtPlan _include(DebtPlan plan, OwedDebt d, bool include) => plan.withDebt(
  d.id,
  rate: plan.rates[d.id],
  payment: plan.payments[d.id],
  include: include,
);

IconData _icon(OwedDebt d) => switch (d.source) {
  DebtSource.card => Icons.credit_card_rounded,
  DebtSource.pledge => AppFeature.goldLoans.icon,
  DebtSource.person => Icons.person_outline_rounded,
  DebtSource.loan || DebtSource.entry => accountIcon('loan'),
};

class _DebtBadge extends StatelessWidget {
  const _DebtBadge(this.debt, this.app);
  final OwedDebt debt;
  final AppController app;

  @override
  Widget build(BuildContext context) {
    if (debt.source == DebtSource.person) return PersonCircle(debt.name);
    final pledge = app.goldLoans.where((l) => l.id == debt.id).firstOrNull;
    if (pledge != null) return ProductBadge.pledge(pledge.lender, size: 42);
    final account = app.accounts.where((a) => a.id == debt.id).firstOrNull;
    return account == null
        ? ProductBadge.forType('loan', size: 42)
        : AccountBadge(account, size: 42);
  }
}

/// Opens the debt itself, where a payment is recorded.
void _openDebt(BuildContext context, AppController app, OwedDebt d) {
  switch (d.source) {
    case DebtSource.card || DebtSource.loan:
      pushPage<void>(
        context,
        AccountDetailScreen(accountId: d.id, workspaceId: app.workspace),
      );
    case DebtSource.pledge:
      pushPage<void>(context, GoldPledgeScreen(d.id));
    case DebtSource.person:
      pushPage<void>(context, DebtRecordsPage(debtId: d.id));
    case DebtSource.entry:
      final item = app.items.where((i) => i.id == d.id).firstOrNull;
      if (item != null) openPlan(context, item);
  }
}
