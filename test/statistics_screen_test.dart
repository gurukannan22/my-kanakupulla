import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/reports/category_records_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/screens/reports/stat_charts.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/statistics_book.dart';

const _frame = ValueKey('frame');

Future<AppController> _open(
  WidgetTester tester, {
  double scale = 1,
  Size size = const Size(360, 800),
  StatTab tab = StatTab.spending,
  AppController? book,
  Brightness brightness = Brightness.dark,
}) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = book ?? fullStatisticsBook();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: BookScope(
        controller: app,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: ReportsScreen(tab: tab),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return app;
}

/// Saves the screen when KANAKUPULLA_QA_IMAGES names a folder.
Future<void> _capture(WidgetTester tester, String name) async {
  final path = Platform.environment['KANAKUPULLA_QA_IMAGES'];
  if (path == null) return;
  await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
        .toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$path/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  setUpAll(() async {
    final fonts = Platform.environment['KANAKUPULLA_QA_FONTS'];
    if (fonts == null) return;
    for (final (family, file) in [
      ('Roboto', 'Roboto-Regular.ttf'),
      ('MaterialIcons', 'MaterialIcons-Regular.otf'),
    ]) {
      final bytes = File('$fonts/$file').readAsBytesSync();
      await (FontLoader(
        family,
      )..addFont(Future.value(bytes.buffer.asByteData()))).load();
    }
  });
  tearDown(() => buildTheme());

  testWidgets('a category opens the records behind it', (tester) async {
    await _open(tester, book: statisticsBook());
    expect(find.byType(StatChart), findsOneWidget);
    await tester.ensureVisible(find.text('Groceries').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Groceries').first);
    await tester.pumpAndSettle();
    expect(find.byType(CategoryRecordsScreen), findsOneWidget);
    expect(find.textContaining('Weekly shop'), findsOneWidget);
    expect(find.textContaining('Salary'), findsNothing);
  });

  for (final tab in StatTab.values) {
    testWidgets('${tab.label} fits a phone, large text and light', (
      tester,
    ) async {
      final app = fullStatisticsBook();
      await _open(tester, tab: tab, book: app, size: const Size(360, 2600));
      expect(tester.takeException(), isNull);
      await _capture(tester, '${tab.name}-dark');
      await _open(
        tester,
        tab: tab,
        size: const Size(360, 2600),
        brightness: Brightness.light,
      );
      await _capture(tester, '${tab.name}-light');
      await _open(tester, tab: tab, scale: 2, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await _capture(tester, '${tab.name}-large');
    });

    testWidgets('${tab.label} says something useful for an empty book', (
      tester,
    ) async {
      final app = statisticsBook();
      for (final t in [...app.transactions]) {
        app.deleteRecord(t);
      }
      await _open(tester, tab: tab, book: app);
      expect(tester.takeException(), isNull);
      await _capture(tester, '${tab.name}-empty');
    });
  }

  testWidgets('every range can be shown', (tester) async {
    for (final tab in StatTab.values.where((t) => t.ranged)) {
      await _open(tester, tab: tab, size: const Size(360, 2600));
      for (final range in ['7 days', 'This month', '12 weeks', '6 months']) {
        await tester.ensureVisible(find.text(range).first);
        await tester.tap(find.text(range).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '${tab.label} $range');
      }
      await _capture(tester, '${tab.name}-months');
    }
  });

  testWidgets('choosing an account counts only its records', (tester) async {
    await _open(tester, size: const Size(360, 2000));
    expect(find.text('Rent'), findsWidgets);
    await tester.tap(find.widgetWithText(TextButton, 'All'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shopping card'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Shopping'), findsWidgets);
    expect(find.text('Rent'), findsNothing);
  });

  testWidgets('charts go away while amounts are hidden', (tester) async {
    for (final tab in StatTab.values) {
      final app = await _open(tester, tab: tab, size: const Size(360, 2600));
      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.byType(StatChart), findsNothing);
      expect(find.byType(StatRing), findsNothing);
      expect(
        find.textContaining(RegExp(r'₹\s?[\d]')),
        findsNothing,
        reason: tab.label,
      );
      expect(find.text('Show amounts'), findsOneWidget);
    }
  });
}
