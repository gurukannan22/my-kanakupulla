import 'package:finance_app/data/demo_repository.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_test.dart' show FakeAuth;

const _frame = ValueKey('usability-capture');

AppController _fixture() {
  final app = decodeBook(null, 'Fixture');
  app.addAccount(
    const LedgerAccount(
      id: 'sample',
      name: 'Long synthetic household savings account',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 2222,
    ),
  );
  addTearDown(app.dispose);
  return app;
}

Future<void> _screen(
  WidgetTester tester,
  Widget child, {
  double scale = 2,
}) async {
  kUseGoogleFonts = false;
  final fontPath = Platform.environment['KANAKUPULLA_QA_FONT'];
  if (fontPath != null) {
    await tester.runAsync(() async {
      final bytes = File(fontPath).readAsBytesSync();
      await (FontLoader(
        'Roboto',
      )..addFont(Future.value(bytes.buffer.asByteData()))).load();
    });
  }
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(RepaintBoundary(key: _frame, child: child));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  final path = Platform.environment['KANAKUPULLA_QA_IMAGES'];
  if (path == null) return;
  await tester.runAsync(() async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(_frame),
    );
    final image = await boundary.toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(path).createSync(recursive: true);
    File('$path/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Finder get _vertical => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .last;

Future<void> _reveal(
  WidgetTester t,
  Finder f, {
  bool scrollBack = false,
}) async {
  for (var i = 0; i < 24; i++) {
    if (f.hitTestable().evaluate().isNotEmpty) return;
    await t.drag(_vertical, Offset(0, scrollBack ? 145 : -145));
    await t.pumpAndSettle();
  }
  expect(f.hitTestable(), findsOneWidget);
}

Future<void> _tap(WidgetTester t, Finder f, {bool scrollBack = false}) async {
  await _reveal(t, f, scrollBack: scrollBack);
  await t.tap(f.hitTestable().first);
  await t.pumpAndSettle();
}

Future<void> _openDrawerPage(WidgetTester tester, String title) async {
  await tester.tap(find.byTooltip('Open menu'));
  await tester.pumpAndSettle();
  final drawer = find.byType(Drawer);
  final row = find.descendant(of: drawer, matching: find.text(title));
  await tester.scrollUntilVisible(
    row,
    180,
    scrollable: find.descendant(of: drawer, matching: find.byType(Scrollable)),
  );
  await tester.tap(row);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'drawer appearance selection works at compact width and 200% text',
    (tester) async {
      final app = _fixture();
      await _screen(tester, FinanceApp(controller: app));
      await tester.tap(find.byTooltip('Open menu'));
      await tester.pumpAndSettle();
      final drawer = find.byType(Drawer);
      final appearance = find.descendant(
        of: drawer,
        matching: find.text('Appearance'),
      );
      final drawerScroll = find.descendant(
        of: drawer,
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        appearance,
        130,
        scrollable: drawerScroll.first,
      );
      await _tap(tester, appearance);
      await _tap(tester, find.text('Dark'));
      expect(app.appearance, 'dark');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact Home account grid supports 200% text and a long name', (
    tester,
  ) async {
    await _screen(tester, FinanceApp(controller: _fixture()));
    final semantics = tester.ensureSemantics();
    try {
      expect(
        tester
            .getSemantics(find.byTooltip('Add transaction'))
            .getSemanticsData()
            .hasAction(ui.SemanticsAction.tap),
        isTrue,
      );
    } finally {
      semantics.dispose();
    }
    await _reveal(
      tester,
      find.text('Long synthetic household savings account'),
    );
    await tester.pumpAndSettle();
    await _capture(tester, 'home-accounts-320-200');
    await _tap(tester, find.text('Long synthetic household savings account'));
    expect(find.text('Account Detail'), findsOneWidget);
    expect(find.text('₹22.22'), findsOneWidget);
    await _capture(tester, 'account-detail-320-200');
  });

  testWidgets('Home tabs, Records shortcut and card controls are reachable', (
    tester,
  ) async {
    final app = _fixture();
    await _screen(tester, FinanceApp(controller: app), scale: 1);
    await _capture(tester, 'home-dashboard-320-100');
    await _tap(tester, find.text('Budgets & Goals'));
    expect(find.text('Budgets'), findsWidgets);
    await _tap(tester, find.text('Accounts'));
    await _tap(tester, find.text('Add more cards'));
    final cardSwitch = find.widgetWithText(
      SwitchListTile,
      'Last records overview',
    );
    await _tap(tester, cardSwitch);
    expect(app.hiddenSections, contains('Recent transactions'));
    await _tap(tester, find.text('Done'));
    await _tap(tester, find.text('Records'), scrollBack: true);
    expect(find.text('Records'), findsOneWidget);
  });

  testWidgets('balance adjustment is actionable with keyboard and large text', (
    tester,
  ) async {
    await _screen(tester, FinanceApp(controller: _fixture()));
    await _openDrawerPage(tester, 'Accounts');
    await _tap(tester, find.text('Long synthetic household savings account'));
    await _tap(tester, find.byTooltip('Adjust balance'));
    await _tap(tester, find.text('Record balance adjustment'));
    await tester.enterText(find.byType(TextFormField).last, '122.22');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    await _capture(tester, 'adjust-keyboard-320-200');
    await _tap(tester, find.text('Record adjustment'));
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('₹122.22'), findsWidgets);
  });

  testWidgets('Activity gives a useful way forward when the book is empty', (
    tester,
  ) async {
    await _screen(tester, FinanceApp(controller: _fixture()));
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Records')),
    );
    await tester.pumpAndSettle();
    final add = find.text('Add a transaction');
    await _reveal(tester, add);
    await _capture(tester, 'activity-empty-320-200');
    await _tap(tester, add);
    expect(find.text('Add transaction'), findsOneWidget);
  });

  testWidgets(
    'canceling the next statement picker preserves the current preview',
    (tester) async {
      var picks = 0;
      await _screen(
        tester,
        BookScope(
          controller: _fixture(),
          child: MaterialApp(
            theme: buildTheme(),
            home: ImportReview(
              loadStatement: () async {
                if (picks++ != 0) return null;
                return (
                  source: 'synthetic-november-statement.csv',
                  lines: [
                    StatementLine(
                      'line',
                      DateTime(2026, 11, 23),
                      'Synthetic long merchant description for a compact screen',
                      -2222,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      await _tap(tester, find.byType(DropdownButton<String>));
      await _tap(tester, find.text('Cash'));
      await _tap(tester, find.text('Choose statement'));
      final row = find.text(
        'Synthetic long merchant description for a compact screen',
      );
      await _reveal(tester, row);
      expect(row, findsOneWidget);
      await _capture(tester, 'statement-320-200');
      await _tap(tester, find.text('Choose statement'), scrollBack: true);
      await _reveal(tester, row);
      expect(row, findsOneWidget);
    },
  );
  testWidgets('offline onboarding stays actionable on a compact screen', (
    tester,
  ) async {
    await _screen(tester, FinanceApp(controller: _fixture(), auth: FakeAuth()));
    await _capture(tester, 'onboarding-320-200');
    await _tap(tester, find.text('Continue without an account'));
    expect(find.text('Budgets & Goals'), findsWidgets);
  });

  testWidgets(
    'Together code dialog stays usable with the keyboard and large text',
    (tester) async {
      await _screen(
        tester,
        FinanceApp(controller: AppController(repo: DemoRepository())),
      );
      await _openDrawerPage(tester, 'Group sharing');
      await _tap(tester, find.text("Enter partner's code"));
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await _reveal(tester, find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'abc');
      await _tap(tester, find.text('Join'));
      await _capture(tester, 'together-invalid-code-320-200');
      await _reveal(tester, find.textContaining('Codes are 6 letters'));
      await _tap(tester, find.text('Cancel'));
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.text('Generate a code'), findsOneWidget);
    },
  );
}
