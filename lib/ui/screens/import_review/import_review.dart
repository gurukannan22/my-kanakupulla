import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../application/device_services.dart';
import '../../../domain/ledger.dart' hide Visibility;
import '../../../domain/statement_line.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/app_services.dart';
import '../../common/notice.dart';
import '../../common/section_title.dart';
import '../../common/sheet_select_field.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

class ImportReview extends ConsumerStatefulWidget {
  const ImportReview({super.key, this.sms = false, this.loadStatement});
  final bool sms;
  final Future<({List<StatementLine> lines, String source})?> Function()?
  loadStatement;
  @override
  ConsumerState<ImportReview> createState() => _ImportReviewState();
}

Future<PickedStatement?> _unavailableStatement() async =>
    throw const ImportUnavailable();

class _StatementPreview {
  _StatementPreview(
    this.app,
    this.accountId,
    this.source,
    List<StatementLine> lines,
  ) : lines = List.unmodifiable(lines);

  final AppController app;
  final String accountId;
  final String source;
  final List<StatementLine> lines;
}

class _ImportReviewState extends ConsumerState<ImportReview> {
  List<StatementLine> lines = [];
  String? account, error;
  AppController? _statementAccountApp;
  _StatementPreview? preview;
  bool busy = false;
  LedgerAccount? _selectedAccount(AppController app) {
    final accounts = app.ledger.accountsFor('me');
    if (identical(_statementAccountApp, app) && account != null) {
      return accounts.where((a) => a.id == account).firstOrNull;
    }
    // A statement file does not reliably identify its destination. Only
    // preselect when there is exactly one account and it is active.
    return accounts.length == 1 && !accounts.single.archived
        ? accounts.single
        : null;
  }

  bool _canUsePreview(
    AppController app,
    String accountId,
    _StatementPreview? token,
  ) =>
      mounted &&
      !busy &&
      token != null &&
      identical(preview, token) &&
      identical(ref.read(bookControllerProvider), app) &&
      _selectedAccount(app)?.id == accountId;

  Future<bool> read() async {
    if (busy) return false;
    final app = ref.read(bookControllerProvider);
    final device = ref.read(deviceServicesProvider);
    final selectedId = widget.sms ? null : _selectedAccount(app)?.id;
    if (!widget.sms && selectedId == null) return false;
    setState(() {
      busy = true;
      error = null;
      if (widget.sms) lines = [];
    });
    try {
      if (widget.sms) {
        lines =
            await (device?.readSms(askPermission: true) ??
                Future.error(const ImportUnavailable()));
        if (!mounted || !identical(ref.read(bookControllerProvider), app)) {
          return false;
        }
        app.setSmsReview(app.autoSms, lines);
      } else {
        final statement =
            await (widget.loadStatement ??
                device?.pickStatement ??
                _unavailableStatement)();
        if (statement == null || !mounted) return false;
        if (!identical(ref.read(bookControllerProvider), app) ||
            _selectedAccount(app)?.id != selectedId) {
          preview = null;
          return false;
        }
        if (statement.lines.isEmpty) {
          preview = null;
          error = 'No supported transactions found in this file.';
          return false;
        }
        preview = _StatementPreview(
          app,
          selectedId!,
          statement.source,
          statement.lines,
        );
      }
      if (widget.sms && lines.isEmpty) {
        error = 'No supported transactions found.';
        return false;
      }
      return true;
    } on FormatException catch (e) {
      if (!widget.sms) preview = null;
      error = e.message;
    } on ImportUnavailable catch (e) {
      if (!widget.sms) preview = null;
      error = e.permissionDenied
          ? 'SMS access declined. Enter transactions manually or import a statement.'
          : 'This import is unavailable on this device.';
    } catch (_) {
      if (!widget.sms) preview = null;
      error = 'Unable to read this file. Check the format and try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    return false;
  }

  Future<void> _reviewCorrection(
    AppController app,
    StatementLine line,
    LedgerAccount account,
    List<LedgerTransaction> candidates,
    String statementSource,
    _StatementPreview previewToken,
  ) async {
    if (!_canUsePreview(app, account.id, previewToken)) return;
    final record = await showDialog<LedgerTransaction>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Correct existing expense'),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 16),
            child: Text(
              'Choose the expense linked to an SMS alert for this statement row.',
            ),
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
    if (!mounted ||
        record == null ||
        !_canUsePreview(app, account.id, previewToken)) {
      return;
    }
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
    if (!mounted ||
        approved != true ||
        !_canUsePreview(app, account.id, previewToken)) {
      return;
    }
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
    final app = ref.watch(bookStateProvider).controller;
    final accounts = widget.sms
        ? app.activeAccountsFor('me')
        : app.ledger.accountsFor('me');
    final selectedAccount = widget.sms
        ? accounts.where((a) => a.id == account).firstOrNull
        : _selectedAccount(app);
    final loaded = preview;
    final current =
        loaded != null &&
            identical(loaded.app, app) &&
            loaded.accountId == selectedAccount?.id
        ? loaded
        : null;
    final source = current?.source ?? '';
    final shown = widget.sms
        ? app.smsCandidates
        : current?.lines ?? const <StatementLine>[];
    return SubPage(
      title: widget.sms ? 'Review bank messages' : 'Review a statement',
      children: [
        Text(
          widget.sms
              ? 'Scan up to 250 alerts from the last 30 days. For recognized HDFC alerts, choose the matching bank account once per masked number during review. Match existing transfers or refunds instead of adding them as income or expenses.'
              : 'CSV and first-sheet XLSX files need Date (YYYY-MM-DD), Description and Amount columns. Use negative amounts for spending. Text PDFs need one date, description and signed amount per line. For a refund or transfer, match the corresponding record instead of adding it as income or spending.',
        ),
        const SizedBox(height: 14),
        SheetSelectField<String>(
          key: ValueKey(selectedAccount?.id),
          value: selectedAccount?.id,
          labelText: widget.sms
              ? 'Account for other alerts'
              : 'Post to account',
          options: [
            for (final a in accounts)
              SheetSelectOption(
                value: a.id,
                label: a.archived ? '${a.name} (archived)' : a.name,
                searchText: a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                child: AccountLabel(
                  a,
                  label: a.archived ? '${a.name} (archived)' : a.name,
                ),
              ),
          ],
          onChanged: busy || accounts.isEmpty
              ? null
              : (v) => setState(() {
                  if (!widget.sms) {
                    _statementAccountApp = app;
                    if (v != selectedAccount?.id) {
                      preview = null;
                      error = null;
                    }
                  }
                  account = v;
                }),
        ),
        const SizedBox(height: 8),
        if (!widget.sms && selectedAccount == null)
          Notice(
            accounts.isEmpty
                ? 'Add an account before reviewing a statement.'
                : 'Choose an account before selecting a statement.',
          ),
        FilledButton(
          onPressed: busy || (!widget.sms && selectedAccount == null)
              ? null
              : read,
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
        if (!widget.sms && current != null) ...[
          const SizedBox(height: 14),
          SectionTitle(
            'Statement preview',
            subtitle:
                '$source · ${shown.length} row${shown.length == 1 ? '' : 's'}'
                '\nAccount: ${selectedAccount!.name}',
          ),
        ],
        if (widget.sms)
          for (final suffix
              in shown
                  .where((line) => !app.smsRecorded(line))
                  .map((line) => line.hdfcLastFour)
                  .nonNulls
                  .toSet())
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SheetSelectField<String>(
                key: ValueKey('hdfc-$suffix-${app.hdfcSmsAccount(suffix)?.id}'),
                value: app.hdfcSmsAccount(suffix)?.id,
                labelText: 'HDFC •$suffix',
                options: [
                  for (final a in app.smsBankAccounts)
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText: a.bankDetails?.bankName,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (id) {
                        if (id != null) app.chooseHdfcSmsAccount(suffix, id);
                      },
                disabledHint: app.smsBankAccounts.isEmpty
                    ? const Text('Add a bank account first')
                    : null,
              ),
            ),
        if (widget.sms || selectedAccount != null)
          for (final line in shown)
            Builder(
              builder: (_) {
                final suffix = widget.sms ? line.hdfcLastFour : null;
                final selected = suffix == null
                    ? selectedAccount
                    : app.hdfcSmsAccount(suffix);
                final seenSms = widget.sms && app.smsRecorded(line);
                if (selected == null) {
                  return Card(
                    child: ListTile(
                      title: Text(line.description),
                      subtitle: Text(
                        seenSms
                            ? 'Already imported'
                            : suffix == null
                            ? 'Choose an account for this alert above.'
                            : 'Choose a bank account for HDFC •$suffix.',
                      ),
                    ),
                  );
                }
                final tx = line.entry(
                  'me',
                  selected,
                  widget.sms ? 'SMS' : source,
                );
                final referenceConflict =
                    !widget.sms &&
                    app.hasStatementReferenceConflict(line, selected);
                final exact = seenSms || app.hasImportedRecord(tx.id);
                final corrections = widget.sms || exact
                    ? const <LedgerTransaction>[]
                    : app.statementCorrectionCandidates(line, selected);
                final candidates = app.exactImportCandidates(
                  line,
                  selected,
                  sms: widget.sms,
                );
                final possible = candidates.isNotEmpty;
                final overlap =
                    !widget.sms &&
                    !exact &&
                    app.hasStatementOverlap(line, selected);
                return Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListTile(
                        title: Text(line.description),
                        subtitle: Text(
                          '${dayMonth(line.date)} · ${money(line.signed, showPaise: true)}${overlap
                              ? ' · Possible overlap with an earlier statement'
                              : possible && !exact
                              ? ' · Possible match'
                              : ''}',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                        child: referenceConflict
                            ? Text(
                                'Transaction ID already imported with a different amount. No changes made.',
                                style: K.small,
                              )
                            : exact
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
                                              if (!widget.sms &&
                                                  !_canUsePreview(
                                                    app,
                                                    selected.id,
                                                    current,
                                                  )) {
                                                return;
                                              }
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
                                                  context.mounted &&
                                                  (widget.sms ||
                                                      _canUsePreview(
                                                        app,
                                                        selected.id,
                                                        current,
                                                      ))) {
                                                final linked = app
                                                    .matchImportLine(
                                                      line,
                                                      selected,
                                                      match,
                                                      widget.sms
                                                          ? 'SMS'
                                                          : source,
                                                      sms: widget.sms,
                                                    );
                                                if (!linked) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                        const SnackBar(
                                                          content: Text(
                                                            'This record is no longer available to match.',
                                                          ),
                                                        ),
                                                      );
                                                }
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
                                              source,
                                              current!,
                                            ),
                                      child: const Text(
                                        'Correct existing expense',
                                      ),
                                    ),
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            if (!widget.sms &&
                                                !_canUsePreview(
                                                  app,
                                                  selected.id,
                                                  current,
                                                )) {
                                              return;
                                            }
                                            if (overlap) {
                                              final confirmed =
                                                  await showDialog<bool>(
                                                    context: context,
                                                    builder: (dialog) =>
                                                        AlertDialog(
                                                          scrollable: true,
                                                          title: const Text(
                                                            'Add as a separate purchase?',
                                                          ),
                                                          content: const Text(
                                                            'An earlier statement contains a row with the same date, description and amount. Add this only if it is a different transaction.',
                                                          ),
                                                          actions: [
                                                            TextButton(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                    dialog,
                                                                    false,
                                                                  ),
                                                              child: const Text(
                                                                'Cancel',
                                                              ),
                                                            ),
                                                            FilledButton(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                    dialog,
                                                                    true,
                                                                  ),
                                                              child: const Text(
                                                                'Add this row',
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                  );
                                              if (confirmed != true ||
                                                  !context.mounted) {
                                                return;
                                              }
                                            }
                                            if (widget.sms) {
                                              app.addSmsLine(line, selected);
                                            } else if (_canUsePreview(
                                              app,
                                              selected.id,
                                              current,
                                            )) {
                                              app.addStatementLine(
                                                line,
                                                selected,
                                                source,
                                              );
                                            }
                                          },
                                    child: Text(
                                      overlap ||
                                              possible ||
                                              corrections.isNotEmpty
                                          ? 'Add separately'
                                          : tx.kind == TransactionKind.income
                                          ? 'Add as income'
                                          : 'Add as expense',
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
