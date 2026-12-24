import 'package:flutter/material.dart';

import '../../common/thumb_bar.dart';
import '../../common/sub_page.dart';
import '../../common/soft_button.dart';
import '../explore/app_features.dart';
import '../../common/page_tint.dart';
import '../../common/control_animation.dart';

import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../theme.dart';
import '../debt_form/debt_form_page.dart';
import '../debt_record_picker/debt_record_picker.dart';

/// Full-screen step: does a record for this debt already exist?
class DebtRecordStep extends StatelessWidget implements TintedPage {
  const DebtRecordStep({super.key, required this.kind});
  final DebtKind kind;

  Future<void> _select(BuildContext context) async {
    final record = await Navigator.of(context).push<LedgerTransaction>(
      SnappyPageRoute(
        tint: AppFeature.debts.color,
        builder: (_) => const DebtRecordPicker(),
      ),
    );
    if (record == null || !context.mounted) return;
    await Navigator.of(context).pushReplacement(
      SnappyPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DebtFormPage(
          // Money that came in was borrowed; the form can still switch it.
          kind: record.kind == TransactionKind.income
              ? DebtKind.borrowed
              : kind,
          record: record,
        ),
      ),
    );
  }

  Future<void> _skip(BuildContext context) =>
      Navigator.of(context).pushReplacement<void, void>(
        SnappyPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => DebtFormPage(kind: kind),
        ),
      );

  @override
  Color pageTint(BuildContext context) => AppFeature.debts.color;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const PageTitle('New debt'),
      ),
      bottomNavigationBar: ThumbBar(
        child: Row(
          children: [
            Expanded(
              child: SoftButton(
                label: 'No, skip',
                onPressed: () => _skip(context),
              ),
            ),
            const SizedBox(width: K.s2),
            Expanded(
              child: FilledButton(
                onPressed: () => _select(context),
                child: const FittedBox(child: Text('Yes, select record')),
              ),
            ),
          ],
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(K.s8),
          child: Column(
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    color: context.tint,
                    borderRadius: BorderRadius.circular(K.rXl),
                  ),
                  child: const Icon(
                    Icons.receipt_long_rounded,
                    size: 56,
                    color: K.onTint,
                  ),
                ),
              ),
              const SizedBox(height: K.s5),
              Text(
                'Is this debt already in your records?',
                style: K.h2,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: K.s3),
              Text(
                'Select a record to define your debt. If you do not have any record, you can create it later.',
                style: K.body.copyWith(color: K.muted),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
