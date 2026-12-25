import 'dart:io';

import 'package:finance_app/ui/common/confirm_removal.dart';
import 'package:finance_app/ui/common/choice_dialog.dart';
import 'package:finance_app/ui/common/gold_weight_dialog.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() => kUseGoogleFonts = false);

  Future<BuildContext> page(WidgetTester tester, {double scale = 1}) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    return context;
  }

  Rect surface(WidgetTester tester) => tester.getRect(
    find
        .descendant(of: find.byType(Dialog), matching: find.byType(Material))
        .first,
  );

  testWidgets('every dialog has one width, whatever it says', (tester) async {
    final context = await page(tester);
    final widths = <double>[];
    for (final open in <void Function()>[
      () => confirmRemoval(context, title: 'Ok?', action: 'Go'),
      () => confirmRemoval(context, title: 'Delete?', message: 'word ' * 40),
      () => goldWeightDialog(context, optional: true),
      () => showChoiceDialog(
        context,
        title: 'Pick',
        choices: ['a'],
        label: (c) => c,
      ),
    ]) {
      open();
      await tester.pumpAndSettle();
      widths.add(surface(tester).width);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    }
    expect(widths.toSet(), {350.0});
  });

  testWidgets('buttons share a row, or stack when a label is too long', (
    tester,
  ) async {
    final context = await page(tester);
    confirmRemoval(context);
    await tester.pumpAndSettle();
    final cancel = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    final delete = tester.getRect(find.widgetWithText(FilledButton, 'Delete'));
    expect(cancel.top, delete.top);
    expect(cancel.size, delete.size);
    expect(cancel.left - surface(tester).left, 24);
    expect(surface(tester).right - delete.right, 24);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    confirmRemoval(context, action: 'Update the opening balance');
    await tester.pumpAndSettle();
    final long = tester.getRect(find.byType(FilledButton));
    final below = tester.getRect(find.widgetWithText(TextButton, 'Cancel'));
    expect(long.width, below.width);
    expect(long.bottom, lessThan(below.top));
  });

  testWidgets('dialogs fit at 200% text', (tester) async {
    final context = await page(tester, scale: 2);
    goldWeightDialog(context, optional: true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(find.text('Gold acquired')).dx,
      tester.getTopLeft(find.widgetWithText(FilledButton, 'Save')).dx,
    );
    expect(
      tester.getTopLeft(find.widgetWithText(FilledButton, 'Save')).dx,
      tester.getTopLeft(find.widgetWithText(TextButton, 'Cancel')).dx,
    );
  });

  test('dialogs use the shared buttons and rows', () {
    for (final file
        in Directory('lib/ui')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final code = file.readAsStringSync();
      expect(
        code.contains('SimpleDialog('),
        isFalse,
        reason: '${file.path}: use showChoiceDialog',
      );
      if (file.path.endsWith('theme.dart')) continue;
      expect(
        code.contains('insetPadding:'),
        isFalse,
        reason: '${file.path}: every dialog has the same margins',
      );
      expect(
        'AlertDialog('.allMatches(code).length,
        lessThanOrEqualTo('DialogActions('.allMatches(code).length),
        reason: '${file.path}: put the buttons in DialogActions',
      );
    }
  });
}
