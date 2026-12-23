import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/money_label.dart';
import '../../theme.dart';
import '../../common/press_scale.dart';

/// Lists every record so one can be chosen to prefill a debt.
class DebtRecordPicker extends ConsumerStatefulWidget {
  const DebtRecordPicker({super.key});

  @override
  ConsumerState<DebtRecordPicker> createState() => _DebtRecordPickerState();
}

class _DebtRecordPickerState extends ConsumerState<DebtRecordPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final records =
        app.transactions
            .where(
              (t) =>
                  _query.isEmpty ||
                  t.title.toLowerCase().contains(_query) ||
                  t.category.toLowerCase().contains(_query) ||
                  t.accountLabel.toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.appBar,
        foregroundColor: K.text,
        surfaceTintColor: Colors.transparent,
        title: const Text('Select record'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              style: K.bodyStrong,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search, color: K.muted),
                hintText: 'Search records',
                hintStyle: K.body.copyWith(color: K.faint),
                filled: true,
                fillColor: K.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(K.rMd),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _query.isEmpty
                                ? 'No records yet'
                                : 'No matching records',
                            style: K.h3,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Go back and skip this step to enter the debt by hand.',
                            style: K.body,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: records.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, indent: 72, color: K.divider),
                    itemBuilder: (context, i) {
                      final t = records[i];
                      final linked = app.hasDebtForRecord(t);
                      final (icon, color) = switch (t.kind) {
                        TransactionKind.expense => (
                          Icons.north_east,
                          K.expense,
                        ),
                        TransactionKind.income => (Icons.south_west, K.income),
                        TransactionKind.transfer => (
                          Icons.swap_horiz,
                          K.transfer,
                        ),
                        TransactionKind.repayment => (
                          Icons.call_received_rounded,
                          K.positive,
                        ),
                      };
                      return PressInk(
                        onTap: linked
                            ? null
                            : () => Navigator.of(context).pop(t),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final textScale =
                                  MediaQuery.textScalerOf(context).scale(16) /
                                  16;
                              final stackAmount =
                                  constraints.maxWidth < 260 * textScale;
                              final amount = MoneyLabel(
                                app.showBalance
                                    ? money(t.amountPaise, showPaise: true)
                                    : K.masked,
                                style: K.amount.copyWith(color: color),
                              );
                              return Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: color.withValues(
                                      alpha: .18,
                                    ),
                                    child: Icon(icon, size: 20, color: color),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t.title,
                                          style: K.title,
                                          maxLines: stackAmount ? 2 : 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        AccountCaption(
                                          accounts: accountsOnRecord(
                                            app.ledger.accountsFor(
                                              t.workspaceId,
                                            ),
                                            t,
                                          ),
                                          caption: Text(
                                            [
                                              fullDate(t.date),
                                              if (t.accountLabel.isNotEmpty)
                                                t.accountLabel,
                                            ].join(' · '),
                                            style: K.small,
                                            maxLines: stackAmount ? 2 : 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (linked)
                                          Text(
                                            'Already linked to a debt',
                                            style: K.small,
                                          ),
                                        if (stackAmount) ...[
                                          const SizedBox(height: 4),
                                          amount,
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (!stackAmount) ...[
                                    const SizedBox(width: 12),
                                    Flexible(child: amount),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
