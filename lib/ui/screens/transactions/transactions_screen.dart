import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/account_credit.dart';
import '../../../domain/ledger.dart';
import '../../common/category_picker.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/demo_footer.dart';
import '../../common/empty_state.dart';
import '../../common/eyebrow.dart';
import '../../common/k_card.dart';
import '../../common/money_label.dart';
import '../../common/picker_field.dart';
import '../../common/pill_choices.dart';
import '../../common/record_presentation.dart';
import '../../common/sheet_select_field.dart';
import '../../common/tx_row.dart';
import '../../common/workspace_switch.dart';
import '../../theme.dart';
import '../add_sheet/add_sheet.dart';
import '../../common/full_date.dart';
import '../../common/reveal.dart';

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key, this.onAdd});
  final VoidCallback? onAdd;
  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  String _kind = 'All';
  String _query = '';
  final _search = TextEditingController();

  String? account;
  String? _label;
  bool _oldestFirst = false;
  DateTimeRange? range;
  final selected = <String>{};
  bool selecting = false;
  bool _reviewOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final app = ref.read(bookControllerProvider);
    final accounts = app.accounts;
    final labels = _availableLabels(app.transactions);
    var label = labels.contains(_label) ? _label : null;
    var oldestFirst = _oldestFirst;
    var accountFilter = accounts.any((a) => a.id == account) ? account : null;
    var dates = range;
    final today = DateUtils.dateOnly(DateTime.now());
    final presets = {
      for (final period in AccountRecordRange.values)
        if (period != AccountRecordRange.all)
          period: DateTimeRange(start: period.startDate(today), end: today),
    };
    var review = _reviewOnly;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheet) {
            final hasAnyFilter =
                review ||
                accountFilter != null ||
                label != null ||
                oldestFirst ||
                dates != null;
            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text('Filters', style: K.h2)),
                        if (hasAnyFilter)
                          TextButton(
                            onPressed: () => setSheet(() {
                              review = false;
                              accountFilter = null;
                              label = null;
                              oldestFirst = false;
                              dates = null;
                            }),
                            child: const Text('Reset'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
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
                      const SizedBox(height: 12),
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
                    const SizedBox(height: 12),
                    SheetSelectField<bool>(
                      value: oldestFirst,
                      labelText: 'Sort by date',
                      searchable: false,
                      options: const [
                        SheetSelectOption(value: false, label: 'Newest first'),
                        SheetSelectOption(value: true, label: 'Oldest first'),
                      ],
                      onChanged: (value) =>
                          setSheet(() => oldestFirst = value ?? false),
                    ),
                    const SizedBox(height: 14),
                    Text('Date range', style: K.label),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: dates == null,
                          onSelected: (_) => setSheet(() => dates = null),
                        ),
                        for (final entry in presets.entries)
                          ChoiceChip(
                            label: Text(entry.key.label),
                            selected:
                                dates != null &&
                                DateUtils.isSameDay(
                                  dates!.start,
                                  entry.value.start,
                                ) &&
                                DateUtils.isSameDay(
                                  dates!.end,
                                  entry.value.end,
                                ),
                            onSelected: (_) =>
                                setSheet(() => dates = entry.value),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    PickerField(
                      label: 'Custom range',
                      value: dates == null
                          ? 'All dates'
                          : '${dayMonth(dates!.start)} – ${dayMonth(dates!.end)}',
                      clearTooltip: 'Clear dates',
                      onClear: dates == null
                          ? null
                          : () => setSheet(() => dates = null),
                      onOpen: () async {
                        final r = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200, 12, 31),
                          initialDateRange: dates,
                        );
                        if (r != null && context.mounted) {
                          setSheet(() => dates = r);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    KCard(
                      padding: EdgeInsets.zero,
                      borderColor: K.border,
                      child: SwitchListTile(
                        value: review,
                        onChanged: (v) => setSheet(() => review = v),
                        title: Text('Needs review only', style: K.title),
                        subtitle: Text(
                          'Records that need you to check their details',
                          style: K.small,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => Navigator.pop(context, review),
                      child: const Text('Apply filters'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    if (result != null && mounted) {
      setState(() {
        _reviewOnly = result;
        account = accountFilter;
        range = dates;
        _label = label;
        _oldestFirst = oldestFirst;
      });
    }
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
    selected.clear();
    selecting = false;
    account = null;
    range = null;
    _label = null;
    _oldestFirst = false;
  });

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final q = _query.trim().toLowerCase();
    final filteredAccount = app.accounts
        .where((a) => a.id == account)
        .firstOrNull;
    final transactions = app.transactions;
    final activeLabel = transactions.any((t) => t.labels.contains(_label))
        ? _label
        : null;
    final list = transactions.where((t) {
      if (activeLabel != null && !t.labels.contains(activeLabel)) return false;
      if (_kind != 'All' && recordTypeLabel(t) != _kind) return false;
      if (_reviewOnly && t.status != RecordStatus.needsReview) return false;
      if (filteredAccount != null &&
          !t.postings.any((p) => p.accountId == filteredAccount.id)) {
        return false;
      }
      final date = DateUtils.dateOnly(t.date.toLocal());
      if (range != null &&
          (date.isBefore(range!.start) || date.isAfter(range!.end))) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.labels.any((l) => l.toLowerCase().contains(q));
    }).toList();
    if (_oldestFirst) {
      list.sort((a, b) => a.date.compareTo(b.date));
    }
    final today = DateUtils.dateOnly(DateTime.now());
    final period = range == null
        ? AccountRecordRange.all
        : AccountRecordRange.values
              .where(
                (p) =>
                    p != AccountRecordRange.all &&
                    DateUtils.isSameDay(range!.start, p.startDate(today)) &&
                    DateUtils.isSameDay(range!.end, today),
              )
              .firstOrNull;
    final periodTitle = period == null
        ? '${dayMonth(range!.start)} – ${dayMonth(range!.end)}'
        : _periodName(period);
    final total = list.fold<int>(0, (sum, t) => sum + recordSignedPaise(t));
    // Filtered: that account's own balance. All accounts: every active bank
    // account together, so investments, cards and loans stay out.
    final balances = filteredAccount == null
        ? combinedBalancesAfter(
            app.activeAccounts.where(
              (a) => a.kind == AccountKind.asset && a.icon == 'bank',
            ),
            transactions,
          )
        : balancesAfter(filteredAccount, transactions);
    final balanceLabel = filteredAccount == null ? 'Bank bal' : 'Bal';
    final filterCount =
        (_reviewOnly ? 1 : 0) +
        (filteredAccount != null ? 1 : 0) +
        (activeLabel != null ? 1 : 0) +
        (_oldestFirst ? 1 : 0) +
        (range != null ? 1 : 0);
    final picked = list.where((t) => selected.contains(t.id)).toList();
    final allPicked = list.isNotEmpty && picked.length == list.length;
    const figures = [FontFeature.tabularFigures()];

    final byDay = <DateTime, List<LedgerTransaction>>{};
    for (final t in list) {
      final day = DateUtils.dateOnly(t.date.toLocal());
      (byDay[day] ??= []).add(t);
    }
    final groups = byDay.entries.toList();
    final accountNames = {
      for (final a in app.accounts)
        if (a.isFinancialAccount) a.id: a.name,
    };

    final search = TextField(
      controller: _search,
      onChanged: (v) => setState(() => _query = v),
      style: K.body.copyWith(color: K.text),
      textAlignVertical: TextAlignVertical.center,
      decoration: InputDecoration(
        hintText: 'Search records',
        filled: true,
        fillColor: K.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 11,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(K.rMd),
          borderSide: BorderSide(color: K.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(K.rMd),
          borderSide: BorderSide(color: K.button, width: 1.5),
        ),
        prefixIcon: Icon(Icons.search_rounded, size: 20, color: K.muted),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(
                tooltip: 'Clear search',
                onPressed: () => setState(() {
                  _search.clear();
                  _query = '';
                }),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
      ),
    );
    final filters = OutlinedButton.icon(
      onPressed: _openFilters,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        backgroundColor: filterCount > 0
            ? K.pick(const Color(0xff27344d), K.navy)
            : K.surface,
        foregroundColor: filterCount > 0 ? K.text : K.muted,
        side: BorderSide(color: filterCount > 0 ? K.button : K.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(K.rMd),
        ),
      ),
      icon: Icon(
        Icons.tune_rounded,
        size: 18,
        color: filterCount > 0 ? K.button : K.muted,
      ),
      label: Text(filterCount > 0 ? 'Filters · $filterCount' : 'Filters'),
    );
    final select = Material(
      color: selecting ? K.pick(const Color(0xff27344d), K.navy) : K.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(K.rMd),
        side: BorderSide(color: selecting ? K.button : K.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: selecting ? 'Cancel selection' : 'Select records',
        isSelected: selecting,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: list.isEmpty && !selecting
            ? null
            : () => setState(() {
                selecting = !selecting;
                selected.clear();
              }),
        icon: Icon(Icons.checklist_rounded, color: K.muted),
        selectedIcon: Icon(Icons.checklist_rounded, color: K.button),
      ),
    );

    final hasFilterChips =
        filteredAccount != null ||
        range != null ||
        _reviewOnly ||
        activeLabel != null ||
        _oldestFirst;

    return RevealGroup(
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            sliver: SliverList.list(
              children: [
                const WorkspaceSwitch(),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth < 300 ||
                        MediaQuery.textScalerOf(context).scale(14) > 19) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          search,
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Flexible(child: filters),
                              const Spacer(),
                              select,
                            ],
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: search),
                        const SizedBox(width: 8),
                        filters,
                        const SizedBox(width: 6),
                        select,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 6),
                PillChoices(
                  options: const [
                    'All',
                    'Expense',
                    'Income',
                    'Transfer',
                    'Repayment',
                    'Adjustment',
                  ],
                  selected: _kind,
                  onSelected: (v) => setState(() => _kind = v),
                ),
                if (app.debtRepaymentMigrationNotice case final notice?
                    when !notice.dismissed &&
                        (notice.converted > 0 || notice.needsReview > 0)) ...[
                  const SizedBox(height: 8),
                  KCard(
                    color: K.notice.bg,
                    borderColor: K.notice.fg.withValues(alpha: .2),
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.call_received_rounded,
                              size: 18,
                              color: K.notice.fg,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                notice.needsReview > 0
                                    ? '${notice.needsReview} record${notice.needsReview == 1 ? '' : 's'} may be debt repayments'
                                    : '${notice.converted} debt repayment${notice.converted == 1 ? '' : 's'} updated',
                                style: K.title,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Dismiss notice',
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: app.dismissDebtMigrationNotice,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          notice.needsReview > 0
                              ? 'Open each flagged record to mark it as a repayment or keep it as income.'
                              : 'Repayments you received are now separated from income.',
                          style: K.small.copyWith(color: K.muted),
                        ),
                        if (notice.needsReview > 0 &&
                            (!_reviewOnly ||
                                q.isNotEmpty ||
                                _kind != 'All' ||
                                filteredAccount != null ||
                                range != null ||
                                activeLabel != null)) ...[
                          const SizedBox(height: 6),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: () => _resetFilters(reviewOnly: true),
                              child: const Text('Review flagged records'),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                SnappySize(
                  child: hasFilterChips
                      ? Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (filteredAccount != null)
                                InputChip(
                                  avatar: AccountBadge(filteredAccount),
                                  label: Text(
                                    filteredAccount.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  deleteButtonTooltipMessage:
                                      'Remove account filter',
                                  onDeleted: () =>
                                      setState(() => account = null),
                                ),
                              if (range != null)
                                InputChip(
                                  label: Text(periodTitle),
                                  deleteButtonTooltipMessage:
                                      'Remove date filter',
                                  onDeleted: () => setState(() => range = null),
                                ),
                              if (activeLabel != null)
                                InputChip(
                                  label: Text(
                                    activeLabel,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  deleteButtonTooltipMessage:
                                      'Remove label filter',
                                  onDeleted: () =>
                                      setState(() => _label = null),
                                ),
                              if (_oldestFirst)
                                InputChip(
                                  label: const Text('Oldest first'),
                                  deleteButtonTooltipMessage:
                                      'Restore newest first',
                                  onDeleted: () =>
                                      setState(() => _oldestFirst = false),
                                ),
                              if (_reviewOnly)
                                InputChip(
                                  label: const Text('Needs review'),
                                  deleteButtonTooltipMessage:
                                      'Remove needs review filter',
                                  onDeleted: () =>
                                      setState(() => _reviewOnly = false),
                                ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const SizedBox(height: 10),
                if (list.isEmpty) ...[
                  if (app.transactions.isEmpty)
                    EmptyState(
                      title: 'No records yet',
                      message:
                          'Add an expense, income or transfer to get started.',
                      icon: Icons.receipt_long_outlined,
                      actionLabel: 'Add a record',
                      onAction: widget.onAdd ?? () => showAddSheet(context),
                    )
                  else
                    EmptyState(
                      title: 'No matching records',
                      message: 'Try a different search or clear your filters.',
                      icon: Icons.search_off_rounded,
                      actionLabel: 'Clear search and filters',
                      onAction: _resetFilters,
                    ),
                ],
              ],
            ),
          ),
          if (list.isNotEmpty) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              sliver: SliverToBoxAdapter(
                child: SnappySwitcher(
                  child: KCard(
                    key: ValueKey(selecting),
                    padding: selecting
                        ? const EdgeInsets.fromLTRB(12, 8, 8, 8)
                        : const EdgeInsets.fromLTRB(6, 6, 14, 6),
                    borderColor: selecting ? K.button : K.border,
                    color: selecting
                        ? K.pick(const Color(0xff1e2738), K.navy)
                        : K.surface,
                    child: selecting
                        ? Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 4,
                            runSpacing: 2,
                            children: [
                              Text(
                                '${picked.length} of ${list.length} selected',
                                style: K.bodyStrong,
                              ),
                              TextButton(
                                onPressed: () => setState(() {
                                  if (allPicked) {
                                    selected.clear();
                                  } else {
                                    selected.addAll(list.map((t) => t.id));
                                  }
                                }),
                                child: Text(allPicked ? 'Clear' : 'Select all'),
                              ),
                              TextButton(
                                onPressed: picked.isEmpty
                                    ? null
                                    : () => _categorize(picked),
                                child: Text('Categorize (${picked.length})'),
                              ),
                              IconButton(
                                tooltip: 'Exit selection',
                                onPressed: () => setState(() {
                                  selecting = false;
                                  selected.clear();
                                }),
                                icon: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: K.muted,
                                ),
                              ),
                            ],
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) => Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: constraints.maxWidth,
                                  ),
                                  child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 2,
                                    runSpacing: 2,
                                    children: [
                                      PopupMenuButton<AccountRecordRange?>(
                                        tooltip: 'Change period',
                                        onSelected: (p) =>
                                            _pickPeriod(p, today),
                                        itemBuilder: (context) => [
                                          for (final p
                                              in AccountRecordRange.values)
                                            CheckedPopupMenuItem(
                                              value: p,
                                              checked: p == period,
                                              child: Text(_periodName(p)),
                                            ),
                                          const PopupMenuDivider(),
                                          const PopupMenuItem(
                                            value: null,
                                            child: Text('Custom range…'),
                                          ),
                                        ],
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minHeight: 40,
                                            maxWidth: constraints.maxWidth,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    periodTitle,
                                                    style: K.bodyStrong,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                                const SizedBox(width: 2),
                                                Icon(
                                                  Icons.expand_more_rounded,
                                                  size: 18,
                                                  color: K.muted,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '· ${list.length} record${list.length == 1 ? '' : 's'}',
                                        style: K.small.copyWith(color: K.muted),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Semantics(
                                    label: app.showBalance
                                        ? 'Net for $periodTitle: ${money(total, signed: total != 0)}'
                                        : 'Net hidden',
                                    child: MoneyLabel(
                                      app.showBalance
                                          ? money(total, signed: total != 0)
                                          : K.masked,
                                      style: K.bodyStrong.copyWith(
                                        fontSize: 16,
                                        color: !app.showBalance
                                            ? K.muted
                                            : total > 0
                                            ? K.positive
                                            : total < 0
                                            ? K.destructive
                                            : K.text,
                                        fontFeatures: figures,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.builder(
                itemCount: groups.length,
                itemBuilder: (context, i) {
                  final group = groups[i];
                  final day = group.key;
                  final dayItems = group.value;
                  // Only the days on screen at first rise; scrolling stays plain.
                  return Reveal(
                    index: i,
                    child: RepaintBoundary(
                      child: Padding(
                        padding: EdgeInsets.only(
                          bottom: i < groups.length - 1 ? 16 : 0,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Eyebrow(_dayHeader(day, today)),
                                  ),
                                  if (dayItems.length > 1)
                                    Text(
                                      '${dayItems.length} records',
                                      style: K.small,
                                    ),
                                ],
                              ),
                            ),
                            KCard(
                              padding: EdgeInsets.zero,
                              borderColor: K.border,
                              child: Column(
                                children: [
                                  for (var j = 0; j < dayItems.length; j++)
                                    selecting
                                        ? Column(
                                            children: [
                                              if (j > 0)
                                                const Divider(
                                                  height: 1,
                                                  indent: 56,
                                                ),
                                              CheckboxListTile(
                                                title: Text(
                                                  recordHeading(dayItems[j]),
                                                  style: K.title,
                                                ),
                                                subtitle: Text(
                                                  [
                                                        recordRoute(
                                                          dayItems[j],
                                                          accountNames,
                                                        ),
                                                        if (dayItems[j].title
                                                            .trim()
                                                            .isNotEmpty)
                                                          '"${dayItems[j].title.trim()}"',
                                                      ]
                                                      .where(
                                                        (s) => s.isNotEmpty,
                                                      )
                                                      .join(' · '),
                                                  style: K.small.copyWith(
                                                    color: K.muted,
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                                secondary: Text(
                                                  app.showBalance
                                                      ? signedAmount(
                                                          dayItems[j],
                                                        )
                                                      : K.masked,
                                                  style: K.bodyStrong.copyWith(
                                                    color: app.showBalance
                                                        ? recordAmountColor(
                                                            dayItems[j],
                                                          )
                                                        : K.muted,
                                                    fontFeatures: figures,
                                                  ),
                                                ),
                                                controlAffinity:
                                                    ListTileControlAffinity
                                                        .leading,
                                                value: selected.contains(
                                                  dayItems[j].id,
                                                ),
                                                onChanged: (checked) =>
                                                    setState(() {
                                                      if (checked == true) {
                                                        selected.add(
                                                          dayItems[j].id,
                                                        );
                                                      } else {
                                                        selected.remove(
                                                          dayItems[j].id,
                                                        );
                                                      }
                                                    }),
                                              ),
                                            ],
                                          )
                                        : TxRow(
                                            dayItems[j],
                                            showDivider:
                                                j < dayItems.length - 1,
                                            balanceAfter:
                                                balances[dayItems[j].id],
                                            balanceLabel: balanceLabel,
                                            showDate: false,
                                          ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 24, 20, 96),
              child: Align(alignment: Alignment.topLeft, child: DemoFooter()),
            ),
          ),
        ],
      ),
    );
  }

  static String _dayHeader(DateTime day, DateTime today) {
    if (day == today) return 'Today · ${dayMonth(day)}';
    if (day == today.subtract(const Duration(days: 1))) {
      return 'Yesterday · ${dayMonth(day)}';
    }
    return day.year == today.year ? dayMonth(day) : fullDate(day);
  }

  static String _periodName(AccountRecordRange p) => switch (p) {
    AccountRecordRange.all => 'All time',
    AccountRecordRange.week => 'Last 7 days',
    AccountRecordRange.month => 'Last 30 days',
    AccountRecordRange.quarter => 'Last 12 weeks',
    AccountRecordRange.halfYear => 'Last 6 months',
    AccountRecordRange.year => 'Last 1 year',
  };

  Future<void> _pickPeriod(AccountRecordRange? p, DateTime today) async {
    if (p != null) {
      setState(
        () => range = p == AccountRecordRange.all
            ? null
            : DateTimeRange(start: p.startDate(today), end: today),
      );
      return;
    }
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      initialDateRange: range,
    );
    if (r != null && mounted) setState(() => range = r);
  }

  Future<void> _categorize(List<LedgerTransaction> records) async {
    final app = ref.read(bookControllerProvider);
    final kinds = {for (final t in records) t.kind};
    final v = await pickCategory(
      context,
      kind: kinds.length == 1 ? kinds.first : TransactionKind.expense,
      history: app.transactions,
    );
    if (v == null || !mounted) return;
    for (final t in records) {
      app.revise(t, t.revised(category: v));
    }
    setState(() {
      selected.clear();
      selecting = false;
    });
  }
}

/// One row of compact kind filters that scrolls sideways when it runs out of
/// room. Each pill is 32px tall inside a 44px touch target.
