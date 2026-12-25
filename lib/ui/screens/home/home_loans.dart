part of 'home_screen.dart';

/// Loan accounts and gold pledges with what is still owed, plus money
/// borrowed from or lent to people.
class _HomeLoans extends ConsumerWidget {
  const _HomeLoans();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final transactions = recordsToday(app.transactions);
    final loans = app.activeAccounts
        .where((a) => !app.isMatured(a))
        .indexed
        .where((entry) => isLoanAccount(entry.$2))
        .toList();
    final debts = app.debts.where((d) => !d.isClosed).toList();
    // Gold pledges keep their accounts out of activeAccounts (they have their
    // own screen), so they are read from the pledges themselves.
    final today = DateUtils.dateOnly(DateTime.now());
    final pledges =
        [
          for (final loan in app.goldLoans)
            if (loan.balance(today) case final b
                when b.principal + b.interest > 0)
              (loan, b.principal + b.interest),
        ]..sort(
          (a, b) => a.$1.terms.last.renewal.compareTo(b.$1.terms.last.renewal),
        );
    final empty = loans.isEmpty && debts.isEmpty && pledges.isEmpty;

    final hide = !app.showBalance;
    int owedOn(LedgerAccount a) {
      final balance = accountBalance(a, transactions);
      return balance < 0 ? -balance : 0;
    }

    final borrowed = debts
        .where((d) => d.kind == DebtKind.borrowed)
        .fold<int>(0, (sum, d) => sum + d.remainingPaise);
    final lent = debts
        .where((d) => d.kind == DebtKind.lent)
        .fold<int>(0, (sum, d) => sum + d.remainingPaise);
    final total =
        loans.fold<int>(0, (sum, e) => sum + owedOn(e.$2)) +
        pledges.fold<int>(0, (sum, p) => sum + p.$2) +
        borrowed;
    final count = loans.length + pledges.length;

    return MenuGroup(
      title: 'Loans',
      header: _SectionHeader(
        'Loans',
        summary: [
          if (!empty) 'Owed ${hide ? K.masked : money(total)}',
          if (empty) 'Nothing owed',
          if (count > 0) '$count ${count == 1 ? 'loan' : 'loans'}',
        ].join(' · '),
        action: 'Add',
        tooltip: 'Add loan',
        onAction: () => openAddAccount(context, initialType: 'loan'),
      ),
      children: [
        // A shown section never disappears: with nothing owed it offers
        // to add the first loan.
        if (empty)
          MenuRow(
            icon: Icons.request_quote_outlined,
            tone: K.lilac,
            title: 'Add a loan',
            subtitle: 'Track EMIs, gold pledges and money owed',
            onTap: () => openAddAccount(context, initialType: 'loan'),
          ),
        for (final (index, account) in loans)
          MenuRow(
            icon: ledgerAccountIcon(account),
            leading: AccountBadge(
              account,
              size: 42,
              radius: K.rSm,
              color: accountTileColor(account, index),
            ),
            title: account.name,
            subtitle: account.loanType?.label ?? 'Loan',
            value: MoneyLabel(hide ? K.masked : money(owedOn(account))),
            onTap: () => pushPage(
              context,
              AccountDetailScreen(
                accountId: account.id,
                workspaceId: app.workspace,
              ),
            ),
          ),
        for (final (loan, owed) in pledges)
          MenuRow(
            icon: Icons.diamond_outlined,
            leading: ProductBadge.pledge(loan.lender, size: 42),
            title: loan.title,
            subtitle: _pledgeSubtitle(loan, today),
            value: MoneyLabel(hide ? K.masked : money(owed)),
            onTap: () => pushPage(context, GoldPledgeScreen(loan.id)),
          ),
        if (debts.isNotEmpty)
          MenuRow(
            icon: Icons.handshake_outlined,
            tone: K.lilac,
            title: 'With people',
            subtitle: [
              if (borrowed > 0) 'You owe ${hide ? K.masked : money(borrowed)}',
              if (lent > 0) 'Owed to you ${hide ? K.masked : money(lent)}',
            ].join(' · '),
            onTap: () => pushPage(context, const DebtsScreen()),
          ),
      ],
    );
  }
}

/// Lender and renewal, flagged when the renewal date has passed.
String _pledgeSubtitle(GoldLoan loan, DateTime today) {
  final renewal = DateUtils.dateOnly(loan.terms.last.renewal);
  final when = renewal.isBefore(today)
      ? 'Renewal overdue'
      : 'Renews ${dayMonth(renewal)}';
  return '${loan.lender} · $when';
}
