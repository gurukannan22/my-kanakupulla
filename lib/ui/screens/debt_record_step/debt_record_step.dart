import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../theme.dart';
import '../debt_form/debt_form_page.dart';
import '../debt_record_picker/debt_record_picker.dart';

part 'records_illustration.dart';

/// Full-screen step: does a record for this debt already exist?
class DebtRecordStep extends StatelessWidget {
  const DebtRecordStep({super.key, required this.kind});
  final DebtKind kind;

  Future<void> _select(BuildContext context) async {
    final record = await Navigator.of(context).push<LedgerTransaction>(
      SnappyPageRoute(builder: (_) => const DebtRecordPicker()),
    );
    if (record == null || !context.mounted) return;
    await Navigator.of(context).pushReplacement(
      SnappyPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DebtFormPage(kind: kind, record: record),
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
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Close',
                icon: Icon(Icons.close, color: K.text),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      const _RecordsIllustration(),
                      const SizedBox(height: 36),
                      Text(
                        kind == DebtKind.lent
                            ? 'Is this loan already in your records?'
                            : 'Is this borrowing already in your records?',
                        style: K.h2,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Select a record to define your debt. If you do not have any record, you can create it later.',
                        style: K.body,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.button,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _select(context),
                    child: const Text('Yes, select record'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: K.button,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => _skip(context),
                    child: const Text('No, skip'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
