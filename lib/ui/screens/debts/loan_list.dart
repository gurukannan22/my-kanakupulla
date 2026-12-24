part of 'debts_screen.dart';

/// Loans from banks and other lenders: loan accounts, gold pledges and the
/// entries made before loans had accounts of their own.
class _Loans {
  _Loans(this.app, this.query, {required DateTime today}) {
    bool matches(Iterable<String?> words) =>
        query.isEmpty ||
        words.nonNulls.any((w) => w.toLowerCase().contains(query));
    accounts = app.activeAccounts
        .where(
          (a) =>
              isLoanAccount(a) &&
              !app.isMatured(a) &&
              matches([a.name, a.loanType?.label, a.bankDetails?.bankName]),
        )
        .toList();
    final saved = savedPlans(
      app,
      PlanType.loan,
      app.workspace,
    ).where((i) => matches([i.title, i.note]));
    entries = saved.where((i) => !i.done).toList();
    closedEntries = saved.where((i) => i.done).toList();
    pledges =
        [
          if (!app.together)
            for (final loan in app.goldLoans)
              if (matches([loan.title, loan.lender, loan.reference]))
                if (loan.balance(today) case final b
                    when b.principal + b.interest > 0)
                  (loan: loan, owed: b.principal + b.interest),
        ]..sort(
          (a, b) =>
              a.loan.terms.last.renewal.compareTo(b.loan.terms.last.renewal),
        );
  }

  final AppController app;
  final String query;
  late final List<LedgerAccount> accounts;
  late final List<PlannerItem> entries, closedEntries;
  late final List<({GoldLoan loan, int owed})> pledges;

  bool get isEmpty => accounts.isEmpty && entries.isEmpty && pledges.isEmpty;

  int owedOn(LedgerAccount account) =>
      math.max(0, -accountBalance(account, recordsToday(app.transactions)));

  int get owed =>
      accounts.fold<int>(0, (sum, a) => sum + owedOn(a)) +
      pledges.fold<int>(0, (sum, p) => sum + p.owed) +
      entries.fold<int>(0, (sum, i) => sum + i.amount);
}

List<Widget> _loanRows(BuildContext context, _Loans loans) {
  final app = loans.app;
  void add() => openAddAccount(context, initialType: 'loan');
  return [
    if (loans.accounts.isNotEmpty || loans.query.isEmpty)
      SectionTitle(
        'Loans',
        action: loans.accounts.isEmpty ? null : 'Add loan',
        onAction: add,
      ),
    if (loans.accounts.isEmpty && loans.query.isEmpty)
      MenuRow(
        icon: Icons.request_quote_outlined,
        title: 'Add a loan',
        subtitle: 'EMI, personal, vehicle or home loan',
        onTap: add,
      ),
    for (final (index, account) in loans.accounts.indexed)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: ColorStrip(
          color: homeAccountTileColor(account, index),
          leading: AccountBadge(
            account,
            size: 38,
            radius: 11,
            color: Color.lerp(
              homeAccountTileColor(account, index),
              Colors.white,
              .22,
            ),
          ),
          title: account.name,
          subtitle: account.loanType?.label ?? 'Loan',
          amount: app.showBalance ? money(loans.owedOn(account)) : K.masked,
          onTap: () => pushPage(
            context,
            AccountDetailScreen(
              accountId: account.id,
              workspaceId: app.workspace,
            ),
          ),
        ),
      ),
    const SizedBox(height: K.s2),
    if (loans.pledges.isNotEmpty) ...[
      SectionTitle(
        'Gold pledges',
        action: 'See all',
        onAction: () => pushPage(context, const GoldLoansScreen()),
      ),
      for (final pledge in loans.pledges)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: PledgeStrip(pledge.loan, app: app),
        ),
      const SizedBox(height: K.s2),
    ],
    if (loans.entries.isNotEmpty) ...[
      SectionTitle(
        'Earlier loan entries',
        note: '${loans.entries.length} active',
      ),
      ...divided([for (final item in loans.entries) PlanCard(item)]),
      const SizedBox(height: K.s2),
    ],
  ];
}
