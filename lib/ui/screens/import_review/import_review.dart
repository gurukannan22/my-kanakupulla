import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/soft_button.dart';
import '../../common/press_scale.dart';
import '../../common/row_actions.dart';
import '../../common/segment_gap.dart';
import '../../common/detail_row.dart';
import '../../common/adaptive_pair.dart';
import '../../common/category_circle.dart';
import '../explore/app_features.dart';
import '../../../application/app_controller.dart';
import '../../../application/device_services.dart';
import '../../../domain/ledger.dart' hide Visibility;
import '../../../domain/statement_columns.dart';
import '../../../domain/statement_line.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/chosen_account.dart';
import '../../common/app_services.dart';
import '../../common/notice.dart';
import '../../common/password_dialog.dart';
import '../../common/restricted_settings_help.dart';
import '../../common/section_title.dart';
import '../../common/sheet_select_field.dart';
import '../../common/sub_page.dart';
import '../../common/undo_snack.dart';
import '../../theme.dart';
import '../../common/choice_dialog.dart';
import '../../common/full_date.dart';
import '../../common/ledger_icons.dart';
import '../add_account/add_account_screen.dart';
import '../../common/control_animation.dart';
import '../../common/page_tint.dart';
import '../../common/push_page.dart';
import '../../common/dialog_actions.dart';
import 'statement_columns_page.dart';

class ImportReview extends ConsumerStatefulWidget implements TintedPage {
  const ImportReview({
    super.key,
    this.sms = false,
    this.loadStatement,
    this.file,
    this.accountId,
  });
  final bool sms;

  /// A statement another app shared. Empty bytes mean it could not be read.
  final SharedFile? file;

  /// The account the review starts with.
  final String? accountId;
  final Future<PickedStatement?> Function()? loadStatement;
  @override
  Color pageTint(BuildContext context) =>
      (sms ? AppFeature.smsReview : AppFeature.statementImport).color;

  @override
  ConsumerState<ImportReview> createState() => _ImportReviewState();
}

class _StatementPreview {
  _StatementPreview(
    this.app,
    this.accountId,
    this.source,
    this.note,
    List<StatementLine> lines,
  ) : lines = List.unmodifiable(lines);

  final AppController app;
  final String accountId;
  final String source;
  final String? note;
  final List<StatementLine> lines;
}

class _ImportReviewState extends ConsumerState<ImportReview> {
  List<StatementLine> lines = [];
  late String? account = widget.accountId;
  String? error;
  bool _smsPermissionDenied = false;
  late AppController? _statementAccountApp = widget.accountId == null
      ? null
      : ref.read(bookControllerProvider);
  late SharedFile? _file = widget.file;

  /// Already added rows stay out of the way until asked for.
  bool _showAdded = false;

  /// What the last Add all added, while the page is open.
  List<String> _added = const [];

  @override
  void initState() {
    super.initState();
    final file = _file;
    if (file == null) return;
    if (file.bytes.isEmpty) {
      _file = null;
      error =
          'That file could not be opened. Save it on your phone, then choose '
          'it here.';
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          _selectedAccount(ref.read(bookControllerProvider)) != null) {
        read();
      }
    });
  }

  _StatementPreview? preview;
  bool busy = false;
  List<LedgerAccount> _statementAccounts(AppController app) => app.ledger
      .accountsFor('me')
      .where((account) => account.isFinancialAccount)
      .toList();

  LedgerAccount? _selectedAccount(AppController app) {
    final accounts = _statementAccounts(app);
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

  Future<String?> _askPassword({required bool wrong}) async => !mounted
      ? null
      : askFilePassword(
          context,
          title: 'This PDF has a password',
          message:
              "Your bank's email or app says what it is. It opens the file on "
              'this phone and is not saved.',
          action: 'Open PDF',
          error: wrong ? "That password didn't open the PDF" : null,
        );

  Future<StatementColumns?> _askColumns(UnknownStatement table) async =>
      !mounted
      ? null
      : pushPage<StatementColumns>(context, StatementColumnsPage(table));

  Future<bool> _pickAnother() {
    _file = null;
    return read();
  }

  Future<bool> read() async {
    if (busy) return false;
    final app = ref.read(bookControllerProvider);
    final device = ref.read(deviceServicesProvider);
    final selectedId = widget.sms ? null : _selectedAccount(app)?.id;
    if (!widget.sms && selectedId == null) return false;
    setState(() {
      busy = true;
      error = null;
      _smsPermissionDenied = false;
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
        final load = widget.loadStatement;
        if (load == null && device == null) throw const ImportUnavailable();
        final statement = load != null
            ? await load()
            : _file != null
            ? await device!.readStatement(
                _file!,
                card: isCreditCardAccount(_selectedAccount(app)!),
                askPassword: _askPassword,
                askColumns: _askColumns,
              )
            : await device!.pickStatement(
                card: isCreditCardAccount(_selectedAccount(app)!),
                askPassword: _askPassword,
                askColumns: _askColumns,
              );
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
          statement.note,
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
      _smsPermissionDenied = widget.sms && e.permissionDenied;
      error = _smsPermissionDenied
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
    final record = await showChoiceDialog(
      context,
      title: 'Correct existing expense',
      message:
          'Choose the expense linked to an SMS alert for this statement row.',
      choices: candidates,
      label: (record) => record.title,
      detail: (record) =>
          '${TimeOfDay.fromDateTime(record.date.toLocal()).format(context)} · '
          '${money(record.amountPaise, showPaise: true)}',
    );
    if (!mounted ||
        record == null ||
        !_canUsePreview(app, account.id, previewToken)) {
      return;
    }
    final approved = await showSnappyDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Confirm amount correction'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...divided([
                _DialogRow(line.description, dayMonth(line.date)),
                _DialogRow(
                  'Recorded SMS',
                  money(record.amountPaise, showPaise: true),
                ),
                _DialogRow(
                  'Posted statement',
                  money(-line.signed, showPaise: true),
                ),
              ]),
              const SizedBox(height: K.s3),
              Text(
                'The existing expense will be updated. No new expense will be added.',
                style: K.small,
              ),
            ],
          ),
        ),
        actions: [
          DialogActions(
            children: [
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
    final helpDevice = widget.sms && _smsPermissionDenied
        ? ref.watch(deviceServicesProvider)
        : null;
    final accounts = widget.sms
        ? app.activeAccountsFor('me')
        : _statementAccounts(app);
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
    final fileReady = !widget.sms && !busy && selectedAccount != null;
    final rows = [
      if (widget.sms || selectedAccount != null)
        for (final line in shown)
          _judge(app, line, selectedAccount, source, current),
    ];
    List<_Judged> of(_RowState state) => [
      for (final row in rows)
        if (row.state == state) row,
    ];
    final fresh = of(_RowState.fresh);
    final check = of(_RowState.check);
    final added = of(_RowState.added);
    final addAll = fresh.isEmpty
        ? null
        : FilledButton(
            onPressed: busy ? null : () => _addAll(app, fresh, source, current),
            child: Text(
              fresh.length == 1
                  ? 'Add 1 new row'
                  : 'Add all ${fresh.length} new rows',
            ),
          );
    final fileName = _file?.name;
    return SubPage(
      title: widget.sms ? 'Review bank messages' : 'Review a statement',
      bottom: widget.sms
          ? addAll
          : current == null
          ? FilledButton(
              onPressed: fileReady ? read : null,
              child: Text(
                busy
                    ? 'Reading…'
                    : fileName != null
                    ? 'Read this file'
                    : 'Choose statement',
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: K.s1,
              children: [
                ?addAll,
                SoftButton(
                  onPressed: fileReady ? _pickAnother : null,
                  label: busy ? 'Reading…' : 'Choose statement',
                ),
              ],
            ),
      children: [
        if (widget.sms)
          Padding(
            padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s3),
            child: Text(
              'Scan up to 250 bank alerts from the last 30 days. Match each HDFC alert to its bank account during review.',
              style: K.small,
            ),
          ),
        SheetSelectField<String>(
          key: ValueKey(selectedAccount?.id),
          value: selectedAccount?.id,
          labelText: widget.sms
              ? 'Account for other alerts'
              : 'Post to account',
          hintText: accounts.isEmpty
              ? 'No accounts available'
              : 'Choose an account',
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
                  _added = const [];
                  if (_file != null && v != null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) read();
                    });
                  }
                }),
        ),
        const SizedBox(height: K.s3),
        if (!widget.sms && accounts.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () =>
                  openAddAccount(context, initiallyTogether: false),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add an account'),
            ),
          ),
        if (widget.sms) ...[
          FilledButton.icon(
            onPressed: busy ? null : read,
            icon: const Icon(Icons.sms_rounded, size: 20),
            label: Text(busy ? 'Reading…' : 'Allow and scan messages'),
          ),
          const SizedBox(height: K.s2),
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
        ],
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: Semantics(
              liveRegion: true,
              child: Notice(error!, tone: K.noticeWarn),
            ),
          ),
        if (error != null && helpDevice != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => showRestrictedSettingsHelp(context, helpDevice),
              child: const Text('Help'),
            ),
          ),
        if (!widget.sms && current == null) ...[
          if (fileName != null) ...[
            Notice(
              selectedAccount == null
                  ? '$fileName is ready. Choose the account it belongs to.'
                  : '$fileName is ready to read.',
              icon: Icons.description_outlined,
            ),
            const SizedBox(height: K.s3),
          ],
          _FileArea(onTap: fileReady ? _pickAnother : null),
          const SizedBox(height: K.s4),
          const SectionTitle('Supported file formats'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text(
              'Use the Excel, CSV or PDF statement from your bank or card. '
              'Scanned PDFs and PDFs with a password work too. The file is read '
              'on this phone. Match refunds and transfers to existing records '
              'during review.',
              style: K.small,
            ),
          ),
        ],
        if (!widget.sms && current != null)
          SectionTitle(
            'Statement preview',
            subtitle: '$source · Account: ${selectedAccount!.name}',
            note: '${shown.length} row${shown.length == 1 ? '' : 's'}',
          ),
        if (current?.note case final note?)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: Notice(note, tone: K.noticeWarn),
          ),
        if (widget.sms)
          for (final suffix
              in shown
                  .where((line) => !app.smsRecorded(line))
                  .map((line) => line.hdfcLastFour)
                  .nonNulls
                  .toSet())
            Padding(
              padding: const EdgeInsets.only(bottom: K.s2),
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
        if (_added.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: AdaptivePair(
              primary: Text(
                '${_added.length} row${_added.length == 1 ? '' : 's'} added',
                style: K.bodyStrong,
              ),
              secondary: TextButton(
                style: AdaptivePair.buttonStyle(context),
                onPressed: () => _undoAll(app),
                child: const Text('Undo import'),
              ),
            ),
          ),
        if (rows.isNotEmpty && fresh.isEmpty && check.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: K.rowPad,
              vertical: K.s3,
            ),
            child: Text('Every row here is already added.', style: K.body),
          ),
        if (check.isNotEmpty) ...[
          SectionTitle(
            'Check these',
            subtitle: 'They may match a record or need a choice',
            note: '${check.length}',
          ),
          ...divided([for (final row in check) row.row]),
          const SizedBox(height: K.s4),
        ],
        if (fresh.isNotEmpty) ...[
          SectionTitle('New', note: '${fresh.length}'),
          ...divided([for (final row in fresh) row.row]),
          const SizedBox(height: K.s4),
        ],
        if (added.isNotEmpty) ...[
          SectionTitle(
            'Already added',
            subtitle: '${added.length} row${added.length == 1 ? '' : 's'}',
            action: _showAdded ? 'Hide' : 'Show',
            onAction: () => setState(() => _showAdded = !_showAdded),
          ),
          if (_showAdded) ...divided([for (final row in added) row.row]),
        ],
      ],
    );
  }

  void _addAll(
    AppController app,
    List<_Judged> fresh,
    String source,
    _StatementPreview? token,
  ) {
    if (!widget.sms && !_canUsePreview(app, fresh.first.account!.id, token)) {
      return;
    }
    final ids = app.addImportLines(
      [for (final row in fresh) (row.line, row.account!)],
      source,
      sms: widget.sms,
    );
    setState(() => _added = ids);
    showUndo(
      ScaffoldMessenger.of(context),
      '${ids.length} row${ids.length == 1 ? '' : 's'} added',
      () => _undoAll(app),
    );
  }

  void _undoAll(AppController app) {
    final ids = _added;
    if (ids.isEmpty || !mounted) return;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    final kept = app.undoImport(ids);
    setState(() => _added = const []);
    if (kept > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$kept stayed because a refund uses them.')),
      );
    }
  }

  _Judged _judge(
    AppController app,
    StatementLine line,
    LedgerAccount? account,
    String source,
    _StatementPreview? token,
  ) {
    final sms = widget.sms;
    final suffix = sms ? line.hdfcLastFour : null;
    final selected = suffix == null ? account : app.hdfcSmsAccount(suffix);
    final seenSms = sms && app.smsRecorded(line);
    _Judged as(_RowState state, _LineRow row) =>
        (state: state, line: line, account: selected, row: row);
    if (selected == null) {
      return as(
        seenSms ? _RowState.added : _RowState.check,
        _LineRow(
          line,
          category: '',
          note: seenSms
              ? 'Already imported'
              : suffix == null
              ? 'Choose an account for this alert above.'
              : 'Choose a bank account for HDFC •$suffix.',
        ),
      );
    }
    final tx = line.entry('me', selected, sms ? 'SMS' : source);
    if (!sms && app.hasStatementReferenceConflict(line, selected)) {
      return as(
        _RowState.check,
        _LineRow(
          line,
          category: tx.category,
          note: 'Transaction ID already imported with a different amount. No changes made.',
        ),
      );
    }
    if (seenSms || app.hasImportedRecord(tx.id)) {
      return as(
        _RowState.added,
        _LineRow(line, category: tx.category, note: 'Already imported'),
      );
    }
    if (!sms && app.recordedFromAlert(line, selected) != null) {
      return as(
        _RowState.added,
        _LineRow(
          line,
          category: tx.category,
          note: 'Already saved from a payment alert',
        ),
      );
    }
    final corrections = sms
        ? const <LedgerTransaction>[]
        : app.statementCorrectionCandidates(line, selected);
    final candidates = app.exactImportCandidates(line, selected, sms: sms);
    final overlap = !sms && app.hasStatementOverlap(line, selected);
    final incoming = !sms && line.signed > 0;
    final debt = !incoming
        ? null
        : app
              .lentDebtCandidatesForInflow(line.signed, title: line.description)
              .firstOrNull;
    final split = !incoming
        ? null
        : app
              .openSplitRepaymentCandidates(
                line.signed,
                title: line.description,
              )
              .firstOrNull;
    bool usable() => sms || _canUsePreview(app, selected.id, token);
    VoidCallback? when(VoidCallback run) => busy
        ? null
        : () {
            if (usable()) run();
          };
    final transfer = looksLikeTransfer(line.description);
    final needsLook =
        overlap ||
        transfer ||
        candidates.isNotEmpty ||
        corrections.isNotEmpty ||
        debt != null ||
        split != null;
    return as(
      needsLook ? _RowState.check : _RowState.fresh,
      _LineRow(
        line,
        category: tx.category,
        note: overlap
            ? 'Possible overlap with an earlier statement'
            : candidates.isNotEmpty
            ? 'Possible match'
            : transfer
            ? 'Could be a transfer between your accounts'
            : null,
        actions: [
          if (candidates.isNotEmpty)
            TextButton(
              onPressed: when(
                () => _match(app, line, selected, candidates, source, usable),
              ),
              child: const Text('Match existing record'),
            ),
          if (corrections.isNotEmpty)
            TextButton(
              onPressed: when(
                () => _reviewCorrection(
                  app,
                  line,
                  selected,
                  corrections,
                  source,
                  token!,
                ),
              ),
              child: const Text('Correct existing expense'),
            ),
          if (debt != null)
            TextButton(
              onPressed: when(
                () => app.addStatementLineAsDebtRepayment(
                  line,
                  selected,
                  source,
                  debt,
                ),
              ),
              child: Text('Repayment from ${debt.person}?'),
            ),
          if (split != null)
            TextButton(
              onPressed: when(
                () => app.addStatementLineAsSplitRepayment(
                  line,
                  selected,
                  source,
                  list: split.list,
                  fromMember: split.fromMember,
                  toMe: split.toMe,
                ),
              ),
              child: Text(
                'Repayment from ${split.fromMember.name} (${split.list.name})?',
              ),
            ),
          TextButton(
            onPressed: when(
              () => _add(app, line, selected, source, overlap, usable),
            ),
            child: Text(
              overlap || candidates.isNotEmpty || corrections.isNotEmpty
                  ? 'Add separately'
                  : tx.kind == TransactionKind.income
                  ? 'Add as income'
                  : 'Add as expense',
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _match(
    AppController app,
    StatementLine line,
    LedgerAccount account,
    List<LedgerTransaction> candidates,
    String source,
    bool Function() usable,
  ) async {
    final match = await showChoiceDialog(
      context,
      title: 'Match existing record',
      choices: candidates,
      label: (record) => record.title,
      detail: (record) => '${record.category} · ${fullDate(record.date)}',
    );
    if (match == null || !mounted || !usable()) return;
    final linked = app.matchImportLine(
      line,
      account,
      match,
      widget.sms ? 'SMS' : source,
      sms: widget.sms,
    );
    if (linked) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('This record is no longer available to match.'),
      ),
    );
  }

  Future<void> _add(
    AppController app,
    StatementLine line,
    LedgerAccount account,
    String source,
    bool overlap,
    bool Function() usable,
  ) async {
    if (overlap) {
      final confirmed = await showSnappyDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: const Text('Add as a separate purchase?'),
          content: const Text(
            'An earlier statement contains a row with the same date, description and amount. Add this only if it is a different transaction.',
          ),
          actions: [
            DialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(dialog, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(dialog, true),
                  child: const Text('Add this row'),
                ),
              ],
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    if (widget.sms) {
      app.addSmsLine(line, account);
    } else if (usable()) {
      app.addStatementLine(line, account, source);
    }
  }
}

/// What a found row still needs.
enum _RowState { fresh, check, added }

typedef _Judged = ({
  _RowState state,
  StatementLine line,
  LedgerAccount? account,
  _LineRow row,
});

/// A large place to tap for choosing the statement file.
class _FileArea extends StatelessWidget {
  const _FileArea({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _DashedEdge(context.tintInk),
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rLg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: K.s4),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: context.tint,
                borderRadius: BorderRadius.circular(K.rMd),
              ),
              child: const Icon(
                Icons.upload_file_rounded,
                size: 38,
                color: K.onTint,
              ),
            ),
            const SizedBox(height: K.s4),
            Text('Pick a file', style: K.h3),
            const SizedBox(height: K.s1),
            Text('PDF, Excel or CSV', style: K.small),
          ],
        ),
      ),
    ),
  );
}

class _DashedEdge extends CustomPainter {
  const _DashedEdge(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final edge = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(K.rLg),
        ),
      );
    for (final line in edge.computeMetrics()) {
      for (var at = 0.0; at < line.length; at += 11) {
        canvas.drawPath(line.extractPath(at, at + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedEdge old) => old.color != color;
}

/// One found row: what it is, when and how much, then what can be done.
class _LineRow extends StatelessWidget {
  const _LineRow(
    this.line, {
    required this.category,
    this.note,
    this.actions = const [],
  });
  final StatementLine line;
  final String category;
  final String? note;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final incoming = line.signed > 0;
    final ink = incoming ? K.positive : K.text;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: K.rowPad, vertical: K.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CategoryCircle(category),
          const SizedBox(width: K.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AdaptivePair(
                  primary: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(line.description, style: K.title),
                      const SizedBox(height: 2),
                      Text(
                        [dayMonth(line.date), ?note].join(' · '),
                        style: K.small,
                      ),
                    ],
                  ),
                  secondary: Semantics(
                    label: money(line.signed, showPaise: true),
                    excludeSemantics: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          kindIcon(
                            incoming
                                ? TransactionKind.income
                                : TransactionKind.expense,
                          ),
                          size: 17,
                          color: ink,
                        ),
                        const SizedBox(width: 2),
                        Flexible(
                          child: Text(
                            money(line.signed.abs(), showPaise: true),
                            style: K.amount.copyWith(color: ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: K.s1),
                  RowActions(strong: true, children: actions),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A label and its value in a dialog. They wrap when the text is large; a
/// [DetailRow] cannot be measured inside a dialog.
class _DialogRow extends StatelessWidget {
  const _DialogRow(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: K.s3),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      spacing: K.s2,
      children: [
        Text(label, style: K.body),
        Text(value, style: K.bodyStrong),
      ],
    ),
  );
}
