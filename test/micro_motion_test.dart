import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/common/animated_money.dart';
import 'package:finance_app/ui/common/control_animation.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/common/press_scale.dart';
import 'package:finance_app/ui/common/reveal.dart';
import 'package:finance_app/ui/common/tick_mark.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => kUseGoogleFonts = false);

  Widget app(Widget child, {bool reduced = false}) => MaterialApp(
    theme: buildTheme(),
    builder: (context, page) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
      child: page!,
    ),
    home: Scaffold(body: Center(child: child)),
  );

  double scaleOf(WidgetTester tester) => tester
      .widget<ScaleTransition>(
        find.descendant(
          of: find.byType(PressScale),
          matching: find.byType(ScaleTransition),
        ),
      )
      .scale
      .value;

  for (final reduced in [false, true]) {
    testWidgets('PressInk sinks and springs back, reduced: $reduced', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        app(
          PressInk(
            onTap: () => taps++,
            child: const SizedBox(width: 200, height: 60),
          ),
          reduced: reduced,
        ),
      );
      final finger = await tester.startGesture(
        tester.getCenter(find.byType(PressInk)),
      );
      await tester.pump(const Duration(milliseconds: 110));
      await tester.pump(const Duration(milliseconds: 60));
      expect(scaleOf(tester), reduced ? 1 : lessThan(1));
      await finger.up();
      await tester.pumpAndSettle();
      expect(scaleOf(tester), closeTo(1, .002));
      expect(taps, 1);
    });
  }

  testWidgets('AnimatedMoney opens on the figure and runs to the next one', (
    tester,
  ) async {
    await tester.pumpWidget(app(const AnimatedMoney(100000)));
    expect(find.text(money(100000)), findsOneWidget);

    await tester.pumpWidget(app(const AnimatedMoney(900000)));
    await tester.pump(const Duration(milliseconds: 60));
    final running = tester.widget<Text>(find.byType(Text));
    expect(running.data, isNot(money(100000)));
    expect(running.data, isNot(money(900000)));
    // Screen readers never hear the figures in between.
    expect(running.semanticsLabel, money(900000));
    await tester.pumpAndSettle();
    expect(find.text(money(900000)), findsOneWidget);
  });

  testWidgets('AnimatedMoney changes at once under Reduce Motion', (
    tester,
  ) async {
    await tester.pumpWidget(app(const AnimatedMoney(100000), reduced: true));
    await tester.pumpWidget(app(const AnimatedMoney(900000), reduced: true));
    await tester.pump();
    expect(find.text(money(900000)), findsOneWidget);
  });

  testWidgets('Reveal staggers in once and later items are simply there', (
    tester,
  ) async {
    double fade(String text) => tester
        .widget<FadeTransition>(
          find
              .ancestor(
                of: find.text(text),
                matching: find.byType(FadeTransition),
              )
              .first,
        )
        .opacity
        .value;
    Widget list(List<String> rows) => app(
      RevealGroup(
        child: Column(children: revealAll([for (final r in rows) Text(r)])),
      ),
    );
    await tester.pumpWidget(list(['one', 'two', 'three']));
    await tester.pump(const Duration(milliseconds: 80));
    expect(fade('one'), greaterThan(fade('two')));
    expect(fade('two'), greaterThan(fade('three')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(list(['one', 'two', 'three', 'four']));
    expect(fade('four'), 1);
  });

  testWidgets('A tick pops in and stays still when it opens ticked', (
    tester,
  ) async {
    double tick() => tester.widget<Opacity>(find.byType(Opacity)).opacity;
    await tester.pumpWidget(app(const TickMark(ticked: true)));
    expect(tick(), 1);
    await tester.pumpWidget(app(const TickMark(ticked: false)));
    await tester.pumpAndSettle();
    expect(tick(), closeTo(0, .01));
  });

  testWidgets('A snappy dialog returns its answer', (tester) async {
    bool? answer;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => FilledButton(
            onPressed: () async => answer = await showSnappyDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                content: const Text('Sure?'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Yes'),
                  ),
                ],
              ),
            ),
            child: const Text('Ask'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
    expect(find.text('Sure?'), findsNothing);
  });

  testWidgets('Add stays under the thumb on every tab while scrolling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      FinanceApp(controller: AppController(repo: DemoRepository())),
    );
    await tester.pumpAndSettle();
    final add = find.byTooltip('Add record');
    for (final tab in ['Home', 'Records', 'Plan', 'Together', 'More']) {
      await tester.tap(find.widgetWithText(NavigationDestination, tab));
      await tester.pumpAndSettle();
      final before = tester.getRect(add);
      expect(before.right, greaterThan(370), reason: tab);
      expect(before.bottom, greaterThan(700), reason: tab);
      await tester.dragFrom(const Offset(200, 600), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(add.hitTestable(), findsOneWidget, reason: tab);
      expect(tester.getRect(add), before, reason: tab);
    }
  });

  test('Menu icon tiles keep a white icon readable', () {
    for (final fill in [
      const Color(0xFFC4A8F0),
      const Color(0xFF86DC9E),
      const Color(0xFFD2A03A),
      const Color(0xFF1F4287),
    ]) {
      final shade = menuTileFill(fill);
      expect(1.05 / (shade.computeLuminance() + .05), greaterThanOrEqualTo(3));
    }
    // A colour that is already deep enough is left alone.
    expect(
      menuTileFill(const Color(0xFF1F4287)).toARGB32(),
      const Color(0xFF1F4287).toARGB32(),
    );
  });
}
