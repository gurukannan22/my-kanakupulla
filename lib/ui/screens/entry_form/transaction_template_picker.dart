import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/icon_square.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../plan_editor/plan_editor.dart';

/// Saved expense templates, with the ones used most first.
List<PlannerItem> expenseTemplates(AppController app) {
  final used = <String, int>{};
  for (final t in app.transactions) {
    final key = t.title.trim().toLowerCase();
    used[key] = (used[key] ?? 0) + 1;
  }
  int times(PlannerItem item) => used[item.title.trim().toLowerCase()] ?? 0;
  return app.items
      .where((item) => item.type == PlanType.template && item.amount > 0)
      .toList()
    ..sort((a, b) {
      final byUse = times(b).compareTo(times(a));
      return byUse != 0
          ? byUse
          : a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });
}

Future<PlannerItem?> chooseTransactionTemplate(
  BuildContext context,
  WidgetRef ref,
) {
  final app = ref.read(bookControllerProvider);
  final templates = expenseTemplates(app);
  final accounts = {for (final a in app.activeAccounts) a.id: a.name};
  void create(BuildContext sheet) {
    final nav = Navigator.of(sheet)..pop();
    pushPage(nav.context, const PlanEditor(PlanType.template));
  }

  return showModalBottomSheet<PlannerItem>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(K.s2, 0, K.s2, K.s5),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(K.s4, 0, K.s2, K.s2),
            child: Row(
              children: [
                Expanded(child: Text('Use a template', style: K.h2)),
                if (templates.isNotEmpty)
                  TextButton.icon(
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('New'),
                    onPressed: () => create(sheet),
                  ),
              ],
            ),
          ),
          if (templates.isEmpty)
            EmptyState(
              icon: Icons.bookmark_outline_rounded,
              title: 'No templates yet',
              message:
                  'Save rent, tea or your bus fare once, then add it '
                  'in one tap.',
              actionLabel: 'Create template',
              onAction: () => create(sheet),
            ),
          for (final template in templates)
            ListTile(
              leading: IconSquare(
                categoryIcon(template.note),
                tone: categoryTone(template.note),
                size: 40,
              ),
              title: Text(
                template.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                [
                  if (template.note.trim().isNotEmpty) template.note.trim(),
                  ?accounts[template.account],
                ].join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: MoneyLabel(money(template.amount), style: K.amount),
              onTap: () => Navigator.pop(sheet, template),
            ),
        ],
      ),
    ),
  );
}
