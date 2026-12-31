part of 'home_screen.dart';

/// Home for one account or card: its balance, what people do with it, its
/// latest records and what it will pay for soon.
class _AccountHome extends ConsumerWidget {
  const _AccountHome({required this.account, required this.onTab});
  final LedgerAccount account;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final card = isCreditCardAccount(account);
    final latest = listedRecords(app.transactions)
        .where((t) => !t.offRecords)
        .where((t) => t.postings.any((p) => p.accountId == account.id))
        .take(6)
        .toList();
    final coming = app
        .duesWithin(366, repeats: false)
        .where(
          (d) =>
              d.card?.id == account.id ||
              d.plan?.account == account.id ||
              d.plan?.destinationAccount == account.id,
        )
        .take(4)
        .toList();
    final short = app.paymentShortfalls(account: account.id);
    void add(EntryKind kind, {String? from, String? to}) =>
        openEntryForm(context, kind, accountId: from, toAccountId: to);
    void details() => pushPage(
      context,
      AccountDetailScreen(accountId: account.id, workspaceId: app.workspace),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeaderBlock(
          padding: const EdgeInsets.fromLTRB(K.s5, K.s2, K.s2, K.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AccountBadge(account, size: 46, radius: K.s3),
                  const SizedBox(width: K.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: K.title.copyWith(color: K.onTint),
                        ),
                        Text(accountSubtitle(account), style: K.headerNote),
                      ],
                    ),
                  ),
                  const EyeButton(),
                ],
              ),
              const SizedBox(height: K.s4),
              Padding(
                padding: const EdgeInsets.only(right: K.s3),
                child: card
                    ? _CardFigure(account: account)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Current balance', style: K.headerNote),
                          _HeroMoney(
                            accountBalance(
                              account,
                              recordsToday(app.transactions),
                            ),
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: K.s4),
              Padding(
                padding: const EdgeInsets.only(right: K.s3),
                child: Row(
                  children: [
                    if (card && !app.together)
                      HeaderAction(
                        icon: Icons.payments_outlined,
                        label: 'Repay',
                        onTap: () => repayCard(context, app, account),
                      )
                    else
                      HeaderAction(
                        icon: kindIcon(TransactionKind.income),
                        label: 'Income',
                        onTap: () => add(EntryKind.income, from: account.id),
                      ),
                    HeaderAction(
                      icon: kindIcon(TransactionKind.expense),
                      label: 'Expense',
                      onTap: () => add(EntryKind.expense, from: account.id),
                    ),
                    if (!app.together)
                      HeaderAction(
                        icon: Icons.swap_horiz_rounded,
                        label: 'Transfer',
                        onTap: () => add(EntryKind.transfer, from: account.id),
                      ),
                    HeaderAction(
                      icon: card
                          ? Icons.credit_card_rounded
                          : Icons.article_outlined,
                      label: 'Details',
                      onTap: details,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _HomeSection(
          band: false,
          child: _DashCard(
            title: 'Latest',
            onMore: latest.isEmpty ? null : () => onTab(1),
            padChild: false,
            child: latest.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: K.rowPad,
                      vertical: K.s2,
                    ),
                    child: Text(
                      'Records you add to ${account.name} appear here.',
                      style: K.body,
                    ),
                  )
                : Column(
                    children: [
                      for (final t in latest) TxRow(t, showAccount: false),
                    ],
                  ),
          ),
        ),
        if (coming.isNotEmpty || short.isNotEmpty)
          _HomeSection(
            child: _DashCard(
              title: homeSectionTitles['Upcoming planned payments']!,
              onMore: () => pushPage(context, const DuesScreen()),
              padChild: false,
              child: Column(
                children: [
                  ShortfallSummary(short),
                  for (final due in coming) DueRow(due),
                ],
              ),
            ),
          ),
        const _HomeSection(child: _ShortcutsSection()),
      ],
    );
  }
}

/// What a card owes, how much of its limit that is and when it is due.
class _CardFigure extends ConsumerWidget {
  const _CardFigure({required this.account});
  final LedgerAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final balance = accountBalance(account, recordsToday(app.transactions));
    final owed = balance < 0 ? -balance : 0;
    final limit = account.cardDetails?.limitPaise ?? 0;
    final due = app
        .cardDuesOn(DateTime.now())
        .where((d) => d.card.id == account.id)
        .firstOrNull
        ?.date;
    final note = [
      if (limit > 0 && app.showBalance)
        '${money(owed)} used of ${money(limit)}',
      if (due != null && owed > 0) dueInWords(due, DateTime.now()),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Amount owed', style: K.headerNote),
        _HeroMoney(owed),
        if (note.isNotEmpty) Text(note, style: K.headerNote),
        if (limit > 0 && app.showBalance) ...[
          const SizedBox(height: K.s3),
          HeaderBar(owed / limit),
        ],
      ],
    );
  }
}
