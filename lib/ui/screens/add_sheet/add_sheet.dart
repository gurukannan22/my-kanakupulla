import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/quick_fill.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/ledger_icons.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../add_account/add_account_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../entry_form/entry_form_screen.dart';
import '../entry_form/transaction_template_picker.dart';
import '../budget_editor/budget_editor.dart';
import '../debts/debts_screen.dart';
import '../explore/app_features.dart';
import '../explore/feature_tile.dart';
import '../import_review/import_review.dart';
import '../lists/lists_screen.dart';
import '../plan_editor/plan_editor.dart';
import '../trackers/tracker_picker.dart';
import '../../common/page_tint.dart';

/// Everything that can be added, from one button: a record, a usual expense,
/// or something new to plan and keep. [planFirst] leads with the new things.
/// [sharedNearby] says where it is saved, as the Together tab adds on its page.
Future<void> showAddSheet(
  BuildContext context, {
  bool planFirst = false,
  bool sharedNearby = false,
  String? accountId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  sheetAnimationStyle: sheetStyleOf(context),
  builder: (_) => _AddSheet(
    planFirst: planFirst,
    sharedNearby: sharedNearby,
    accountId: accountId,
  ),
);

class _AddSheet extends ConsumerWidget {
  const _AddSheet({
    required this.planFirst,
    required this.sharedNearby,
    this.accountId,
  });
  final bool planFirst, sharedNearby;

  /// The account on screen, which a new record starts with.
  final String? accountId;

  void _then(BuildContext context, Future<void> Function(BuildContext) open) {
    HapticFeedback.selectionClick();
    final nav = Navigator.of(context);
    nav.pop();
    open(nav.context);
  }

  void _open(BuildContext context, EntryKind entry) {
    HapticFeedback.selectionClick();
    final nav = Navigator.of(context);
    nav.pop();
    openEntryForm(nav.context, entry, accountId: accountId);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final again = _addAgain(app);
    Widget button(EntryKind entry, String label, IconData icon, Color color) =>
        _RecordButton(
          label: label,
          icon: icon,
          color: color,
          onTap: () => _open(context, entry),
        );
    Widget kind(EntryKind entry, TransactionKind kind) =>
        button(entry, kindLabel(kind), kindIcon(kind), kindFill(kind));
    final record = [
      if (again.isNotEmpty) ...[
        Text('Add again', style: K.title),
        const SizedBox(height: K.s1),
        Wrap(
          spacing: K.s2,
          children: [
            for (final item in again)
              ActionChip(
                avatar: Icon(categoryIcon(item.note), size: 18, color: K.text),
                label: Text(
                  '${item.title} ${money(item.amount)}',
                  overflow: TextOverflow.ellipsis,
                ),
                backgroundColor: K.soft,
                side: BorderSide.none,
                shape: const StadiumBorder(),
                tooltip: 'Add ${item.title} again',
                onPressed: () => _then(
                  context,
                  (context) => openTransactionComposer(context, template: item),
                ),
              ),
          ],
        ),
        const SizedBox(height: K.s5),
      ],
      Text('Add record', style: K.h3),
      if (app.together) ...[
        const SizedBox(height: 4),
        Text('Together', style: K.label),
      ] else if (sharedNearby) ...[
        const SizedBox(height: 4),
        Text(
          'Saved in your private book. Add shared items on the Together page.',
          style: K.label,
        ),
      ],
      const SizedBox(height: K.s4),
      _RecordButtons(
        more: [
          if (!app.together) ...[
            kind(EntryKind.transfer, TransactionKind.transfer),
            kind(EntryKind.repayment, TransactionKind.repayment),
          ],
          if (app.linked)
            button(
              EntryKind.shared,
              'Shared expense',
              Icons.people_rounded,
              PageTint.together,
            ),
        ],
        // Expense is used most, so it sits under the thumb.
        main: [
          kind(EntryKind.income, TransactionKind.income),
          kind(EntryKind.expense, TransactionKind.expense),
        ],
      ),
    ];
    Future<void> Function(BuildContext) to(Widget page) =>
        (context) => pushPage<void>(context, page);
    final fresh = [
      Text('Add something new', style: K.h3),
      const SizedBox(height: K.s3),
      _AddGrid([
        for (final (feature, label, open) in [
          (AppFeature.accounts, 'Account', openAddAccount),
          (AppFeature.budgets, 'Budget', to(const BudgetEditor())),
          (AppFeature.goals, 'Goal', openAddGoal),
          (
            AppFeature.bills,
            'Planned payment',
            to(const PlanEditor(PlanType.bill)),
          ),
          (AppFeature.trackers, 'Subscription', to(const TrackerPicker())),
          (AppFeature.debts, 'Debt', to(const DebtsScreen(adding: true))),
          (
            AppFeature.debts,
            'Loan',
            (BuildContext context) =>
                openAddAccount(context, initialType: 'loan'),
          ),
          (AppFeature.lists, 'List', to(const ListsScreen(adding: true))),
          (
            AppFeature.warranties,
            'Warranty',
            to(const PlanEditor(PlanType.warranty)),
          ),
          (
            AppFeature.receipts,
            'Receipt',
            to(const PlanEditor(PlanType.receipt)),
          ),
          (AppFeature.statementImport, 'Statement', to(const ImportReview())),
          (
            AppFeature.templates,
            'Template',
            to(const PlanEditor(PlanType.template)),
          ),
        ])
          _AddTile(
            label: label,
            icon: FeatureIcon(
              feature,
              size: 48,
              icon: label == 'Loan' ? Icons.request_quote_outlined : null,
            ),
            onTap: () => _then(context, open),
          ),
      ]),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        // Opens at its end: what is added most sits nearest the thumb.
        reverse: true,
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...planFirst ? record : fresh,
            const SizedBox(height: K.s6),
            ...planFirst ? fresh : record,
          ],
        ),
      ),
    );
  }

  /// Saved templates first, then expenses the owner keeps adding.
  static List<PlannerItem> _addAgain(AppController app) {
    final saved = expenseTemplates(app).take(4).toList();
    return [
      ...saved,
      for (final usual in usualExpenses(
        app.transactions,
        now: DateTime.now(),
        accounts: {for (final a in app.activeAccounts) a.id},
        skipTitles: {for (final item in app.items) item.title},
        limit: 4 - saved.length,
      ))
        PlannerItem(
          id: 'usual-${usual.title}',
          workspace: app.workspace,
          type: PlanType.template,
          title: usual.title,
          amount: usual.amountPaise,
          note: usual.category,
          account: usual.accountId,
        ),
    ];
  }
}

/// The types of record as big coloured buttons. [main] is the last row, the
/// nearest to the thumb, with [more] above it.
class _RecordButtons extends StatelessWidget {
  const _RecordButtons({required this.more, required this.main});
  final List<Widget> more, main;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final across = large ? 2 : 3;
    final rows = [
      for (var i = 0; i < more.length; i += across)
        more.skip(i).take(across).toList(),
      main,
    ];
    return Column(
      children: [
        for (final (i, items) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: K.s2),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) const SizedBox(width: K.s2),
                  Expanded(child: item),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: Material(
      color: color,
      borderRadius: BorderRadius.circular(K.rSm),
      clipBehavior: Clip.antiAlias,
      child: PressInk(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: K.s2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: K.onTint, size: 24),
              const SizedBox(height: K.s1),
              Text(
                label,
                textAlign: TextAlign.center,
                style: K.bodyStrong.copyWith(color: K.onTint),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Four across, or two with large text or on a narrow phone.
class _AddGrid extends StatelessWidget {
  const _AddGrid(this.tiles);
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final columns = scale > 1.3 || box.maxWidth < 270 ? 2 : 4;
      final width = box.maxWidth / columns;
      return Wrap(
        runSpacing: K.s2,
        children: [
          for (final tile in tiles) SizedBox(width: width, child: tile),
        ],
      );
    },
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rMd),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: K.s2),
        child: Column(
          children: [
            icon,
            const SizedBox(height: 7),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: K.label.copyWith(
                color: K.text,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
