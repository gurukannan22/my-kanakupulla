import 'dart:io';

import 'package:finance_app/main.dart';
import 'package:finance_app/ui/common/control_animation.dart';
import 'package:finance_app/ui/common/keyboard_motion.dart';
import 'package:finance_app/ui/common/picker_bottom_bar.dart';
import 'package:finance_app/ui/common/push_page.dart';
import 'package:finance_app/ui/common/tx_row.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/statistics_book.dart';

void main() {
  setUp(() => kUseGoogleFonts = false);

  void phone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(393, 852)
      ..devicePixelRatio = 1
      ..viewPadding = const FakeViewPadding(top: 30, bottom: 24)
      ..padding = const FakeViewPadding(top: 30, bottom: 24);
    addTearDown(tester.view.reset);
  }

  Future<void> keyboard(WidgetTester tester, double height) async {
    tester.view
      ..viewInsets = FakeViewPadding(bottom: height)
      ..padding = FakeViewPadding(top: 30, bottom: height > 24 ? 0 : 24);
    await tester.pump(const Duration(milliseconds: 16));
  }

  /// Moves the keyboard as Android does and counts what is built, by type.
  Future<Map<String, int>> buildsWhileMoving(WidgetTester tester) async {
    await keyboard(tester, 60);
    final builds = <String, int>{};
    debugOnRebuildDirtyWidget = (element, _) {
      final type = '${element.widget.runtimeType}';
      builds[type] = (builds[type] ?? 0) + 1;
    };
    try {
      for (var height = 90.0; height <= 300; height += 30) {
        await keyboard(tester, height);
      }
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    return builds;
  }

  /// A page with a field and a figure for how much height it was given.
  Future<double Function()> openPage(WidgetTester tester) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: const KeyboardStill(
          child: Scaffold(
            body: Column(
              children: [
                TextField(key: ValueKey('page-field')),
                Expanded(child: SizedBox.expand(key: ValueKey('space'))),
              ],
            ),
          ),
        ),
      ),
    );
    return () => tester
        .getSize(find.byKey(const ValueKey('space'), skipOffstage: false))
        .height;
  }

  void openSheet(WidgetTester tester) {
    final context = tester.element(find.byKey(const ValueKey('page-field')));
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => const KeyboardPadding(
        child: SizedBox(
          height: 200,
          child: TextField(key: ValueKey('sheet-field')),
        ),
      ),
    ).ignore();
  }

  testWidgets('the page in front follows the keyboard', (tester) async {
    final space = await openPage(tester);
    final full = space();
    await tester.tap(find.byKey(const ValueKey('page-field')));
    await keyboard(tester, 300);
    expect(space(), full - 300);
    FocusManager.instance.primaryFocus?.unfocus();
    await keyboard(tester, 100);
    expect(space(), full - 100);
    await keyboard(tester, 0);
    expect(space(), full);
  });

  testWidgets('a page under a sheet stays still, also as the sheet closes', (
    tester,
  ) async {
    final space = await openPage(tester);
    final full = space();
    openSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sheet-field')));
    await keyboard(tester, 300);
    expect(space(), full);
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('sheet-field'))).dy,
      lessThanOrEqualTo(552),
    );
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await keyboard(tester, 280);
    expect(space(), full);
    await keyboard(tester, 40);
    expect(space(), full);
    await keyboard(tester, 0);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('page-field')));
    await keyboard(tester, 300);
    expect(space(), full - 300, reason: 'follows again afterwards');
  });

  testWidgets('a page takes over a keyboard that stays open', (tester) async {
    final space = await openPage(tester);
    final full = space();
    await tester.tap(find.byKey(const ValueKey('page-field')));
    await tester.pump();
    openSheet(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sheet-field')));
    await keyboard(tester, 300);
    expect(space(), full);
    // The page's own field has the focus back, at the same height.
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(space(), full - 300);
  });

  testWidgets('a covered page that was raised drops once the keyboard goes', (
    tester,
  ) async {
    final space = await openPage(tester);
    final full = space();
    await tester.tap(find.byKey(const ValueKey('page-field')));
    await keyboard(tester, 300);
    openSheet(tester);
    await keyboard(tester, 200);
    expect(space(), full - 300);
    await keyboard(tester, 0);
    expect(space(), full);
  });

  testWidgets('a picker builds its options once, not on every frame', (
    tester,
  ) async {
    phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          resizeToAvoidBottomInset: false,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: PickerSheetScaffold(
              body: ListView(
                children: [
                  LayoutBuilder(
                    builder: (_, _) => const CircleAvatar(child: Text('A')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final builds = await buildsWhileMoving(tester);
    expect(builds['CircleAvatar'], isNull);
    expect(builds['PickerSheetScaffold'], isNull);
  });

  testWidgets('searching Records leaves the tabs and records alone', (
    tester,
  ) async {
    phone(tester);
    final app = fullStatisticsBook();
    addTearDown(app.dispose);
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Records'));
    await tester.pumpAndSettle();
    final home = find.byType(HomeScreen, skipOffstage: false);
    final before = tester.getSize(home);
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final builds = await buildsWhileMoving(tester);
    expect(find.byType(TxRow), findsWidgets);
    expect(builds['$TxRow'], isNull);
    expect(builds['$NavigationBar'], isNull);
    expect(builds['$NavigationDestination'], isNull);
    expect(tester.getSize(home), before, reason: 'hidden tabs keep their size');
    expect(
      tester.getBottomLeft(find.byType(TextField)).dy,
      lessThanOrEqualTo(552),
    );

    await keyboard(tester, 0);
    await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HomeScreen)), before);
  });

  testWidgets('pages behind an open form do nothing', (tester) async {
    phone(tester);
    final app = fullStatisticsBook();
    addTearDown(app.dispose);
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    pushPage(
      tester.element(find.byType(Shell)),
      const Scaffold(body: TextField()),
    ).ignore();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final builds = await buildsWhileMoving(tester);
    expect(builds['$NavigationBar'], isNull);
    // One a frame, for the page in front.
    expect(builds['$Scaffold'], 8);
  });

  test('screens leave the keyboard height to the shared widgets', () {
    final readers = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('keyboard_motion.dart') &&
            !file.path.endsWith('thumb_bar.dart') &&
            file.readAsStringSync().contains('viewInsets'))
          file.path,
    ];
    expect(readers, isEmpty, reason: 'Use KeyboardPadding');
  });
}
