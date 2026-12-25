import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/flat_and_food.dart';
import '../../common/book_scope.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../reports/reports_screen.dart';

/// One calm, dismissible tip card on Home comparing this month's groceries
/// with dining out plus food delivery. Private book only.
class FoodHomeTip extends ConsumerWidget {
  const FoodHomeTip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final now = DateTime.now();
    final tip = homeFoodTip(
      transactions: app.transactions,
      today: now,
      showBalance: app.showBalance,
      together: app.together,
      waitingCaptures: app.capturesToReview.length,
      hiddenSections: app.hiddenSections,
    );
    if (tip == null) return const SizedBox.shrink();
    final key = foodTipHiddenKey(now);
    return Padding(
      padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
      child: KCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: PressInk(
          borderRadius: BorderRadius.circular(K.rSm),
          onTap: () => pushPage(context, const ReportsScreen()),
          child: Row(
            children: [
              IconSquare(
                Icons.delivery_dining_outlined,
                tone: K.peach,
                size: 36,
              ),
              const SizedBox(width: K.s3),
              Expanded(
                child: Text(
                  'Eating out ${money(tip.eatingOutPaise)} vs '
                  '${money(tip.groceriesPaise)} groceries this month.',
                  style: K.small.copyWith(color: K.text),
                ),
              ),
              IconButton(
                tooltip: 'Hide tip for this month',
                onPressed: () => app.setHidden(key, true),
                icon: Icon(Icons.close_rounded, size: 20, color: K.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
