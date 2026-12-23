import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/push_page.dart';
import '../debt_form/debt_form_page.dart';
import '../debts/debt_actions.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../theme.dart';
import '../debts/repay_debt_dialog.dart';
import '../record_editor/transaction_details.dart';
import '../../common/press_scale.dart';

part 'debt_record_row.dart';

/// Money in (+) or out (−) for one of a debt's records, as seen from the
/// person's own accounts.
int debtRecordSigned(LedgerTransaction t) => switch (t.kind) {
  TransactionKind.income || TransactionKind.repayment => t.amountPaise,
  TransactionKind.expense => -t.amountPaise,
  TransactionKind.transfer =>
    t.postings
        .where((p) => p.accountId != 'equity')
        .fold(0, (sum, p) => sum + p.amountPaise),
};

/// Every record tied to one debt, with its running total.
class DebtRecordsPage extends ConsumerWidget {
  const DebtRecordsPage({super.key, required this.debtId});
  final String debtId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final debt = app.debts.where((d) => d.id == debtId).firstOrNull;
    if (debt == null) {
      return Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(
          backgroundColor: K.appBar,
          foregroundColor: K.text,
          title: const Text('Debt Records'),
        ),
        body: Center(child: Text('This debt was deleted.', style: K.body)),
      );
    }
    final records = app.recordsForDebt(debt);
    final total = records.fold(0, (sum, t) => sum + debtRecordSigned(t));
    final kindWord = debt.kind == DebtKind.lent ? 'Lent' : 'Borrowed';

    Future<void> delete() async {
      if (await deleteDebtFlow(context, app, debt) && context.mounted) {
        Navigator.of(context).pop();
      }
    }

    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.appBar,
        foregroundColor: K.text,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Debt Records'),
        actions: [
          IconButton(
            tooltip: 'Edit debt',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => pushPage(context, DebtFormPage.edit(debt)),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert),
            color: K.surface,
            onSelected: (v) {
              switch (v) {
                case 'reopen':
                  app.reopenDebt(debt);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Moved to active debts.')),
                  );
                case 'repay':
                  repayDebtDialog(context, app, debt);
                case 'forgive':
                  forgiveDebtFlow(context, app, debt);
                case 'delete':
                  delete();
              }
            },
            itemBuilder: (_) => [
              if (debt.isClosed)
                const PopupMenuItem(
                  value: 'reopen',
                  child: Text('Move to active debts'),
                )
              else ...[
                const PopupMenuItem(
                  value: 'repay',
                  child: Text('Record repayment'),
                ),
                const PopupMenuItem(value: 'forgive', child: Text('Forgive')),
              ],
              const PopupMenuItem(value: 'delete', child: Text('Delete debt')),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: K.surface,
            padding: const EdgeInsets.symmetric(
              horizontal: K.pad,
              vertical: 14,
            ),
            child: Row(
              children: [
                Text('Total:', style: K.bodyStrong),
                const SizedBox(width: 12),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: MoneyLabel(
                      app.showBalance
                          ? money(total, showPaise: true, signed: total != 0)
                          : K.masked,
                      style: K.amount.copyWith(
                        color: total > 0
                            ? K.positive
                            : total < 0
                            ? K.destructive
                            : K.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'No records are linked to this debt yet. Repayments '
                        'you post to an account will show up here.',
                        style: K.body,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: records.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: K.divider),
                    itemBuilder: (context, i) {
                      final t = records[i];
                      final signed = debtRecordSigned(t);
                      final flow = signed >= 0
                          ? '${debt.person} → Me'
                          : 'Me → ${debt.person}';
                      return _DebtRecordRow(
                        record: t,
                        signed: signed,
                        note: '$flow : $kindWord - ${debt.person}',
                        showBalance: app.showBalance,
                        onTap: () => showTransactionDetails(context, t),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
