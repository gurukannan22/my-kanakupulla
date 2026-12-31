import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/category_circle.dart';
import '../../common/full_date.dart';
import '../../common/detail_row.dart';
import '../../common/sub_page.dart';
import '../../common/soft_button.dart';
import '../../common/section_title.dart';
import '../../common/notice.dart';
import '../../common/menu_row.dart';
import '../../common/header_block.dart';
import '../explore/app_features.dart';
import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../common/book_scope.dart';
import '../../common/push_page.dart';
import '../debt_form/debt_form_page.dart';
import '../debts/debt_actions.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../theme.dart';
import '../debts/repay_debt_dialog.dart';
import '../record_editor/transaction_details.dart';
import '../../common/page_tint.dart';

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
class DebtRecordsPage extends ConsumerWidget implements TintedPage {
  const DebtRecordsPage({super.key, required this.debtId});
  final String debtId;

  @override
  Color pageTint(BuildContext context) => AppFeature.debts.color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final debt = app.debts.where((d) => d.id == debtId).firstOrNull;
    if (debt == null) {
      return const SubPage(
        title: 'Debt',
        children: [Notice('This debt was deleted.')],
      );
    }
    final records = app.recordsForDebt(debt);
    final today = DateTime.now();
    final due = debtDue(debt, today);
    String shown(int paise) => app.showBalance ? money(paise) : K.masked;

    Future<void> delete() async {
      if (await deleteDebtFlow(context, app, debt) && context.mounted) {
        Navigator.of(context).pop();
      }
    }

    return SubPage(
      title: debt.person,
      actions: [
        IconButton(
          tooltip: 'Edit debt',
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => pushPage(context, DebtFormPage.edit(debt)),
        ),
      ],
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeaderFigure(
            label: debt.sentence,
            figure: Text(shown(debt.owedOn(today)), style: K.heroAmount),
            note: [
              'Repaid ${shown(debt.repaidPaise)} of ${shown(debt.amountPaise)}',
              if (debt.status == DebtStatus.forgiven) 'Forgiven',
              ?due?.text,
            ].join(' · '),
          ),
          const SizedBox(height: K.s3),
          HeaderBar(
            debt.amountPaise == 0 ? 0 : debt.repaidPaise / debt.amountPaise,
          ),
        ],
      ),
      bottom: debt.isClosed
          ? SoftButton(
              label: 'Move to active debts',
              onPressed: () {
                app.reopenDebt(debt);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Moved to active debts.')),
                );
              },
            )
          : FilledButton(
              onPressed: () => repayDebtDialog(context, app, debt),
              child: const Text('Record repayment'),
            ),
      children: [
        if (debt.note.isNotEmpty) DetailRow('Description', debt.note),
        DetailRow('Date', fullDate(debt.date)),
        if (debt.rateLabel case final rate?) ...[
          DetailRow('Interest rate', rate),
          DetailRow('Interest due today', shown(debt.interestDue(today))),
          DetailRow(
            'Interest paid',
            shown(debt.payments.fold<int>(0, (sum, p) => sum + p.interest)),
          ),
        ],
        const SizedBox(height: K.s2),
        const SectionTitle('Debt Records'),
        if (records.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text(
              'No records are linked to this debt yet. Repayments '
              'you post to an account will show up here.',
              style: K.body,
            ),
          ),
        for (final t in records)
          _DebtRecordRow(
            record: t,
            signed: debtRecordSigned(t),
            debt: debt,
            showBalance: app.showBalance,
            onTap: () => showTransactionDetails(context, t),
          ),
        const SizedBox(height: K.s4),
        const SectionTitle('More options'),
        if (!debt.isClosed)
          MenuRow(
            icon: Icons.volunteer_activism_outlined,
            color: AppFeature.debts.color,
            title: 'Forgive',
            subtitle: debt.kind == DebtKind.lent
                ? '${debt.person} owes you nothing after this'
                : 'You owe ${debt.person} nothing after this',
            onTap: () => forgiveDebtFlow(context, app, debt),
          ),
        MenuRow(
          icon: Icons.delete_outline_rounded,
          color: K.destructive,
          title: 'Delete debt',
          subtitle: 'Its records stay in Records',
          onTap: delete,
        ),
      ],
    );
  }
}
