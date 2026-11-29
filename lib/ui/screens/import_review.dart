import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../../app_state.dart';
import '../../data/statements.dart';
import '../../domain/ledger.dart' hide Visibility;
import '../theme.dart';
import '../widgets.dart';
import '../../data/sms_review.dart';

class ImportReview extends StatefulWidget {
  const ImportReview({super.key, this.sms = false, this.loadStatement});
  final bool sms;
  final Future<({List<StatementLine> lines, String source})?> Function()?
  loadStatement;
  @override
  State<ImportReview> createState() => _ImportReviewState();
}

class _ImportReviewState extends State<ImportReview> {
  List<StatementLine> lines = [];
  String? account, error;
  String source = '';
  bool busy = false;
  Future<bool> read() async {
    setState(() {
      busy = true;
      error = null;
      if (widget.sms) lines = [];
    });
    try {
      if (widget.sms) {
        lines = await readSmsCandidates(askPermission: true);
        if (!mounted) return false;
        final app = AppScope.of(context);
        app.setSmsReview(app.autoSms, lines);
        source = 'SMS';
      } else {
        final statement = await (widget.loadStatement ?? _pickStatement)();
        if (statement == null || !mounted) return false;
        if (statement.lines.isEmpty) {
          error = 'No supported transactions found in this file.';
          return false;
        }
        lines = statement.lines;
        source = statement.source;
      }
      if (lines.isEmpty) error = 'No supported transactions found.';
      return true;
    } on FormatException catch (e) {
      error = e.message;
    } on PlatformException catch (e) {
      error = e.code == 'denied'
          ? 'SMS access declined. Enter transactions manually or import a statement.'
          : 'This import is unavailable on this device.';
    } catch (_) {
      error = 'Unable to read this file. Check the format and try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    return false;
  }

  Future<({List<StatementLine> lines, String source})?> _pickStatement() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['csv', 'xlsx', 'pdf'],
    );
    if (file == null) return null;
    if ((await file.length() ?? 8000001) > 8000000) {
      throw const FormatException('Choose a file smaller than 8 MB.');
    }
    final ext = file.extension?.toLowerCase() ?? '';
    final bytes = await file.readAsBytes();
    final List<StatementLine> parsed;
    if (ext == 'pdf') {
      final text = await const MethodChannel('kanakupulla/pdf')
          .invokeMethod<String>('extract', bytes);
      parsed = parsePdfText(text ?? '');
    } else {
      parsed = await compute((data) => parseStatement(data.$1, data.$2), (
        ext,
        bytes,
      ));
    }
    return (lines: parsed, source: file.name);
  }

  Future<void> _reviewCorrection(
    AppController app,
    StatementLine line,
    LedgerAccount account,
    List<LedgerTransaction> candidates,
  ) async {
    final statementSource = source;
    final record = await showDialog<LedgerTransaction>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Correct existing expense'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text('Choose the SMS expense for this statement row.'),
          ),
          for (final candidate in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, candidate),
              child: Text(
                '${candidate.title} · '
                '${TimeOfDay.fromDateTime(candidate.date.toLocal()).format(context)} · '
                '${money(candidate.amountPaise, showPaise: true)}',
              ),
            ),
        ],
      ),
    );
    if (record == null || !mounted) return;
    final approved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        title: const Text('Confirm amount correction'),
        content: Text(
          '${line.description} · ${dayMonth(line.date)}\n'
          'Recorded SMS: ${money(record.amountPaise, showPaise: true)}\n'
          'Posted statement: ${money(-line.signed, showPaise: true)}\n\n'
          'The existing expense will be updated. No new expense will be added.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm correction'),
          ),
        ],
      ),
    );
    if (approved != true || !mounted) return;
    final corrected = app.correctStatementExpense(
      line,
      account,
      record,
      statementSource,
    );
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          corrected
              ? 'Expense corrected.'
              : 'This record changed. Review the statement again.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.repo.accountsFor('me');
    final selected =
        accounts.where((a) => a.id == account).firstOrNull ??
        accounts.firstOrNull;
    final entries = app.repo.transactionsFor('me');
    final shown = widget.sms ? app.smsCandidates : lines;
    return SubPage(
      eyebrow: 'Personal records',
      title: widget.sms ? 'Review bank messages' : 'Review a statement',
      children: [
        Text(
          widget.sms
              ? 'Scan the last 30 days on this device. Only amounts, dates and direction appear here. Review the account before adding each payment.'
              : 'CSV and first-sheet XLSX files need Date (YYYY-MM-DD), Description and Amount columns. Use negative amounts for spending. Text PDFs need one date, description and signed amount per line.',
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          isExpanded: true,
          initialValue: selected?.id,
          decoration: const InputDecoration(labelText: 'Post to account'),
          items: [
            for (final a in accounts)
              DropdownMenuItem(
                value: a.id,
                child: Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: busy ? null : (v) => setState(() => account = v),
        ),
        const SizedBox(height: 8),
        if (selected == null)
          const Notice(
            'Add a personal account first, then return here to review.',
          ),
        FilledButton(
          onPressed: busy || selected == null ? null : read,
          child: Text(
            busy
                ? 'Reading…'
                : widget.sms
                ? 'Allow and scan messages'
                : 'Choose statement',
          ),
        ),
        if (widget.sms)
          SwitchListTile(
            title: const Text('Check for new alerts when I open the app'),
            value: app.autoSms,
            onChanged: busy
                ? null
                : (on) async {
                    if (!on) {
                      app.setSmsReview(false, []);
                      return;
                    }
                    final ok = await read();
                    if (context.mounted && ok) app.setSmsReview(true, lines);
                  },
          ),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Notice(error!, tone: K.noticeWarn),
          ),
        if (!widget.sms && source.isNotEmpty) ...[
          const SizedBox(height: 14),
          SectionTitle(
            'Statement preview',
            subtitle:
                '$source · ${shown.length} row${shown.length == 1 ? '' : 's'}. Nothing is added until you approve or match it.',
          ),
        ],
        if (selected != null)
          for (final line in shown)
            Builder(
              builder: (_) {
                final tx = line.entry(
                  'me',
                  selected,
                  widget.sms ? 'SMS' : source,
                );
                final exact =
                    (widget.sms && app.smsRecorded(line)) ||
                    app.hasImportedRecord(tx.id);
                final corrections = widget.sms || exact
                    ? const <LedgerTransaction>[]
                    : app.statementCorrectionCandidates(line, selected);
                final candidates = entries
                    .where(
                      (e) =>
                          e.postings.first.accountId == selected.id &&
                          e.postings.first.amountPaise == line.signed &&
                          DateUtils.isSameDay(e.date, line.date),
                    )
                    .toList();
                final possible = candidates.isNotEmpty;
                return Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        title: Text(line.description),
                        subtitle: Text(
                          '${dayMonth(line.date)} · ${money(line.signed, showPaise: true)}${possible && !exact ? ' · Possible match' : ''}',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: exact
                            ? Text('Already imported', style: K.small)
                            : Wrap(
                                spacing: 6,
                                runSpacing: 2,
                                children: [
                                  if (possible)
                                    TextButton(
                                      onPressed: busy
                                          ? null
                                          : () async {
                                              final chosen =
                                                  await showDialog<String>(
                                                    context: context,
                                                    builder: (c) => SimpleDialog(
                                                      title: const Text(
                                                        'Match existing record',
                                                      ),
                                                      children: [
                                                        for (final t
                                                            in candidates)
                                                          SimpleDialogOption(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  c,
                                                                  t.id,
                                                                ),
                                                            child: Text(
                                                              '${t.title} · ${t.category}',
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  );
                                              final match = candidates
                                                  .where((e) => e.id == chosen)
                                                  .firstOrNull;
                                              if (match != null &&
                                                  context.mounted) {
                                                app.matchImport(
                                                  tx.id,
                                                  match,
                                                  widget.sms ? 'SMS' : source,
                                                );
                                              }
                                            },
                                      child: const Text(
                                        'Match existing record',
                                      ),
                                    ),
                                  if (corrections.isNotEmpty)
                                    TextButton(
                                      onPressed: busy
                                          ? null
                                          : () => _reviewCorrection(
                                              app,
                                              line,
                                              selected,
                                              corrections,
                                            ),
                                      child: const Text(
                                        'Correct existing expense',
                                      ),
                                    ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () {
                                            if (app.hasImportedRecord(tx.id)) {
                                              return;
                                            }
                                            app.addTransaction(tx);
                                          },
                                    child: Text(
                                      possible || corrections.isNotEmpty
                                          ? 'Add separately'
                                          : 'Approve',
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                );
              },
            ),
      ],
    );
  }
}
