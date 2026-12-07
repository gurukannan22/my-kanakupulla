import 'package:finance_app/ui/common/screenshot_gesture_guard.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('three touches cancel the drag and one finger still scrolls', (
    tester,
  ) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const FinanceScrollBehavior(),
        home: Scaffold(
          body: ScreenshotGestureGuard(
            child: ListView.builder(
              controller: controller,
              itemCount: 60,
              itemExtent: 50,
              itemBuilder: (_, index) => Text('Row $index'),
            ),
          ),
        ),
      ),
    );
    await tester.dragFrom(const Offset(400, 275), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0), reason: 'baseline single swipe');
    controller.jumpTo(0);
    await tester.pumpAndSettle();
    final first = await tester.startGesture(
      const Offset(100, 260),
      pointer: 101,
    );
    final second = await tester.startGesture(
      const Offset(150, 260),
      pointer: 102,
    );
    final third = await tester.startGesture(
      const Offset(200, 260),
      pointer: 103,
    );
    await tester.pump();
    for (final finger in [first, second, third]) {
      await finger.moveBy(const Offset(0, -110));
      await finger.up();
    }
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
    await tester.dragFrom(const Offset(400, 275), const Offset(0, -180));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
  });
}
