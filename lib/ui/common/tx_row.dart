import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/ledger.dart';
import '../screens/record_editor/transaction_details.dart';
import '../theme.dart';
import 'account_identity.dart';
import 'book_scope.dart';
import 'ledger_icons.dart';
import 'money_label.dart';
import 'record_label_chip.dart';
import 'record_presentation.dart';
import 'press_scale.dart';

/// A record row: category circle, heading, account and date, note and
/// labels on the left; the signed amount and the balance after it on the
/// right, sharing one right edge.
class TxRow extends ConsumerWidget {
  const TxRow(
    this.t, {
    super.key,
    this.showDivider = true,
    this.balanceAfter,
    this.balanceLabel = 'Bal',
    this.showDate = true,
  });
  final LedgerTransaction t;
  final bool showDivider;

  /// Balance after this record: the filtered account's, or every bank
  /// account's together on the unfiltered list.
  final int? balanceAfter;

  /// Prefix for [balanceAfter], such as 'Bal' or 'Bank bal'.
  final String balanceLabel;

  /// Off where the list already groups records under their date.
  final bool showDate;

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
    final caption = [
      if (route.isNotEmpty) route,
      if (showDate) dayMonth(t.date.toLocal()),
    ].join(' · ');
    final note = t.title.trim();
    final repeats = {
      heading.trim().toLowerCase(),
      kindLabel(t.kind).toLowerCase(),
      t.category.trim().toLowerCase(),
    };
    final showNote = note.isNotEmpty && !repeats.contains(note.toLowerCase());
    final tone = transfer ? K.blue : categoryTone(t.category);
    final icon = transfer ? Icons.swap_horiz_rounded : categoryIcon(t.category);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 330 * textScale;
    final secondary = K.small.copyWith(color: K.muted);

    final after = balanceAfter;
    final right = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stack
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        MoneyLabel(
          app.showBalance ? signedAmount(t) : K.masked,
          style: K.bodyStrong.copyWith(
            fontSize: 16,
            color: app.showBalance ? recordAmountColor(t) : K.muted,
            fontFeatures: _figures,
          ),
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
      child: PressInk(
        onTap: () => showTransactionDetails(context, t),
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(
            border: showDivider
                ? Border(bottom: BorderSide(color: K.divider))
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 40,
                height: 40,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: tone.bg,
                      child: Icon(icon, color: tone.fg, size: 20),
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
                      heading,
                      style: K.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (caption.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      AccountCaption(
                        accounts: accountsOnRecord(accounts.values, t),
                        caption: Text(
                          caption,
                          style: secondary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    if (showNote) ...[
                      const SizedBox(height: 2),
                      Text(
                        '"$note"',
                        style: secondary.copyWith(fontStyle: FontStyle.italic),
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
                          for (final label in t.labels) RecordLabelChip(label),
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
    );
  }
}
