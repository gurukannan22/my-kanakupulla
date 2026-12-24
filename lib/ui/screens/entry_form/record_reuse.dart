import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';

/// A plain expense that can be added again from a template.
bool canSaveAsTemplate(LedgerTransaction record, AppController app) {
  if (record.kind != TransactionKind.expense ||
      record.workspaceId != app.workspace ||
      record.refundOf != null ||
      record.split != null ||
      record.foreignAmount != null ||
      record.title.trim().isEmpty) {
    return false;
  }
  final paid = record.postings.where((p) => p.amountPaise < 0).toList();
  return paid.length == 1 &&
      app.activeAccounts.any((a) => a.id == paid.single.accountId) &&
      !app.items.any(
        (i) =>
            i.type == PlanType.template &&
            i.title.trim().toLowerCase() == record.title.trim().toLowerCase(),
      );
}

bool canCloneRecord(LedgerTransaction record, AppController app) {
  if (record.workspaceId != 'me' ||
      record.visibility != Visibility.private ||
      record.status != RecordStatus.verified ||
      record.refundOf != null ||
      record.balanceAdjustmentPaise != null ||
      record.postings.length != 2) {
    return false;
  }
  final accounts = app.activeAccountsFor('me').map((a) => a.id).toSet();
  return switch (record.kind) {
    TransactionKind.transfer => record.postings.every(
      (posting) => accounts.contains(posting.accountId),
    ),
    TransactionKind.expense =>
      record.postings.any((posting) => posting.accountId == 'expense') &&
          record.postings.any(
            (posting) => accounts.contains(posting.accountId),
          ),
    TransactionKind.income =>
      record.postings.any((posting) => posting.accountId == 'income') &&
          record.postings.any(
            (posting) => accounts.contains(posting.accountId),
          ),
    TransactionKind.repayment =>
      record.settlesDebtId == null &&
          record.settlesListPaymentId == null &&
          record.postings.any((posting) => posting.accountId == 'equity') &&
          record.postings.any(
            (posting) => accounts.contains(posting.accountId),
          ),
  };
}
