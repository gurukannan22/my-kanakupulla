part of 'account_detail_screen.dart';

/// The statements saved for a card, or what an investment was worth on the
/// dates its owner checked.
class _AccountPlans extends StatefulWidget {
  const _AccountPlans({
    required this.app,
    required this.account,
    required this.workspaceId,
  });
  final AppController app;
  final LedgerAccount account;
  final String workspaceId;

  @override
  State<_AccountPlans> createState() => _AccountPlansState();
}

class _AccountPlansState extends State<_AccountPlans> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final app = widget.app, account = widget.account;
    final card = account.icon == 'card';
    final type = card ? PlanType.card : PlanType.investment;
    final readOnly = widget.workspaceId != app.workspace;
    final saved = plansOnAccount(app, type, account, widget.workspaceId);
    final canAdd =
        !readOnly && !account.archived && (card || !app.isMatured(account));
    if (saved.isEmpty && !canAdd) return const SizedBox.shrink();
    // Unpaid statements by due date, then paid ones and values, newest first.
    final open = [
      if (card)
        for (final item in saved)
          if (!item.done) item,
    ];
    final past = saved.reversed.where((i) => !open.contains(i)).toList();
    final shownPast = _all ? past : past.take(card ? 0 : 3).toList();
    final hidden = past.length - shownPast.length;
    void add() => pushPage(context, PlanEditor(type, fundingAccount: account));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          card ? 'Statements' : 'Valuations',
          action: saved.isEmpty || !canAdd
              ? null
              : card
              ? 'Add statement'
              : 'Add valuation',
          onAction: add,
        ),
        if (saved.isEmpty)
          MenuRow(
            icon: planIcons[type]!,
            title: card ? 'Add a statement' : 'Add a valuation',
            subtitle: card
                ? 'See what you owe and by when'
                : 'Record what it is worth now',
            onTap: add,
          ),
        ...divided([
          for (final item in [...open, ...shownPast])
            PlanCard(
              item,
              showAccount: false,
              readOnly:
                  readOnly || (item.tracksValuationApplication && item.done),
            ),
        ]),
        if (hidden > 0)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              child: Text(card ? 'Show $hidden paid' : 'Show $hidden earlier'),
            ),
          ),
        const SizedBox(height: K.s3),
      ],
    );
  }
}
