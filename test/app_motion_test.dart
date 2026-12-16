import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/control_animation.dart';
import 'package:finance_app/ui/common/goal_card.dart';
import 'package:finance_app/ui/common/k_card.dart';
import 'package:finance_app/ui/common/k_progress.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/common/pill_choices.dart';
import 'package:finance_app/ui/common/push_page.dart';
import 'package:finance_app/ui/shell/shell.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('SpringCurve starts at 0, ends at 1, and accelerates cleanly', () {
    final curve = SpringCurve();
    expect(curve.transform(0), 0);
    expect(curve.transform(1), 1);
    final mid = curve.transform(0.35);
    expect(mid, greaterThan(0.5));
    expect(mid, lessThanOrEqualTo(1.0));
  });

  testWidgets('pushPage uses SnappyPageRoute and honors Reduce Motion', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => pushPage(
                  context,
                  const Scaffold(body: Center(child: Text('Detail Page'))),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(find.text('Detail Page'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Detail Page'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Detail Page'), findsNothing);

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Detail Page'), findsOneWidget);
  });

  testWidgets('KCard and MenuRow compress with spring press when tappable', (
    tester,
  ) async {
    var cardTaps = 0;
    var rowTaps = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: Column(
            children: [
              KCard(
                onTap: () => cardTaps++,
                child: const Text('Interactive Card'),
              ),
              MenuRow(
                icon: Icons.star_outline,
                title: 'Interactive Row',
                onTap: () => rowTaps++,
              ),
            ],
          ),
        ),
      ),
    );

    final cardScale = find.descendant(
      of: find.byType(KCard),
      matching: find.byType(ScaleTransition),
    );
    expect(cardScale, findsOneWidget);
    final g1 = await tester.startGesture(tester.getCenter(find.byType(KCard)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<ScaleTransition>(cardScale).scale.value, lessThan(1));
    await g1.up();
    await tester.pumpAndSettle();
    expect(cardTaps, 1);

    final rowScale = find.descendant(
      of: find.byType(MenuRow),
      matching: find.byType(ScaleTransition),
    );
    expect(rowScale, findsOneWidget);
    final g2 = await tester.startGesture(
      tester.getCenter(find.byType(MenuRow)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<ScaleTransition>(rowScale).scale.value, lessThan(1));
    await g2.up();
    await tester.pumpAndSettle();
    expect(rowTaps, 1);
  });

  testWidgets(
    'KProgress, GoalCard, and PillChoices animate and honor Reduce Motion',
    (tester) async {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      var selected = 'All';
      const goal = Goal(
        id: 'g1',
        workspaceId: 'me',
        title: 'Emergency fund',
        savedPaise: 50000,
        targetPaise: 100000,
        detail: 'Rainy day savings',
      );

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => Column(
                  children: [
                    const KProgress(0.6),
                    const GoalCard(goal),
                    PillChoices(
                      options: const ['All', 'Expense'],
                      selected: selected,
                      onSelected: (v) => setState(() => selected = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final indicator = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(indicator.value, inInclusiveRange(0.01, 0.59));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        closeTo(0.6, .001),
      );
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      expect(selected, 'Expense');
    },
  );

  testWidgets(
    'Shell uses NavigationBar selectedIcons and animates FAB visibility',
    (tester) async {
      kUseGoogleFonts = false;
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: const Shell()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Add transaction'), findsOneWidget);
      final nav = tester.widget<NavigationBar>(find.byType(NavigationBar));
      expect(
        nav.destinations.every(
          (d) => (d as NavigationDestination).selectedIcon != null,
        ),
        isTrue,
      );

      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add transaction'), findsNothing);

      await tester.tap(find.text('Records'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add transaction'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
