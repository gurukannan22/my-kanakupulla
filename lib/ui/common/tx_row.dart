import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger.dart';
import '../screens/record_editor/transaction_details.dart';
import '../theme.dart';
import 'book_scope.dart';
import 'ledger_icons.dart';
import 'money_label.dart';
import 'record_label_chip.dart';
import 'record_presentation.dart';
import 'press_scale.dart';
import 'row_inset.dart';
import 'page_tint.dart';

/// A record row: category circle, name, account and category, and labels on
/// the left; the signed amount and the balance after it on the
/// right, sharing one right edge.
class TxRow extends ConsumerWidget {
  const TxRow(
    this.t, {
    super.key,
    this.balanceAfter,
    this.balanceLabel = 'Bal',
    this.showDate = true,
    this.showAccount = true,
    this.picked,
    this.onTap,
    this.onLongPress,
  });
  final LedgerTransaction t;

  /// Balance after this record: the filtered account's, or every bank
  /// account's together on the unfiltered list.
  final int? balanceAfter;

  /// Prefix for [balanceAfter], such as 'Bal' or 'Bank bal'.
  final String balanceLabel;

  /// Off where the list already groups records under their date.
  final bool showDate;

  /// Off on a page about one account. A transfer still names both.
  final bool showAccount;

  /// Whether it is ticked while the owner chooses records; null otherwise.
  final bool? picked;

  /// Opens the record's details when null.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  static const _figures = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final shared = t.visibility == Visibility.shared;
    final review = t.status == RecordStatus.needsReview;
    final transfer =
        t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null;
    final heading = recordHeading(t);
    final accounts = {
      for (final a in app.ledger.accountsFor(t.workspaceId))
        if (a.isFinancialAccount) a.id: a,
    };
    final route = recordRoute(t, accounts.map((id, a) => MapEntry(id, a.name)));
    final note = t.title.trim();
    final repeats = {
      heading.trim().toLowerCase(),
      kindLabel(t.kind).toLowerCase(),
      t.category.trim().toLowerCase(),
    };
    // What the owner wrote names the record; the category then goes below.
    final showNote = note.isNotEmpty && !repeats.contains(note.toLowerCase());
    final caption = [
      if (showDate) dayMonth(t.date.toLocal()),
      if (route.isNotEmpty && (showAccount || transfer)) route,
      if (showNote) heading,
    ].join(' · ');
    final tone = transfer ? K.blue : categoryTone(t.category);
    final icon = transfer ? Icons.swap_horiz_rounded : categoryIcon(t.category);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 330 * textScale;
    final secondary = K.small.copyWith(color: K.muted);

    final amountColor = app.showBalance ? recordAmountColor(t) : K.muted;
    final arrow = recordArrow(t);
    final after = balanceAfter;
    final right = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stack
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (arrow != null && app.showBalance) ...[
              Icon(arrow, size: 17, color: amountColor),
              const SizedBox(width: 2),
            ],
            Flexible(
              child: MoneyLabel(
                !app.showBalance
                    ? K.masked
                    : arrow == null
                    ? signedAmount(t)
                    : money(
                        recordSignedPaise(t) == 0
                            ? t.amountPaise
                            : recordSignedPaise(t).abs(),
                      ),
                semanticsLabel: app.showBalance ? signedAmount(t) : null,
                style: K.amount.copyWith(
                  color: amountColor,
                  fontFeatures: _figures,
                ),
              ),
            ),
          ],
        ),
        if (after != null && app.showBalance) ...[
          const SizedBox(height: 2),
          Text(
            '$balanceLabel ${money(after)}',
            style: secondary.copyWith(fontFeatures: _figures),
          ),
        ],
      ],
    );

    return RepaintBoundary(
      child: Semantics(
        checked: picked,
        child: PressInk(
          onTap: onTap ?? () => showTransactionDetails(context, t),
          onLongPress: onLongPress,
          child: Container(
            constraints: const BoxConstraints(minHeight: 66),
            padding: EdgeInsets.symmetric(
              horizontal: RowInset.of(context),
              vertical: 11,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                if (picked case final on?)
                  Padding(
                    padding: const EdgeInsets.only(right: K.s3),
                    child: Icon(
                      on
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_off_rounded,
                      color: on ? context.tintInk : K.muted,
                    ),
                  ),
                SizedBox(
                  width: 42,
                  height: 42,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: solidTone(tone),
                        child: Icon(icon, color: Colors.white, size: 22),
                      ),
                      if (t.status == RecordStatus.verified || review)
                        Positioned(
                          right: -2,
                          bottom: -2,
                          child: Tooltip(
                            message: review ? 'Needs review' : 'Confirmed',
                            child: Container(
                              decoration: BoxDecoration(
                                color: review ? K.badgeAmber.fg : K.positive,
                                shape: BoxShape.circle,
                                border: Border.all(color: K.surface, width: 2),
                              ),
                              padding: const EdgeInsets.all(1),
                              child: Icon(
                                review
                                    ? Icons.priority_high_rounded
                                    : Icons.check,
                                size: 10,
                                color: K.surface,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        showNote ? note : heading,
                        style: K.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (caption.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          caption,
                          style: secondary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (shared || t.labels.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (shared) const RecordLabelChip('Shared'),
                            for (final label in t.labels)
                              RecordLabelChip(label),
                          ],
                        ),
                      ],
                      if (stack) ...[const SizedBox(height: 6), right],
                    ],
                  ),
                ),
                if (!stack) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 150),
                    child: right,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
