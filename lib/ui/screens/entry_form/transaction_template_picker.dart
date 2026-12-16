import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../theme.dart';

Future<PlannerItem?> chooseTransactionTemplate(
  BuildContext context,
  WidgetRef ref,
) {
  final templates = ref
      .read(bookControllerProvider)
      .items
      .where((item) => item.type == PlanType.template && item.amount > 0)
      .toList();
  return showModalBottomSheet<PlannerItem>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        children: [
          ListTile(title: Text('Transaction templates', style: K.h2)),
          if (templates.isEmpty)
            const ListTile(
              subtitle: Text('Create a template in More → Expense templates.'),
            ),
          for (final template in templates)
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: Text(template.title),
              onTap: () => Navigator.pop(context, template),
            ),
        ],
      ),
    ),
  );
}
