part of 'home_screen.dart';

/// Drag to reorder Home sections and switch each one on or off.
class _CustomiseHomeSheet extends ConsumerWidget {
  const _CustomiseHomeSheet();

  static const _icons = <String, IconData>{
    'Accounts': Icons.account_balance_wallet_outlined,
    'Credit cards': Icons.credit_card_rounded,
    'Loans': Icons.request_quote_outlined,
    'Investments': Icons.trending_up_rounded,
    'Quick actions': Icons.apps_rounded,
    'Budgets': Icons.pie_chart_outline_rounded,
    'Goals': Icons.flag_outlined,
    'Spending breakdown': Icons.donut_large_rounded,
    'Recent transactions': Icons.receipt_long_outlined,
    'Net worth': Icons.show_chart_rounded,
    'Upcoming planned payments': Icons.event_note_outlined,
    'Monthly summary': Icons.bar_chart_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final order = orderedHomeSections(app.homeOrder);
    final customised =
        app.homeOrder.isNotEmpty ||
        homeSectionTitles.keys.any(app.hiddenSections.contains);

    void reorder(int from, int to) {
      final next = [...order];
      final key = next.removeAt(from);
      next.insert(to, key);
      HapticFeedback.selectionClick();
      app.setHomeOrder(next);
    }

    void reset() {
      for (final key in homeSectionTitles.keys) {
        app.setHidden(key, false);
      }
      app.setHomeOrder(const []);
    }

    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s3, K.s1),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Customise Home',
                    style: K.h2,
                    semanticsLabel: 'Customise Home',
                  ),
                ),
                if (customised)
                  TextButton(onPressed: reset, child: const Text('Reset')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s2),
            child: Text(
              'Drag to reorder. Switch off what you don’t need.',
              style: K.small.copyWith(color: K.muted),
            ),
          ),
          Flexible(
            child: ReorderableListView.builder(
              shrinkWrap: true,
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.symmetric(horizontal: K.s2),
              itemCount: order.length,
              onReorderStart: (_) => HapticFeedback.mediumImpact(),
              onReorderItem: reorder,
              proxyDecorator: (child, _, animation) => AnimatedBuilder(
                animation: animation,
                builder: (context, child) => Material(
                  color: K.surface,
                  elevation: 6 * animation.value,
                  shadowColor: Colors.black26,
                  borderRadius: BorderRadius.circular(K.rMd),
                  child: child,
                ),
                child: child,
              ),
              itemBuilder: (context, i) {
                final key = order[i];
                final on = !app.hiddenSections.contains(key);
                return SwitchListTile(
                  key: ValueKey(key),
                  contentPadding: const EdgeInsets.only(
                    left: K.s1,
                    right: K.s3,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(K.rMd),
                  ),
                  secondary: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ReorderableDragStartListener(
                        index: i,
                        child: Semantics(
                          label: 'Reorder ${homeSectionTitles[key]}',
                          child: Padding(
                            padding: const EdgeInsets.all(K.s2),
                            child: Icon(
                              Icons.drag_indicator_rounded,
                              color: K.faint,
                            ),
                          ),
                        ),
                      ),
                      IconSquare(
                        _icons[key] ?? Icons.dashboard_outlined,
                        tone: on ? K.blue : Tone(K.track, K.faint),
                        size: 34,
                      ),
                    ],
                  ),
                  title: Text(
                    homeSectionTitles[key]!,
                    style: K.bodyStrong.copyWith(color: on ? K.text : K.muted),
                  ),
                  value: on,
                  onChanged: (visible) => app.setHidden(key, !visible),
                );
              },
            ),
          ),
          const Divider(height: K.s4),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: K.s5),
            title: const Text('Warranty tip'),
            value: !app.hiddenSections.contains('Warranty promo'),
            onChanged: (visible) => app.setHidden('Warranty promo', !visible),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(K.s4, K.s2, K.s4, K.s4),
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ),
        ],
      ),
    );
  }
}
