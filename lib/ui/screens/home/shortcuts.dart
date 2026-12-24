part of 'home_screen.dart';

class _ShortcutsSection extends StatelessWidget {
  const _ShortcutsSection();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionHeader(
        homeSectionTitles['Quick actions']!,
        action: 'All features',
        onAction: () => pushPage(context, const FindScreen()),
      ),
      const _Shortcuts(),
    ],
  );
}

/// Eight features people would otherwise have to go looking for. Everything
/// else is one tap away under All features.
class _Shortcuts extends ConsumerWidget {
  const _Shortcuts();

  static const _features = [
    (AppFeature.budgets, 'Budgets'),
    (AppFeature.goals, 'Goals'),
    (AppFeature.trackers, 'Subscriptions'),
    (AppFeature.bills, 'Payments'),
    (AppFeature.debts, 'Debts'),
    (AppFeature.lists, 'Lists'),
    (AppFeature.statistics, 'Statistics'),
    (AppFeature.statementImport, 'Import'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          final columns = scale > 1.3 || box.maxWidth < 270 ? 2 : 4;
          return Wrap(
            children: [
              for (final (feature, label) in _features)
                SizedBox(
                  width: box.maxWidth / columns,
                  child: Semantics(
                    button: true,
                    child: PressInk(
                      borderRadius: BorderRadius.circular(K.rMd),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        feature.open(context, app);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: K.s2),
                        child: Column(
                          children: [
                            Badge(
                              isLabelVisible: feature.needsYou(app, today),
                              smallSize: 9,
                              backgroundColor: K.expense,
                              child: FeatureIcon(feature, size: 52),
                            ),
                            const SizedBox(height: 7),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                style: K.label.copyWith(
                                  color: K.text,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                feature.brief(app, today),
                                style: K.label.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
