import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/book_scope.dart';
import '../common/header_block.dart';
import '../common/page_tint.dart';
import '../common/push_page.dart';
import '../screens/import_review/import_review.dart';
import '../theme.dart';

/// One of the five tabs: a coloured row that stays at the top, with a title
/// or the account pills, and the tab's own scrolling [body].
class TabPage extends StatelessWidget {
  const TabPage({
    super.key,
    this.title,
    this.top,
    required this.body,
    this.alerts = true,
    this.action,
  }) : assert(title != null || top != null);
  final String? title;

  /// Takes the title's place.
  final Widget? top;
  final Widget body;

  /// A button before the alerts.
  final Widget? action;

  /// Off while the row holds actions of its own.
  final bool alerts;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Material(
      color: K.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: context.tint,
            child: SafeArea(
              bottom: false,
              child: OnHeader(
                child: SizedBox(
                  height: MediaQuery.textScalerOf(context)
                      .scale(56)
                      .clamp(60, 84),
                  child: Row(
                    children: [
                      Expanded(
                        child:
                            top ??
                            Padding(
                              padding: const EdgeInsets.only(left: K.s5),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  title!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: K.h1.copyWith(color: K.onTint),
                                ),
                              ),
                            ),
                      ),
                      ?action,
                      if (alerts) const _AlertsButton(),
                      const SizedBox(width: K.s1),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // A short list does not clip, and its header reaches above it.
          Expanded(child: ClipRect(child: body)),
        ],
      ),
    ),
  );
}

class _AlertsButton extends ConsumerWidget {
  const _AlertsButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(
      bookStateProvider.select((book) => book.controller.pendingReviewCount),
    );
    return IconButton(
      tooltip: pending > 0
          ? 'Notifications, $pending to review'
          : 'Notifications',
      color: K.onTint,
      onPressed: () => pushPage(context, const ImportReview(sms: true)),
      icon: Badge(
        isLabelVisible: pending > 0,
        smallSize: 9,
        backgroundColor: const Color(0xffffb199),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}
