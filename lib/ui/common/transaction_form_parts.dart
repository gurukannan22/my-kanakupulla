import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/ledger.dart';
import '../../domain/money.dart';
import '../theme.dart';
import 'account_identity.dart';
import 'account_tile_color.dart';
import 'control_animation.dart';
import 'icon_square.dart';
import 'k_badge.dart';
import 'k_card.dart';
import 'ledger_icons.dart';
import 'money_label.dart';
import 'picker_bottom_bar.dart';
import 'record_label_chip.dart';
import 'segmented.dart';
import 'sheet_select_field.dart';

String recordDateLabel(DateTime d) =>
    '${d.day} ${monthShort(d.month)} ${d.year}';

Color transactionHeaderColor(Color base) => Color.lerp(base, Colors.black, .2)!;

String recordStatusLabel(RecordStatus status) => switch (status) {
  RecordStatus.verified => 'Cleared',
  RecordStatus.provisional => 'Uncleared',
  RecordStatus.needsReview => 'Needs review',
};

Tone recordStatusTone(RecordStatus status) => switch (status) {
  RecordStatus.verified => K.badgeGreen,
  RecordStatus.provisional => Tone(K.soft, K.muted),
  RecordStatus.needsReview => K.badgeAmber,
};

IconData recordStatusIcon(RecordStatus status) => switch (status) {
  RecordStatus.verified => Icons.check_circle_outline_rounded,
  RecordStatus.provisional => Icons.schedule_rounded,
  RecordStatus.needsReview => Icons.priority_high_rounded,
};

Color kindAccentColor(TransactionKind kind) => switch (kind) {
  TransactionKind.income => K.income,
  TransactionKind.expense => K.expense,
  TransactionKind.transfer => K.transfer,
  TransactionKind.repayment => K.positive,
};

IconData kindDirectionIcon(TransactionKind kind) => switch (kind) {
  TransactionKind.income => Icons.south_west_rounded,
  TransactionKind.expense => Icons.north_east_rounded,
  TransactionKind.transfer => Icons.swap_horiz_rounded,
  TransactionKind.repayment => Icons.call_received_rounded,
};

class TransactionHeroCard extends StatelessWidget {
  const TransactionHeroCard({
    super.key,
    required this.kind,
    required this.category,
    required this.heading,
    required this.accounts,
    required this.route,
    required this.amountText,
    required this.amountColor,
    required this.status,
    this.isAdjustment = false,
    this.isShared = false,
    this.foreignDisplay,
    this.onAmountTap,
  });

  final TransactionKind kind;
  final String category;
  final String heading;
  final Iterable<LedgerAccount> accounts;
  final String route;
  final String amountText;
  final Color amountColor;
  final RecordStatus status;
  final bool isAdjustment;
  final bool isShared;
  final String? foreignDisplay;
  final VoidCallback? onAmountTap;

  @override
  Widget build(BuildContext context) {
    final transfer = kind == TransactionKind.transfer || isAdjustment;
    final tone = transfer ? K.blue : categoryTone(category);
    final icon = isAdjustment
        ? Icons.tune_rounded
        : transfer
        ? Icons.swap_horiz_rounded
        : categoryIcon(category);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 340 * textScale;

    final amountBlock = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stack
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        MoneyLabel(
          amountText,
          style: K.h2.copyWith(
            color: amountColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (foreignDisplay != null) ...[
          const SizedBox(height: 2),
          Text(
            foreignDisplay!,
            style: K.small.copyWith(
              color: K.muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
        if (onAmountTap != null) ...[
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.calculate_outlined, size: 13, color: K.green),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'Edit amount',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: K.small.copyWith(
                    color: K.green,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );

    final interactiveAmount = onAmountTap == null
        ? amountBlock
        : InkWell(
            onTap: onAmountTap,
            borderRadius: BorderRadius.circular(K.rSm),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: amountBlock,
            ),
          );

    return KCard(
      borderColor: K.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconSquare(icon, tone: tone, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      heading,
                      style: K.h3,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (route.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      AccountCaption(
                        accounts: accounts,
                        caption: Text(
                          route,
                          style: K.small,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!stack) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 168),
                  child: interactiveAmount,
                ),
              ],
            ],
          ),
          if (stack) ...[const SizedBox(height: 10), interactiveAmount],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              KBadge(
                recordStatusLabel(status),
                tone: recordStatusTone(status),
                icon: recordStatusIcon(status),
              ),
              if (isShared)
                KBadge(
                  'Together',
                  tone: K.lilac,
                  icon: Icons.people_outline_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class TransactionKindStrip extends StatelessWidget {
  const TransactionKindStrip({
    super.key,
    required this.selected,
    this.allowTransfer = true,
    this.allowRepayment = false,
    this.onlyIncomeAndRepayment = false,
    this.onChanged,
  });

  final TransactionKind selected;
  final bool allowTransfer;
  final bool allowRepayment;
  final bool onlyIncomeAndRepayment;
  final ValueChanged<TransactionKind>? onChanged;

  @override
  Widget build(BuildContext context) {
    final kinds = onlyIncomeAndRepayment
        ? const [
            (TransactionKind.income, 'Income'),
            (TransactionKind.repayment, 'Repayment'),
          ]
        : [
            (TransactionKind.income, 'Income'),
            (TransactionKind.expense, 'Expense'),
            if (allowTransfer) (TransactionKind.transfer, 'Transfer'),
            if (allowRepayment || selected == TransactionKind.repayment)
              (TransactionKind.repayment, 'Repayment'),
          ];
    final interactive = onChanged != null;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: 'Record type',
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: K.soft,
          borderRadius: BorderRadius.circular(K.rSm),
          border: Border.all(color: K.border),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final showIcons = box.maxWidth >= 280;
            return Row(
              children: [
                for (final (kind, label) in kinds) ...[
                  Expanded(
                    child: Semantics(
                      button: interactive,
                      selected: kind == selected,
                      child: AnimatedContainer(
                        duration: reduced ? Duration.zero : kSnapDuration,
                        curve: kSnapCurve,
                        decoration: BoxDecoration(
                          color: kind == selected
                              ? kindAccentColor(kind)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(K.rSm),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          borderRadius: BorderRadius.circular(K.rSm),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: onChanged == null || kind == selected
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    onChanged!(kind);
                                  },
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 40),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 8,
                              ),
                              alignment: Alignment.center,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (showIcons) ...[
                                    Icon(
                                      kindDirectionIcon(kind),
                                      size: 14,
                                      color: kind == selected
                                          ? Colors.white
                                          : (interactive ? K.muted : K.faint),
                                    ),
                                    const SizedBox(width: 4),
                                  ],
                                  Flexible(
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: K.bodyStrong.copyWith(
                                        fontSize: 13,
                                        color: kind == selected
                                            ? Colors.white
                                            : (interactive ? K.text : K.muted),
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
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class TransactionPickerRow extends StatelessWidget {
  const TransactionPickerRow({
    super.key,
    required this.label,
    required this.value,
    this.onTap,
    this.account,
    this.leadingIcon,
    this.trailingIcon,
    this.trailingText,
    this.enabled = true,
    this.valueStyle,
  });

  final String label;
  final String value;
  final VoidCallback? onTap;
  final LedgerAccount? account;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final String? trailingText;
  final bool enabled;
  final TextStyle? valueStyle;

  @override
  Widget build(BuildContext context) {
    final effectiveStyle =
        valueStyle ??
        K.body.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: enabled ? K.text : K.muted,
        );
    final suffix =
        trailingIcon ??
        (onTap != null ? Icons.keyboard_arrow_down_rounded : null);
    final balanceStyle = K.small.copyWith(
      fontWeight: FontWeight.w600,
      color: enabled ? K.muted : K.faint,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.rSm),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            enabled: enabled,
            fillColor: enabled ? K.soft : K.canvas,
            suffixIcon: suffix == null
                ? null
                : Icon(suffix, size: 20, color: K.muted),
          ),
          child: switch (account) {
            final selected? when trailingText != null => LayoutBuilder(
              builder: (context, box) {
                final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                if (box.maxWidth < 220 || scale > 1.5) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AccountLabel(
                        selected,
                        label: value,
                        maxLines: 2,
                        style: effectiveStyle,
                      ),
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.only(left: 28),
                        child: MoneyLabel(trailingText!, style: balanceStyle),
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    AccountBadge(selected),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        value,
                        style: effectiveStyle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 0,
                      child: MoneyLabel(trailingText!, style: balanceStyle),
                    ),
                  ],
                );
              },
            ),
            final selected? => AccountLabel(
              selected,
              label: value,
              maxLines: 2,
              style: effectiveStyle,
            ),
            null => Row(
              children: [
                if (leadingIcon != null) ...[
                  Icon(
                    leadingIcon,
                    size: 17,
                    color: enabled ? K.muted : K.faint,
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(
                    value,
                    style: effectiveStyle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          },
        ),
      ),
    );
  }
}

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
      Text('Labels', style: K.label),
      const SizedBox(height: 8),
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
                label: Text(label, overflow: TextOverflow.ellipsis),
                tooltip: 'Add label $label',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  add(label);
                },
              ),
          OutlinedButton.icon(
            onPressed: onAdd,
            style: OutlinedButton.styleFrom(
              foregroundColor: K.text,
              backgroundColor: K.soft,
              side: BorderSide(color: K.border),
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(K.rLg),
              ),
            ),
            icon: Icon(Icons.add_rounded, size: 17, color: K.green),
            label: const Text('Add label'),
          ),
        ],
      ),
    ],
  );
}

class TransactionStatusField extends StatelessWidget {
  const TransactionStatusField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final RecordStatus value;
  final ValueChanged<RecordStatus> onChanged;

  Widget _item(RecordStatus status) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          color: recordStatusTone(status).fg,
          shape: BoxShape.circle,
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          recordStatusLabel(status),
          style: K.bodyStrong.copyWith(fontSize: 15),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => SheetSelectField<RecordStatus>(
    value: value,
    labelText: 'Status',
    searchable: false,
    options: [
      for (final status in const [
        RecordStatus.verified,
        RecordStatus.provisional,
        RecordStatus.needsReview,
      ])
        SheetSelectOption(
          value: status,
          label: recordStatusLabel(status),
          child: _item(status),
        ),
    ],
    onChanged: (next) {
      if (next != null) onChanged(next);
    },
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
    return KCard(
      borderColor: K.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TransactionPickerRow(
            label: 'Workspace',
            value: 'Shared with $partnerName',
            leadingIcon: Icons.people_outline_rounded,
            enabled: false,
          ),
          if (showSplitDetails) ...[
            const SizedBox(height: 14),
            if (onPaidByChanged != null) ...[
              Text('Paid by', style: K.label),
              const SizedBox(height: 6),
              Segmented<bool>(
                options: {true: 'You', false: partnerName},
                value: paidByMe,
                onChanged: onPaidByChanged!,
              ),
            ] else
              TransactionPickerRow(
                label: 'Paid by',
                value: paidByMe ? 'You' : partnerName,
                enabled: false,
              ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, box) {
                final splitRow = TransactionPickerRow(
                  label: 'Split',
                  value: '$myPercent / $partnerPercent',
                  enabled: false,
                );
                final shareRow = TransactionPickerRow(
                  label: 'Your share',
                  value: yourSharePaise == null ? '—' : money(yourSharePaise!),
                  enabled: false,
                );
                if (box.maxWidth < 300) {
                  return Column(
                    children: [splitRow, const SizedBox(height: 12), shareRow],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: splitRow),
                    const SizedBox(width: 12),
                    Expanded(child: shareRow),
                  ],
                );
              },
            ),
          ],
        ],
      ),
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
  });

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
    final sections = [
      _allSections,
      ...{for (final (_, a) in widget.choices) _groupOf(a)},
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
    final list = filtered.isEmpty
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
              KCard(
                padding: EdgeInsets.zero,
                borderColor: K.border,
                child: Column(
                  children: [
                    for (final (rowIndex, (i, a)) in filtered.indexed) ...[
                      if (rowIndex > 0) const Divider(height: 1),
                      Builder(
                        builder: (context) {
                          final bal = accountBalance(a, widget.transactions);
                          final balText = widget.showBalance
                              ? money(bal)
                              : K.masked;
                          final balStyle = K.bodyStrong.copyWith(
                            color: !widget.showBalance
                                ? K.muted
                                : (bal < 0 ? K.destructive : K.text),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          );
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            leading: AccountBadge(
                              a,
                              size: 36,
                              radius: 10,
                              cornerMarker: false,
                              color: accountTileColor(a, i),
                            ),
                            title: Text(a.name, style: K.bodyStrong),
                            subtitle: compact
                                ? MoneyLabel(balText, style: balStyle)
                                : null,
                            // Type marker and check sit in fixed columns at
                            // the right end, so they line up row to row.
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
                                          color: K.green,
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
                  ],
                ),
              ),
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
  return showDialog<({ForeignAmount? amount})>(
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
        );
      },
    ),
  );
}

Future<String?> showAddLabelDialog(
  BuildContext context, {
  List<String> existing = const [],
  List<String> suggestions = const [],
}) => showDialog<String>(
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
                  ActionChip(label: Text(s), onPressed: () => _done(s)),
              ],
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _done, child: const Text('Add')),
      ],
    );
  }
}
