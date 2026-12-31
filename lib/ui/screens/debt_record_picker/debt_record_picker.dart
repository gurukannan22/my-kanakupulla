import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/tx_row.dart';
import '../../common/thumb_bar.dart';
import '../../common/sub_page.dart';
import '../../common/empty_state.dart';
import '../../common/day_band.dart';
import '../explore/app_features.dart';
import '../../common/book_scope.dart';
import '../../theme.dart';
import '../../common/page_tint.dart';

/// Lists every record so one can be chosen to prefill a debt.
class DebtRecordPicker extends ConsumerStatefulWidget implements TintedPage {
  const DebtRecordPicker({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.debts.color;

  @override
  ConsumerState<DebtRecordPicker> createState() => _DebtRecordPickerState();
}

class _DebtRecordPickerState extends ConsumerState<DebtRecordPicker> {
  String _query = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final records =
        app.transactions
            .where(
              (t) =>
                  _query.isEmpty ||
                  t.title.toLowerCase().contains(_query) ||
                  t.payeeName.toLowerCase().contains(_query) ||
                  t.category.toLowerCase().contains(_query) ||
                  t.accountLabel.toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final today = DateUtils.dateOnly(DateTime.now());
    return Scaffold(
      appBar: AppBar(title: const PageTitle('Select record')),
      bottomNavigationBar: ThumbBar(
        child: ThumbSearch(
          controller: _search,
          hint: 'Search records',
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
        ),
      ),
      body: records.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(K.pad),
                child: EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: _query.isEmpty
                      ? 'No records yet'
                      : 'No matching records',
                  message:
                      'Go back and skip this step to enter the debt by hand.',
                ),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: K.s5),
              itemCount: records.length,
              itemBuilder: (context, i) {
                final t = records[i];
                final day = DateUtils.dateOnly(t.date);
                final linked = app.hasDebtForRecord(t);
                Widget row = Padding(
                  padding: const EdgeInsets.symmetric(horizontal: K.pad),
                  child: TxRow(
                    t,
                    showDate: false,
                    onTap: () => Navigator.of(context).pop(t),
                  ),
                );
                if (linked) {
                  row = Semantics(
                    enabled: false,
                    child: IgnorePointer(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          row,
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              K.pad + K.rowPad + 56,
                              0,
                              K.pad,
                              K.s2,
                            ),
                            child: Text(
                              'Already linked to a debt',
                              style: K.small,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (i == 0 ||
                        DateUtils.dateOnly(records[i - 1].date) != day)
                      DayBand(label: dayHeader(day, today)),
                    row,
                  ],
                );
              },
            ),
    );
  }
}
