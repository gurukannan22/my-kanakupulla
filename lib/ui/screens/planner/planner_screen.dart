import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/planner.dart';
import '../../common/add_action.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/header_block.dart';
import '../../common/notice.dart';
import '../../common/page_tint.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../explore/app_features.dart';
import '../plan_editor/plan_editor.dart';
import 'payment_shortfall.dart';
import 'plan_card.dart';
import 'plan_presentation.dart';

/// Planned payments, warranties, receipts, templates or rules. Loans are in
/// Debts, and statements and valuations are on the account they belong to.
class PlannerScreen extends ConsumerWidget implements TintedPage {
  const PlannerScreen(this.type, {super.key});
  final PlanType type;

  @override
  Color pageTint(BuildContext context) => featureFor(type).color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final items = savedPlans(app, type, app.workspace);
    final upcoming = items.where((i) => !isPlanClosed(app, i)).toList();
    final completed = items.where((i) => isPlanClosed(app, i)).toList();
    final estimates = upcoming.where((i) => i.payment.variableAmount).length;
    final total = upcoming.fold(0, (sum, i) => sum + i.amount);
    final addLabel = 'Add ${planItemNames[type]}';
    final bills = type == PlanType.bill;
    void add() => pushPage(context, PlanEditor(type));

    return SubPage(
      title: planLabels[type]!,
      hero: !bills || upcoming.isEmpty
          ? null
          : HeaderFigure(
              label: 'Next payments',
              figure: Text(
                app.showBalance ? planAmount(total) : K.masked,
                style: K.heroAmount,
              ),
              note: estimates == 0
                  ? '${upcoming.length} upcoming'
                  : 'Known and estimated amounts',
            ),
      add: AddAction(label: 'Add', tooltip: addLabel, onPressed: add),
      children: [
        if (bills && app.paymentShortfalls().isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: PressInk(
              borderRadius: BorderRadius.circular(K.rMd),
              onTap: () => pushPage(context, const ShortfallsScreen()),
              child: Notice(
                'Review upcoming shortfalls',
                tone: K.noticeWarn,
                icon: Icons.warning_amber_rounded,
              ),
            ),
          ),
        if (bills && estimates > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: Notice(
              '$estimates payment${estimates == 1 ? '' : 's'} to confirm the amount for',
              tone: K.noticeWarn,
              icon: Icons.edit_note_rounded,
            ),
          ),
        if (items.isEmpty)
          EmptyState(
            title: planEmpty[type]!.$1,
            message: planEmpty[type]!.$2,
            icon: planIcons[type]!,
            actionLabel: addLabel,
            onAction: add,
          )
        else if (bills) ...[
          SectionTitle(
            'Upcoming',
            note: upcoming.isEmpty ? null : '${upcoming.length} upcoming',
          ),
          if (upcoming.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
              child: Text('All scheduled payments completed', style: K.body),
            ),
          ...divided([for (final item in upcoming) PlanCard(item)]),
          if (completed.isNotEmpty) ...[
            const SizedBox(height: K.s3),
            SectionTitle('Completed', note: '${completed.length} closed'),
            ...divided([for (final item in completed) PlanCard(item)]),
          ],
        ] else ...[
          SectionTitle(
            type == PlanType.warranty ? 'Active' : 'Saved',
            note: '${items.length} saved',
          ),
          ...divided([for (final item in items) PlanCard(item)]),
        ],
      ],
    );
  }
}
