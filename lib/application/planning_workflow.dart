part of 'app_controller.dart';

enum _PlanRecordResult { unchanged, recovered, recorded }

mixin _PlanningWorkflow on _BookState {
  void saveItem(PlannerItem item) {
    _storeItem(item);
    _notifyDurable();
  }

  void _storeItem(PlannerItem item) {
    if (item.workspace != workspace) throw StateError('Workspace changed');
    _items.removeWhere((i) => i.workspace == workspace && i.id == item.id);
    _items.add(item);
  }

  void removeItem(String id) {
    _items.removeWhere((i) => i.workspace == workspace && i.id == id);
    _notifyDurable();
  }

  bool applyValuation(PlannerItem item) {
    final account = activeAccounts
        .where((a) => a.id == item.account && a.icon == 'invest')
        .firstOrNull;
    if (item.type != PlanType.investment ||
        !items.contains(item) ||
        account == null ||
        item.date == null) {
      return false;
    }
    final end = DateTime(item.date!.year, item.date!.month, item.date!.day + 1);
    final difference =
        item.amount -
        accountBalance(
          account,
          transactions.where((t) => t.date.isBefore(end)),
        );
    if (difference == 0) return false;
    final t = LedgerTransaction(
      id: 'value-${DateTime.now().microsecondsSinceEpoch}',
      workspaceId: workspace,
      title: item.title,
      date: item.date!,
      kind: TransactionKind.transfer,
      category: 'Valuation adjustment',
      accountLabel: account.name,
      status: RecordStatus.verified,
      postings: [
        Posting(account.id, difference),
        Posting('equity', -difference),
      ],
    );
    addTransaction(t);
    return true;
  }

  List<LedgerAccount> repaymentDestinations(PlanType type) => activeAccounts
      .where(
        (a) =>
            a.kind == AccountKind.liability &&
            (type != PlanType.card || a.icon == 'card'),
      )
      .toList();

  bool repay(PlannerItem item, int payment, String from, String to) {
    if (!items.contains(item) ||
        item.done ||
        ![PlanType.loan, PlanType.card].contains(item.type)) {
      return false;
    }
    final boundCardId = item.repaymentCardId;
    if (boundCardId != null && boundCardId != to) return false;
    if (!activeAccounts.any(
          (a) => a.id == from && a.kind == AccountKind.asset,
        ) ||
        !repaymentDestinations(item.type).any((a) => a.id == to)) {
      return false;
    }
    final interestDue = item.type == PlanType.loan && item.basis > 0
        ? item.basis
        : 0;
    if (payment <= 0 || payment > item.amount + interestDue) return false;
    final interest = payment.clamp(0, interestDue),
        principal = payment - interest;
    final id = DateTime.now().microsecondsSinceEpoch;
    void post(int p, String creditor, TransactionKind kind, String category) {
      if (p == 0) return;
      final tx = LedgerTransaction(
        id: 'payment-$id-$creditor',
        workspaceId: workspace,
        title: item.title,
        date: DateTime.now(),
        kind: kind,
        category: category,
        accountLabel: accounts.firstWhere((a) => a.id == from).name,
        status: RecordStatus.verified,
        postings: [Posting(from, -p), Posting(creditor, p)],
      );
      _repo.addTransaction(tx);
      audit(workspace, 'Repayment', tx);
    }

    post(interest, 'expense', TransactionKind.expense, 'Interest');
    post(principal, to, TransactionKind.transfer, 'Repayment');
    saveItem(
      PlannerItem.fromJson({
        ...item.toJson(),
        'amount': item.amount - principal,
        'basis': interestDue - interest,
        'done': payment == item.amount + interestDue,
        if (item.type == PlanType.card) 'destinationAccount': to,
      }),
    );
    return true;
  }

  void recordDueBills(DateTime today) {
    var changed = false;
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final spaces = ['me', if (linked) 'together'];
    for (final space in spaces) {
      final due = _items
          .where(
            (i) =>
                i.workspace == space && i.type == PlanType.bill && i.autoPost,
          )
          .toList();
      for (final initial in due) {
        var current = initial;
        var steps = 0;
        while (!current.done &&
            current.date != null &&
            current.date!.isBefore(tomorrow) &&
            steps < 120) {
          steps++;
          final result = _recordPlanInSpace(current, space);
          if (result == _PlanRecordResult.unchanged) break;
          changed = true;
          current = _items.firstWhere(
            (i) => i.workspace == space && i.id == current.id,
            orElse: () => current.advance(),
          );
        }
      }
    }
    if (changed) _notifyDurable();
  }

  bool recordPlan(PlannerItem item) {
    final result = _recordPlanInSpace(item, workspace);
    if (result != _PlanRecordResult.unchanged) _notifyDurable();
    return result == _PlanRecordResult.recorded;
  }

  _PlanRecordResult _recordPlanInSpace(PlannerItem item, String space) {
    final current = _items
        .where((i) => i.workspace == space && i.id == item.id)
        .firstOrNull;
    if (!identical(current, item) || item.done || item.amount <= 0) {
      return _PlanRecordResult.unchanged;
    }
    final spaceAccounts = activeAccountsFor(space);
    final account = spaceAccounts
        .where((a) => a.id == item.account)
        .firstOrNull;
    if (account == null) return _PlanRecordResult.unchanged;
    final destination = item.isTransfer
        ? spaceAccounts
              .where((a) => a.id == item.destinationAccount)
              .firstOrNull
        : null;
    if (item.isTransfer &&
        (space != 'me' ||
            destination == null ||
            destination.id == account.id)) {
      return _PlanRecordResult.unchanged;
    }
    final bill = item.type == PlanType.bill;
    if (!bill && item.type != PlanType.template) {
      return _PlanRecordResult.unchanged;
    }
    if (bill && item.date == null) return _PlanRecordResult.unchanged;
    final date = bill ? item.date! : DateTime.now();
    final id = bill
        ? 'bill-${item.id}-${date.toIso8601String()}'
        : 'template-${DateTime.now().microsecondsSinceEpoch}';
    if (_repo.transactionsFor(space).any((t) => t.id == id)) {
      if (bill) {
        final next = item.advance();
        _items.removeWhere((i) => i.workspace == space && i.id == item.id);
        _items.add(next);
        // A restored schedule can lag the ledger. Advance it without reposting
        // the existing payment, and let catch-up continue with later dates.
        return _PlanRecordResult.recovered;
      }
      return _PlanRecordResult.unchanged;
    }
    final record = LedgerTransaction(
      id: id,
      workspaceId: space,
      title: item.title,
      date: date,
      kind: destination == null
          ? TransactionKind.expense
          : TransactionKind.transfer,
      category: destination == null
          ? (item.note.isEmpty ? 'Other' : item.note)
          : 'Transfer',
      accountLabel: destination == null
          ? account.name
          : '${account.name} → ${destination.name}',
      status: RecordStatus.verified,
      postings: [
        Posting(account.id, -item.amount),
        Posting(destination?.id ?? 'expense', item.amount),
      ],
    );
    _repo.addTransaction(record);
    audit(
      space,
      destination != null
          ? 'Transfer recorded'
          : bill
          ? 'Bill recorded'
          : 'Template used',
      record,
    );
    if (bill) {
      final next = item.advance();
      _items.removeWhere((i) => i.workspace == space && i.id == item.id);
      _items.add(next);
    }
    return _PlanRecordResult.recorded;
  }
}
