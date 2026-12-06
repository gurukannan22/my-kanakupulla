import 'package:finance_app/ui/theme.dart';
import 'package:finance_app/ui/common/glass_press.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('press responds with a damped spring and honours Reduce Motion', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: GlassPress(
            onTap: () => taps++,
            child: const SizedBox(width: 96, height: 64, child: Text('Action')),
          ),
        ),
      ),
    );
    final button = find.byType(GlassPress);
    final transition = find.descendant(
      of: button,
      matching: find.byType(ScaleTransition),
    );
    double scale() => tester.widget<ScaleTransition>(transition).scale.value;
    final gesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(scale(), lessThan(1));
    expect(scale(), greaterThan(.975));
    await gesture.up();
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(scale(), closeTo(1, .001));

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    final reducedGesture = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 100));
    expect(scale(), 1);
    await reducedGesture.up();
    expect(taps, 2);
  });

  testWidgets(
    'mobile touch lists use spring overscroll except with Reduce Motion',
    (tester) async {
      final widget = MaterialApp(
        theme: buildTheme().copyWith(platform: TargetPlatform.android),
        scrollBehavior: const FinanceScrollBehavior(),
        home: const Scaffold(body: ListTile(title: Text('test'))),
      );
      await tester.pumpWidget(widget);
      final context = tester.element(find.byType(ListTile));
      expect(
        ScrollConfiguration.of(context).getScrollPhysics(context),
        isA<BouncingScrollPhysics>(),
      );
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      expect(
        ScrollConfiguration.of(context).getScrollPhysics(context),
        isA<ClampingScrollPhysics>(),
      );
    },
  );
}
