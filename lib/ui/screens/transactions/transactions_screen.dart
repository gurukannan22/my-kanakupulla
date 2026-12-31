import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/day_band.dart';
import '../../common/page_tint.dart';
import '../../../domain/ledger.dart';
import '../../../domain/record_search.dart';
import '../../common/category_picker.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/demo_footer.dart';
import '../../common/empty_state.dart';
import '../../common/picker_field.dart';
import '../../common/pill_choices.dart';
import '../../common/record_presentation.dart';
import '../../common/sheet_select_field.dart';
import '../../common/tx_row.dart';
import '../../common/undo_snack.dart';
import '../../common/workspace_switch.dart';
import '../../theme.dart';
import '../add_sheet/add_sheet.dart';
import '../../common/reveal.dart';
import '../../common/thumb_bar.dart';
import '../../common/add_action.dart';
import '../../common/chosen_account.dart';
import '../../shell/tab_page.dart';
import 'record_period.dart';
import 'records_header.dart';

/// Records: the chosen account's, or everyone's, month by month under the
/// coloured header, with search, filters and Add in thumb reach.
class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

const _kinds = [
  'All',
  'Expense',
  'Income',
  'Transfer',
  'Repayment',
  'Adjustment',
];

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  String _kind = 'All';
  String _query = '';
  final _search = TextEditingController();

  /// An account without a pill of its own, such as a loan or a deposit.
  String? _otherAccount;
  String? _label;
  bool _oldestFirst = false;

  /// Null until the owner picks one: then the latest month shows, and a
  /// search looks everywhere.
  RecordPeriod? _period;
  final selected = <String>{};
  bool _reviewOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The day of each record, which is slow to work out for thousands of them.
  final _days = <LedgerTransaction, DateTime>{};
  List<LedgerTransaction>? _daysFor;

  /// Every record without value updates, kept until a record changes.
  List<LedgerTransaction>? _listedFor;
  List<LedgerTransaction> _listed = const [];

  (List<LedgerAccount>, List<LedgerTransaction>, Map<String, int>)? _worked;

  /// The balance after each record. Kept until an account or a record changes,
  /// because every letter typed in the search asks again.
  Map<String, int> _balances(
    List<LedgerAccount> accounts,
    List<LedgerTransaction> records,
  ) {
    if (_worked case (final a, final r, final done)
        when identical(r, records) && listEquals(a, accounts)) {
      return done;
    }
    final result = combinedBalancesAfter(accounts, records);
    _worked = (accounts, records, result);
    return result;
  }

  void _chooseAccount(String? id) {
    final app = ref.read(bookControllerProvider);
    final pill = chosenAccount(app, id) != null;
    ref.read(chosenAccountProvider.notifier).choose(pill ? id : null);
    _otherAccount = pill ? null : id;
  }

  Future<void> _openFilters(RecordPeriod shown) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final app = ref.read(bookControllerProvider);
    final today = DateUtils.dateOnly(DateTime.now());
    final accounts = app.accounts;
    final labels = _availableLabels(app.transactions);
    final startAccount =
        chosenAccount(app, ref.read(chosenAccountProvider))?.id ??
        _otherAccount;
    var kind = _kind;
    var label = labels.contains(_label) ? _label : null;
    var oldestFirst = _oldestFirst;
    var accountFilter = accounts.any((a) => a.id == startAccount)
        ? startAccount
        : null;
    var period = _period;
    var review = _reviewOnly;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        K.rowPad,
                        0,
                        K.rowPad,
                        K.s3,
                      ),
                      child: Text('Filters', style: K.h2),
                    ),
                    SheetSelectField<String>(
                      value: accountFilter ?? '',
                      labelText: 'Account',
                      options: [
                        const SheetSelectOption(
                          value: '',
                          label: 'All accounts',
                        ),
                        for (final a in accounts)
                          SheetSelectOption(
                            value: a.id,
                            label: a.name,
                            searchText:
                                a.bankDetails?.bankName ??
                                a.cardDetails?.coBrand,
                            child: AccountLabel(a),
                          ),
                      ],
                      onChanged: (v) =>
                          setSheet(() => accountFilter = v == '' ? null : v),
                    ),
                    if (labels.isNotEmpty) ...[
                      const SizedBox(height: K.s2),
                      SheetSelectField<String>(
                        value: label ?? '',
                        labelText: 'Label',
                        options: [
                          const SheetSelectOption(
                            value: '',
                            label: 'All labels',
                          ),
                          for (final entry in labels)
                            SheetSelectOption(value: entry, label: entry),
                        ],
                        onChanged: (value) =>
                            setSheet(() => label = value == '' ? null : value),
                      ),
                    ],
                    const SizedBox(height: K.s2),
                    PickerField(
                      label: 'Date range',
                      value: (period ?? shown).title(today),
                      onOpen: () async {
                        final picked = await pickRecordPeriod(
                          context,
                          current: period ?? shown,
                        );
                        if (picked != null && context.mounted) {
                          setSheet(() => period = picked);
                        }
                      },
                    ),
                    const _FilterHeading('Type'),
                    PillChoices(
                      options: _kinds,
                      selected: kind,
                      onSelected: (v) => setSheet(() => kind = v),
                    ),
                    const _FilterHeading('Sort by date'),
                    PillChoices(
                      options: const ['Newest first', 'Oldest first'],
                      selected: oldestFirst ? 'Oldest first' : 'Newest first',
                      onSelected: (v) =>
                          setSheet(() => oldestFirst = v == 'Oldest first'),
                    ),
                    const SizedBox(height: K.s2),
                    SwitchListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: K.rowPad,
                      ),
                      value: review,
                      onChanged: (v) => setSheet(() => review = v),
                      title: Text('Needs review only', style: K.title),
                      subtitle: Text(
                        'Records that need you to check their details',
                        style: K.small,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ThumbZone(
              color: Colors.transparent,
              child: Row(
                children: [
                  Expanded(
                    child: _QuietButton(
                      'Reset',
                      onPressed: () => setSheet(() {
                        kind = 'All';
                        review = false;
                        accountFilter = null;
                        label = null;
                        oldestFirst = false;
                        period = null;
                      }),
                    ),
                  ),
                  const SizedBox(width: K.s2),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Apply filters'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (apply != true || !mounted) return;
    setState(() {
      _kind = kind;
      _reviewOnly = review;
      if (accountFilter != startAccount) _chooseAccount(accountFilter);
      _period = period;
      _label = label;
      _oldestFirst = oldestFirst;
    });
  }

  List<String> _availableLabels(Iterable<LedgerTransaction> records) =>
      records
          .expand((t) => t.labels)
          .where((label) => label.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  void _resetFilters({bool reviewOnly = false}) => setState(() {
    _search.clear();
    _query = '';
    _kind = 'All';
    _reviewOnly = reviewOnly;
    _stopSelecting();
    _chooseAccount(null);
    _period = null;
    _label = null;
    _oldestFirst = false;
  });

  void _stopSelecting() {
    ref.read(pickingRecordsProvider.notifier).set(false);
    selected.clear();
  }

  void _startSelecting() => ref.read(pickingRecordsProvider.notifier).set(true);

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    ref.listen(chosenAccountProvider, (_, id) {
      setState(() {
        if (id != null) _otherAccount = null;
        _stopSelecting();
      });
    });
    final selecting = ref.watch(pickingRecordsProvider);
    ref.listen(pickingRecordsProvider, (_, on) {
      if (!on) setState(selected.clear);
    });
    final pill = chosenAccount(app, ref.watch(chosenAccountProvider));
    final other = pill != null
        ? null
        : app.accounts.where((a) => a.id == _otherAccount).firstOrNull;
    final account = pill ?? other;
    final today = DateUtils.dateOnly(DateTime.now());
    final q = _query.trim().toLowerCase();
    final all = app.transactions;
    if (!identical(_listedFor, all)) {
      _listedFor = all;
      _listed = listedRecords(all);
    }
    final transactions = _listed;
    final activeLabel = transactions.any((t) => t.labels.contains(_label))
        ? _label
        : null;
    final own = [
      for (final t in transactions)
        if (!t.offRecords &&
            (account == null ||
                t.postings.any((p) => p.accountId == account.id)))
          t,
    ];
    final period =
        _period ??
        (q.isNotEmpty || _reviewOnly || activeLabel != null
            ? RecordPeriod.all
            : RecordPeriod.latest(own, today));
    if (!identical(_daysFor, transactions)) {
      _daysFor = transactions;
      _days.clear();
    }
    DateTime dayOf(LedgerTransaction t) =>
        _days[t] ??= DateUtils.dateOnly(t.date.toLocal());
    bool fits(LedgerTransaction t, RecordPeriod period) {
      if (activeLabel != null && !t.labels.contains(activeLabel)) return false;
      if (_kind != 'All' && recordTypeLabel(t) != _kind) return false;
      if (_reviewOnly && t.status != RecordStatus.needsReview) return false;
      if (!period.includes(dayOf(t), today)) return false;
      return recordMatches(t, q);
    }

    final list = own.where((t) => fits(t, period)).toList();
    if (_oldestFirst) list.sort((a, b) => a.date.compareTo(b.date));

    // The months beside the shown one, as far as there are records.
    DateTime? previous, next;
    if (period.month case final month?) {
      final now = DateTime(today.year, today.month);
      final after = DateTime(month.year, month.month + 1);
      if (own.any((t) => dayOf(t).isBefore(month))) {
        previous = DateTime(month.year, month.month - 1);
      }
      if (month.isBefore(now) || own.any((t) => !dayOf(t).isBefore(after))) {
        next = after;
      }
    }
    // One account: its own balance. All accounts: every active bank account
    // together, so investments, cards and loans stay out.
    final balances = _balances(
      account == null
          ? [
              for (final a in app.activeAccounts)
                if (a.kind == AccountKind.asset && a.icon == 'bank') a,
            ]
          : [account],
      all,
    );
    final balanceLabel = account == null ? 'Bank bal' : 'Bal';
    final filterCount =
        (_reviewOnly ? 1 : 0) +
        (other != null ? 1 : 0) +
        (_kind != 'All' ? 1 : 0) +
        (activeLabel != null ? 1 : 0) +
        (_oldestFirst ? 1 : 0) +
        (_period != null && period.month == null ? 1 : 0);
    final picked = list.where((t) => selected.contains(t.id)).toList();
    final allPicked = list.isNotEmpty && picked.length == list.length;

    final byDay = <DateTime, List<LedgerTransaction>>{};
    for (final t in list) {
      (byDay[dayOf(t)] ??= []).add(t);
    }
    final groups = byDay.entries.toList();

    void toggle(LedgerTransaction t) => setState(() {
      if (!selected.remove(t.id)) selected.add(t.id);
    });

    final notice = switch (app.debtRepaymentMigrationNotice) {
      final n? when !n.dismissed && (n.converted > 0 || n.needsReview > 0) =>
        _RepaymentNotice(
          converted: n.converted,
          needsReview: n.needsReview,
          onDismiss: app.dismissDebtMigrationNotice,
          onReview:
              n.needsReview > 0 &&
                  (!_reviewOnly ||
                      q.isNotEmpty ||
                      _kind != 'All' ||
                      account != null ||
                      _period != null ||
                      activeLabel != null)
              ? () => _resetFilters(reviewOnly: true)
              : null,
        ),
      _ => null,
    };

    final chips = [
      if (other != null)
        _chip(
          other.name,
          'Remove account filter',
          () => _otherAccount = null,
          avatar: AccountBadge(other),
        ),
      if (_kind != 'All')
        _chip(_kind, 'Remove type filter', () => _kind = 'All'),
      if (_period != null && period.month == null)
        _chip(period.title(today), 'Remove date filter', () => _period = null),
      if (activeLabel != null)
        _chip(activeLabel, 'Remove label filter', () => _label = null),
      if (_oldestFirst)
        _chip(
          'Oldest first',
          'Restore newest first',
          () => _oldestFirst = false,
        ),
      if (_reviewOnly)
        _chip(
          'Needs review',
          'Remove needs review filter',
          () => _reviewOnly = false,
        ),
    ];

    final records = CustomScrollView(
      // Each account opens at its top.
      key: ValueKey(account?.id),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        if (!selecting)
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: RecordsHeader(
                records: list,
                period: period,
                today: today,
                hidden: !app.showBalance,
                accountRecords: pill == null ? null : own,
                previous: previous,
                next: next,
                onSelect: list.isEmpty ? null : _startSelecting,
                onMonth: (m) => setState(() => _period = RecordPeriod.month(m)),
                onPickPeriod: () async {
                  final p = await pickRecordPeriod(context, current: period);
                  if (p != null && mounted) setState(() => _period = p);
                },
              ),
            ),
          ),
        if (!selecting)
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: K.pad),
            sliver: SliverList.list(
              children: [
                if (app.linked)
                  const Padding(
                    padding: EdgeInsets.only(top: K.s3),
                    child: WorkspaceSwitch(),
                  ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: K.s3),
                    child: notice,
                  ),
                SnappySize(
                  child: chips.isEmpty
                      ? const SizedBox(width: double.infinity)
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: K.s1),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: chips,
                          ),
                        ),
                ),
                if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: K.s4),
                    child: own.isEmpty && account == null
                        ? EmptyState(
                            title: 'No records yet',
                            message: 'Add an expense, income or transfer to get started.',
                            icon: Icons.receipt_long_outlined,
                            actionLabel: 'Add a record',
                            onAction: _add,
                          )
                        : own.isEmpty && q.isEmpty
                        ? EmptyState(
                            title: 'No records yet',
                            message:
                                'Records you add to ${account!.name} appear here.',
                            icon: Icons.receipt_long_outlined,
                            actionLabel: 'Add a record',
                            onAction: _add,
                          )
                        : _nothingFound(
                            account: account,
                            period: period.title(today),
                            searching: q.isNotEmpty,
                            filtered:
                                q.isNotEmpty ||
                                _kind != 'All' ||
                                _reviewOnly ||
                                activeLabel != null,
                            otherDates: own.any(
                              (t) => fits(t, RecordPeriod.all),
                            ),
                            otherAccounts: transactions.any(
                              (t) => fits(t, RecordPeriod.all),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        SliverList.builder(
          itemCount: groups.length,
          itemBuilder: (context, i) {
            final day = groups[i].key;
            final items = groups[i].value;
            // The day closed at the balance after its latest record.
            final latest = _oldestFirst ? items.reversed : items;
            final closing = latest
                .map((t) => balances[t.id])
                .nonNulls
                .firstOrNull;
            // Only the days on screen at first rise; scrolling stays plain.
            return Reveal(
              index: i,
              child: RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DayBand(
                      label: dayHeader(day, today),
                      note: closing == null || !app.showBalance
                          ? null
                          : '$balanceLabel ${money(closing)}',
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: K.pad),
                      child: Column(
                        children: [
                          for (final t in items)
                            TxRow(
                              t,
                              showDate: false,
                              showAccount: account == null,
                              picked: selecting
                                  ? selected.contains(t.id)
                                  : null,
                              onTap: selecting ? () => toggle(t) : null,
                              onLongPress: selecting
                                  ? null
                                  : () {
                                      HapticFeedback.mediumImpact();
                                      setState(() => selected.add(t.id));
                                      _startSelecting();
                                    },
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 32),
            child: Align(alignment: Alignment.topLeft, child: DemoFooter()),
          ),
        ),
      ],
    );

    return TabPage(
      alerts: !selecting,
      top: !selecting
          ? const AccountPills()
          : Row(
              children: [
                IconButton(
                  tooltip: 'Exit selection',
                  color: K.onTint,
                  onPressed: _stopSelecting,
                  icon: const Icon(Icons.close_rounded),
                ),
                Expanded(
                  child: Text(
                    '${picked.length} of ${list.length} selected',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.h3.copyWith(color: K.onTint),
                  ),
                ),
                if (!allPicked)
                  Flexible(
                    child: TextButton(
                      style: TextButton.styleFrom(foregroundColor: K.onTint),
                      onPressed: () => setState(
                        () => selected.addAll(list.map((t) => t.id)),
                      ),
                      child: const FittedBox(child: Text('Select all')),
                    ),
                  ),
              ],
            ),
      body: Column(
        children: [
          Expanded(
            child: RevealGroup(
              child: selecting ? records : AccountSwipe(child: records),
            ),
          ),
          ThumbZone(
            child: selecting
                ? Row(
                    children: [
                      _QuietButton(
                        'Clear',
                        onPressed: picked.isEmpty
                            ? null
                            : () => setState(selected.clear),
                      ),
                      const SizedBox(width: K.s2),
                      Expanded(
                        child: FilledButton(
                          onPressed: picked.isEmpty
                              ? null
                              : () => _categorize(picked),
                          child: FittedBox(
                            child: Text('Categorize (${picked.length})'),
                          ),
                        ),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: ThumbSearch(
                          controller: _search,
                          hint: 'Search records',
                          onChanged: (v) => setState(() => _query = v),
                          trailing: IconButton(
                            tooltip: filterCount > 0
                                ? 'Filters, $filterCount on'
                                : 'Filters',
                            color: filterCount > 0 ? context.tintInk : K.text,
                            onPressed: () => _openFilters(period),
                            icon: Badge.count(
                              count: filterCount,
                              isLabelVisible: filterCount > 0,
                              backgroundColor: context.tint,
                              textColor: K.onTint,
                              child: const Icon(Icons.tune_rounded),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: K.s2),
                      AddAction(
                        label: 'Add',
                        tooltip: 'Add record',
                        onPressed: _add,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Says why the list is empty and offers the step that finds something.
  Widget _nothingFound({
    required LedgerAccount? account,
    required String period,
    required bool searching,
    required bool filtered,
    required bool otherDates,
    required bool otherAccounts,
  }) {
    if (otherDates) {
      return EmptyState(
        title: filtered ? 'No matches in $period' : 'No records in $period',
        message: filtered
            ? 'There are matches on other dates.'
            : 'Your records are on other dates.',
        icon: Icons.event_busy_rounded,
        actionLabel: searching ? 'Search all dates' : 'Show all dates',
        onAction: () => setState(() => _period = RecordPeriod.all),
      );
    }
    if (account != null && otherAccounts) {
      return EmptyState(
        title: 'No matches in ${account.name}',
        message: 'There are matches in your other accounts.',
        icon: Icons.search_off_rounded,
        actionLabel: searching ? 'Search all accounts' : 'Show all accounts',
        onAction: () => setState(() {
          _chooseAccount(null);
          _period = RecordPeriod.all;
        }),
      );
    }
    return EmptyState(
      title: 'No matching records',
      message: searching
          ? 'Search by note, category, label or exact amount.'
          : 'Change or clear your filters to see more.',
      icon: Icons.search_off_rounded,
      actionLabel: searching ? 'Clear search and filters' : 'Clear filters',
      onAction: _resetFilters,
    );
  }

  void _add() =>
      showAddSheet(context, accountId: ref.read(chosenAccountProvider));

  Widget _chip(
    String label,
    String tooltip,
    VoidCallback remove, {
    Widget? avatar,
  }) => InputChip(
    avatar: avatar,
    label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
    deleteButtonTooltipMessage: tooltip,
    onDeleted: () => setState(remove),
  );

  Future<void> _categorize(List<LedgerTransaction> records) async {
    final app = ref.read(bookControllerProvider);
    // Transfers and balance adjustments have no category.
    final open = [
      for (final t in records)
        if (t.kind != TransactionKind.transfer) t,
    ];
    final messenger = ScaffoldMessenger.of(context);
    if (open.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Transfers have no category to change.')),
      );
      return;
    }
    final kinds = {for (final t in open) t.kind};
    final v = await pickCategory(
      context,
      kind: kinds.length == 1 ? kinds.first : TransactionKind.expense,
      history: app.transactions,
    );
    if (v == null || !mounted) return;
    final changed = <(LedgerTransaction, LedgerTransaction)>[];
    for (final t in open) {
      final next = t.revised(category: v);
      try {
        app.revise(t, next);
        changed.add((t, next));
      } on StateError {
        // A gold loan's own records keep their category.
      }
    }
    _stopSelecting();
    final kept = records.length - changed.length;
    final message = [
      '${changed.length} ${changed.length == 1 ? 'record' : 'records'} moved to $v.',
      if (kept > 0) '$kept left as ${kept == 1 ? 'it was' : 'they were'}.',
    ].join(' ');
    if (changed.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    showUndo(messenger, message, () {
      for (final (before, after) in changed) {
        try {
          app.revise(after, before);
        } on StateError {
          // Changed or deleted since, so the newer version stays.
        }
      }
    });
  }
}

class _FilterHeading extends StatelessWidget {
  const _FilterHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(K.rowPad, K.s4, K.rowPad, K.s1),
    child: Text(text, style: K.title),
  );
}

/// The soft partner of a filled button.
class _QuietButton extends StatelessWidget {
  const _QuietButton(this.label, {required this.onPressed});
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: K.soft,
      foregroundColor: K.text,
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Says that debt repayments were told apart from income, once.
class _RepaymentNotice extends StatelessWidget {
  const _RepaymentNotice({
    required this.converted,
    required this.needsReview,
    required this.onDismiss,
    required this.onReview,
  });
  final int converted, needsReview;
  final VoidCallback onDismiss;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final tone = needsReview > 0 ? K.noticeWarn : K.notice;
    return Material(
      color: tone.bg,
      borderRadius: BorderRadius.circular(K.rMd),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(K.s4, K.s2, K.s1, K.s2),
        child: Row(
          children: [
            Icon(Icons.handshake_rounded, size: 22, color: tone.fg),
            const SizedBox(width: K.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    needsReview > 0
                        ? '$needsReview record${needsReview == 1 ? '' : 's'} may be debt repayments'
                        : '$converted debt repayment${converted == 1 ? '' : 's'} updated',
                    style: K.bodyStrong.copyWith(color: tone.fg),
                  ),
                  Text(
                    needsReview > 0
                        ? 'Open each flagged record to mark it as a repayment or keep it as income.'
                        : 'Repayments you received are now separated from income.',
                    style: K.small.copyWith(color: tone.fg),
                  ),
                  if (onReview != null)
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: tone.fg,
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: onReview,
                      child: const Text('Review flagged records'),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Dismiss notice',
              color: tone.fg,
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: onDismiss,
            ),
          ],
        ),
      ),
    );
  }
}
