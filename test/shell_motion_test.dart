import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/goals/goals_screen.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> start(WidgetTester tester, {bool reduced = false}) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(390, 820);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduced);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(
    FinanceApp(controller: AppController(repo: DemoRepository())),
  );
  await tester.pumpAndSettle();
}

Animation<Offset> motion(WidgetTester tester) => tester
    .widget<SlideTransition>(find.byKey(const ValueKey('shell-tab-slide')))
    .position;

Future<void> choose(WidgetTester tester, String tab) async {
  await tester.tap(find.byTooltip('Open menu'));
  await tester.pumpAndSettle();
  final drawer = find.byType(Drawer);
  final row = find.descendant(of: drawer, matching: find.text(tab));
  await tester.scrollUntilVisible(
    row,
    180,
    scrollable: find.descendant(of: drawer, matching: find.byType(Scrollable)),
  );
  await tester.tap(row);
  await tester.pump();
}

void main() {
  testWidgets('shell mounts tabs on demand and keeps Activity search state', (
    tester,
  ) async {
    await start(tester);
    expect(find.byType(TransactionsScreen, skipOffstage: false), findsNothing);
    expect(find.byType(GoalsScreen, skipOffstage: false), findsNothing);
    await choose(tester, 'Records');
    expect(
      find.byType(TransactionsScreen, skipOffstage: false),
      findsOneWidget,
    );
    final first = motion(tester).value.dx;
    expect(first, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 55));
    expect(motion(tester).value.dx, allOf(greaterThan(0), lessThan(first)));
    await tester.pumpAndSettle();
    expect(motion(tester).value, Offset.zero);
    final search = find.widgetWithText(TextField, 'Search transactions');
    await tester.enterText(search, 'saved search');

    await choose(tester, 'Goals');
    await tester.pumpAndSettle();
    await choose(tester, 'Records'); // Navigate in the reverse direction.
    expect(motion(tester).value.dx, lessThan(0));
    await tester.pumpAndSettle();
    expect(find.text('saved search'), findsOneWidget);
    expect(motion(tester).value, Offset.zero);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TransactionsScreen), findsNothing);
    expect(find.widgetWithText(TabBar, 'Accounts'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion selects tabs without a slide', (tester) async {
    await start(tester, reduced: true);
    await choose(tester, 'Records');
    expect(motion(tester).value, Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byType(TransactionsScreen), findsOneWidget);
    await choose(tester, 'Goals');
    expect(motion(tester).value, Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byType(GoalsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
