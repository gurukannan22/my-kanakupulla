import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'segment_gap.dart';
import 'edit_row.dart';
import 'icon_square.dart';
import 'ledger_icons.dart' show outsideIcon;
import 'section_title.dart';
import 'page_tint.dart';
import '../../domain/ledger.dart';
import '../../domain/money.dart';
import '../theme.dart';
import 'account_identity.dart';
import 'account_tile_color.dart';
import 'control_animation.dart';
import 'money_label.dart';
import 'picker_bottom_bar.dart';
import 'record_label_chip.dart';
import 'segmented.dart';
import 'sheet_select_field.dart';
import 'dialog_actions.dart';

String recordDateLabel(DateTime d) =>
    '${d.day} ${monthShort(d.month)} ${d.year}';

String recordStatusLabel(RecordStatus status) => switch (status) {
  RecordStatus.verified => 'Cleared',
  RecordStatus.provisional => 'Uncleared',
  RecordStatus.needsReview => 'Needs review',
};

class TransactionLabelsField extends StatelessWidget {
  const TransactionLabelsField({
    super.key,
    required this.labels,
    required this.onRemove,
    required this.onAdd,
    this.suggestions = const [],
    this.onSuggestion,
  });

  final List<String> labels;

  /// Usual labels that can be added with one tap.
  final List<String> suggestions;
  final ValueChanged<String>? onSuggestion;
  final ValueChanged<String> onRemove;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const SectionTitle('Labels'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final label in labels)
            RecordLabelChip(label, onDeleted: () => onRemove(label)),
          if (onSuggestion case final add?)
            for (final label in suggestions)
              ActionChip(
                avatar: Icon(
                  labelIcon(label),
                  size: 16,
                  color: labelTone(label).fg,
                ),
                label: Text(label, overflow: TextOverflow.ellipsis),
                tooltip: 'Add label $label',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  add(label);
                },
              ),
          ActionChip(
            avatar: Icon(Icons.add_rounded, size: 18, color: context.tintInk),
            label: const Text('Add label'),
            onPressed: onAdd,
          ),
        ],
      ),
    ],
  );
}

class TransactionTogetherCard extends StatelessWidget {
  const TransactionTogetherCard({
    super.key,
    required this.partnerName,
    required this.showSplitDetails,
    required this.paidByMe,
    this.onPaidByChanged,
    this.shareBps = 5000,
    this.yourSharePaise,
  });

  final String partnerName;
  final bool showSplitDetails;
  final bool paidByMe;
  final ValueChanged<bool>? onPaidByChanged;
  final int shareBps;
  final int? yourSharePaise;

  @override
  Widget build(BuildContext context) {
    final myPercent = (shareBps / 100).round();
    final partnerPercent = 100 - myPercent;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: divided([
        EditRow('Shared with', partnerName),
        if (showSplitDetails) ...[
          if (onPaidByChanged != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: K.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: K.s2,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
                    child: Text('Paid by', style: K.body),
                  ),
                  Segmented<bool>(
                    options: {true: 'You', false: partnerName},
                    value: paidByMe,
                    onChanged: onPaidByChanged!,
                  ),
                ],
              ),
            )
          else
            EditRow('Paid by', paidByMe ? 'You' : partnerName),
          EditRow('Split', '$myPercent / $partnerPercent'),
          EditRow(
            'Your share',
            yourSharePaise == null ? '—' : money(yourSharePaise!),
          ),
        ],
      ]),
    );
  }
}

Future<String?> showTransactionAccountSheet(
  BuildContext context, {
  required List<LedgerAccount> accounts,
  required String title,
  List<LedgerTransaction> transactions = const [],
  bool showBalance = true,
  String? selectedId,
  String? excludeId,
  bool outside = false,
}) {
  final choices = [
    for (final (i, a) in accounts.indexed)
      if (a.id != excludeId) (i, a),
  ];
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    sheetAnimationStyle: sheetStyleOf(context),
    builder: (context) => _TransactionAccountSheet(
      title: title,
      choices: choices,
      transactions: transactions,
      showBalance: showBalance,
      selectedId: selectedId,
      outside: outside && excludeId != outsideAccountId,
    ),
  );
}

class _TransactionAccountSheet extends StatefulWidget {
  const _TransactionAccountSheet({
    required this.title,
    required this.choices,
    required this.transactions,
    required this.showBalance,
    required this.selectedId,
    required this.outside,
  });

  /// Offers [outsideAccountId] after the owner's accounts.
  final bool outside;
  final String title;
  final List<(int, LedgerAccount)> choices;
  final List<LedgerTransaction> transactions;
  final bool showBalance;
  final String? selectedId;

  @override
  State<_TransactionAccountSheet> createState() =>
      _TransactionAccountSheetState();
}

class _TransactionAccountSheetState extends State<_TransactionAccountSheet> {
  static const _allSections = 'All';
  String _query = '';
  String _section = _allSections;

  static String _groupOf(LedgerAccount a) {
    if (a.kind == AccountKind.liability && a.icon == 'card') return 'Cards';
    if (a.loanType != null) return 'Loans';
    if (a.isInvestmentAccount) return 'Investments';
    return 'Bank & cash';
  }

  static bool _matchesQuery(LedgerAccount a, String q) {
    if (q.isEmpty) return true;
    return a.name.toLowerCase().contains(q) ||
        (a.bankDetails?.bankName?.toLowerCase().contains(q) ?? false) ||
        (a.cardDetails?.providerBank?.toLowerCase().contains(q) ?? false) ||
        (a.cardDetails?.coBrand?.toLowerCase().contains(q) ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.textScalerOf(context).scale(16) / 16 > 1.4;
    final hasSearch = widget.choices.length >= 6;
    const groups = ['Bank & cash', 'Cards', 'Investments', 'Loans'];
    final sections = [
      _allSections,
      for (final group in groups)
        if (widget.choices.any((c) => _groupOf(c.$2) == group)) group,
    ];
    final hasChips = hasSearch && sections.length > 2;
    final chosen = sections.contains(_section) ? _section : _allSections;
    final q = _query.trim().toLowerCase();
    final filtered = [
      for (final entry in widget.choices)
        if ((!hasChips ||
                chosen == _allSections ||
                _groupOf(entry.$2) == chosen) &&
            _matchesQuery(entry.$2, q))
          entry,
    ];
    final ordered = [
      for (final group in groups)
        for (final entry in filtered)
          if (_groupOf(entry.$2) == group) entry,
    ];
    final outside =
        widget.outside && chosen == _allSections && 'outside'.contains(q);
    final list = filtered.isEmpty && !outside
        ? Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(K.s5, K.s4, K.s5, K.s6),
              child: Text(
                'No matching accounts.',
                style: K.body,
                textAlign: TextAlign.center,
              ),
            ),
          )
        : ListView(
            shrinkWrap: !hasSearch,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(16, 0, 16, hasSearch ? 12 : 18),
            children: [
              for (final (rowIndex, (i, a)) in ordered.indexed) ...[
                if (hasSearch &&
                    sections.length > 2 &&
                    (rowIndex == 0 ||
                        _groupOf(ordered[rowIndex - 1].$2) != _groupOf(a)))
                  SectionTitle(_groupOf(a)),
                Builder(
                  builder: (context) {
                    final bal = accountBalance(
                      a,
                      recordsToday(widget.transactions),
                    );
                    final balText = widget.showBalance ? money(bal) : K.masked;
                    final balStyle = K.title.copyWith(
                      color: widget.showBalance ? K.text : K.muted,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    );
                    return ListTile(
                      selected: a.id == widget.selectedId,
                      leading: AccountBadge(
                        a,
                        size: 40,
                        radius: K.s3,
                        cornerMarker: false,
                        color: accountTileColor(a, i),
                      ),
                      title: Text(a.name),
                      subtitle: compact
                          ? MoneyLabel(balText, style: balStyle)
                          : null,
                      // Type marker and check sit in fixed columns at the
                      // right end, so they line up row to row.
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!compact) ...[
                            MoneyLabel(balText, style: balStyle),
                            const SizedBox(width: K.s3),
                          ],
                          SizedBox.square(
                            dimension: 22,
                            child: accountShowsLogo(a)
                                ? TypeMarker.forAccount(a)
                                : null,
                          ),
                          const SizedBox(width: K.s2),
                          SizedBox.square(
                            dimension: 20,
                            child: a.id == widget.selectedId
                                ? Icon(
                                    Icons.check_rounded,
                                    color: context.tintInk,
                                    size: 20,
                                  )
                                : null,
                          ),
                        ],
                      ),
                      onTap: () => Navigator.pop(context, a.id),
                    );
                  },
                ),
              ],
              if (outside) ...[
                if (hasSearch && sections.length > 2)
                  const SectionTitle('Not your accounts'),
                ListTile(
                  selected: widget.selectedId == outsideAccountId,
                  leading: const IconSquare(
                    outsideIcon,
                    size: 40,
                    radius: K.s3,
                  ),
                  title: const Text('Outside'),
                  subtitle: const Text(
                    'Paid in the past or by someone else. No account balance '
                    'changes.',
                  ),
                  trailing: widget.selectedId == outsideAccountId
                      ? Icon(
                          Icons.check_rounded,
                          color: context.tintInk,
                          size: 20,
                        )
                      : null,
                  onTap: () => Navigator.pop(context, outsideAccountId),
                ),
              ],
            ],
          );
    return PickerSheetScaffold(
      heightFactor: hasSearch ? 0.85 : 0.78,
      expand: hasSearch,
      title: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Text(widget.title, style: K.h2),
      ),
      body: list,
      bottomDock: hasSearch
          ? PickerBottomDock(
              chips: hasChips
                  ? PickerCategoryChips(
                      key: const ValueKey('transaction-account-sections'),
                      sections: sections,
                      selected: chosen,
                      onSelected: (value) => setState(() => _section = value),
                    )
                  : null,
              searchField: PickerSearchField(
                key: const ValueKey('transaction-account-search'),
                hintText: 'Search accounts',
                onChanged: (v) => setState(() => _query = v),
              ),
            )
          : null,
    );
  }
}

Future<({ForeignAmount? amount})?> showCurrencyPickerDialog(
  BuildContext context, {
  ForeignAmount? initial,
}) {
  var code = initial?.currency.code ?? 'INR';
  var amount = initial?.display.split(' ').last ?? '';
  final form = GlobalKey<FormState>();
  return showSnappyDialog<({ForeignAmount? amount})>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final currency = ForeignCurrency.values
            .where((item) => item.code == code)
            .firstOrNull;
        return AlertDialog(
          title: const Text('Transaction currency'),
          scrollable: true,
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SheetSelectField<String>(
                  value: code,
                  labelText: 'Currency',
                  searchable: false,
                  options: [
                    const SheetSelectOption(value: 'INR', label: 'INR'),
                    for (final item in ForeignCurrency.values)
                      SheetSelectOption(value: item.code, label: item.code),
                  ],
                  onChanged: (value) {
                    if (value == null || value == code) return;
                    setDialogState(() {
                      code = value;
                      amount = initial?.currency.code == code
                          ? initial!.display.split(' ').last
                          : '';
                    });
                  },
                ),
                if (currency != null) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    key: ValueKey(currency),
                    initialValue: amount,
                    decoration: InputDecoration(
                      labelText: 'Original amount (${currency.code})',
                      helperText: 'Use the calculator for the INR amount charged or received.',
                      helperMaxLines: 3,
                    ),
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: currency.digits != 0,
                    ),
                    onChanged: (value) => amount = value,
                    validator: (value) =>
                        ForeignAmount.parse(currency, value ?? '') == null
                        ? 'Enter a valid amount'
                        : null,
                  ),
                ],
              ],
            ),
          ),
          actions: [
            DialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!form.currentState!.validate()) return;
                    Navigator.pop(context, (
                      amount: currency == null
                          ? null
                          : ForeignAmount.parse(currency, amount),
                    ));
                  },
                  child: const Text('Apply currency'),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

Future<String?> showAddLabelDialog(
  BuildContext context, {
  List<String> existing = const [],
  List<String> suggestions = const [],
}) => showSnappyDialog<String>(
  context: context,
  builder: (_) => _AddLabelDialog(existing: existing, suggestions: suggestions),
);

class _AddLabelDialog extends StatefulWidget {
  const _AddLabelDialog({required this.existing, required this.suggestions});

  final List<String> existing;
  final List<String> suggestions;

  @override
  State<_AddLabelDialog> createState() => _AddLabelDialogState();
}

class _AddLabelDialogState extends State<_AddLabelDialog> {
  late final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done([String? value]) {
    final label = (value ?? _controller.text).trim();
    if (label.isNotEmpty) Navigator.pop(context, label);
  }

  @override
  Widget build(BuildContext context) {
    final lower = {for (final e in widget.existing) e.toLowerCase()};
    final available = [
      for (final s in widget.suggestions)
        if (!lower.contains(s.toLowerCase())) s,
    ];
    return AlertDialog(
      scrollable: true,
      title: const Text('Add label'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            autofocus: available.isEmpty,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Label'),
            onSubmitted: (_) => _done(),
          ),
          if (available.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in available.take(20))
                  ActionChip(
                    avatar: Icon(
                      labelIcon(s),
                      size: 16,
                      color: labelTone(s).fg,
                    ),
                    label: Text(s),
                    onPressed: () => _done(s),
                  ),
              ],
            ),
          ],
        ],
      ),
      actions: [
        DialogActions(
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: _done, child: const Text('Add')),
          ],
        ),
      ],
    );
  }
}
