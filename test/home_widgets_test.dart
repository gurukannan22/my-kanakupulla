import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/application/home_widgets.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/home_board.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/record_form.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/screens/dues/dues_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/home_widgets/home_widgets_screen.dart';
import 'package:finance_app/ui/screens/lists/shopping_list_screen.dart';
import 'package:finance_app/ui/shell/capture_request_opener.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

class _Device implements DeviceServices {
  bool amounts = false, canAdd = true;
  Set<HomeWidget> added = {HomeWidget.left};
  final boards = <String>[];
  final asked = <HomeWidget>[];
  List<WidgetTick> ticks = [];
  int cleared = 0;

  @override
  Future<({bool amounts, Set<HomeWidget> added, bool canAdd})>
  widgetState() async => (amounts: amounts, added: added, canAdd: canAdd);

  @override
  Future<void> setWidgetAmounts(bool show) async => amounts = show;

  @override
  Future<void> showWidgetBoard(String board) async => boards.add(board);

  @override
  Future<void> clearWidgets({bool keepChoice = false}) async => cleared++;

  @override
  Future<List<WidgetTick>> takeWidgetTicks() async {
    final taken = ticks;
    ticks = [];
    return taken;
  }

  @override
  Future<bool> addWidget(HomeWidget widget) async {
    asked.add(widget);
    return canAdd;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _now = DateTime.now();

LedgerTransaction _spent(String title, int paise, {String category = 'Food'}) =>
    LedgerTransaction(
      id: title,
      workspaceId: 'me',
      title: title,
      date: _now,
      kind: TransactionKind.expense,
      category: category,
      accountLabel: 'My bank',
      status: RecordStatus.verified,
      postings: recordPostings(TransactionKind.expense, paise, from: 'bank'),
    );

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  app.addAccount(
    const LedgerAccount(
      id: 'bank',
      name: 'My bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      visibility: Visibility.private,
      icon: 'bank',
    ),
  );
  app.addAccount(
    LedgerAccount(
      id: 'card',
      name: 'My card',
      kind: AccountKind.liability,
      ownerId: 'me',
      visibility: Visibility.private,
      icon: 'card',
      openingPaise: -450000,
      cardDetails: CardDetails(
        paymentDue: DateTime(_now.year, _now.month, _now.day + 3),
      ),
    ),
  );
  app
    ..addTransaction(_spent('Tea', 40000))
    ..saveBudget(
      const Budget(
        id: 'month',
        workspaceId: 'me',
        title: 'Month',
        limitPaise: 100000,
      ),
    )
    ..saveBudget(
      const Budget(
        id: 'food',
        workspaceId: 'me',
        title: 'Food',
        category: 'Food',
        limitPaise: 50000,
      ),
    );
  return app;
}

AppList _groceries(AppController app) {
  final list = AppList(
    id: 'groceries',
    workspaceId: 'me',
    name: 'Groceries',
    type: ListType.shopping,
    createdAt: _now,
    updatedAt: _now,
  );
  app.saveAppList(list);
  return list;
}

Future<void> _open(
  WidgetTester tester,
  AppController app,
  Widget page, {
  DeviceServices? device,
  double text = 1,
  bool dark = false,
}) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      overrides: [deviceServicesProvider.overrideWithValue(device)],
      child: MaterialApp(
        theme: buildTheme(dark ? Brightness.dark : Brightness.light),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: page,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('the board has the month left once, the next due and the usual tap', () {
    final board = _book().homeWidgetBoard(_now, amounts: true);
    expect(board['categories'], ['Food']);
    expect(board['repeat'], 'Tea');
    expect(board['budget'], {
      'used': 40,
      'over': false,
      'until': budgetDay(DateTime(_now.year, _now.month + 1, 0)),
      'left': 60000,
    });
    expect((board['dues'] as List).single, {
      'title': 'My card',
      'date': budgetDay(DateTime(_now.year, _now.month, _now.day + 3)),
      'amount': 'Est. ₹4,500',
    });
  });

  test('no amount is sent until allowed, or while balances are hidden', () {
    final app = _book();
    bool shows(Map<String, Object?> board) =>
        jsonEncode(board).contains('₹') || jsonEncode(board).contains('left');
    expect(shows(app.homeWidgetBoard(_now, amounts: false)), isFalse);
    expect(shows(app.homeWidgetBoard(_now, amounts: true)), isTrue);
    app.toggleBalance();
    expect(shows(app.homeWidgetBoard(_now, amounts: true)), isFalse);
  });

  test('a book without budgets, records or lists makes an empty board', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    expect(app.homeWidgetBoard(_now, amounts: true), {
      'categories': isEmpty,
      'repeat': null,
      'budget': null,
      'dues': isEmpty,
      'shopping': null,
    });
  });

  test('ticks from the widget reach the list, and the board follows', () async {
    final app = _book();
    final list = _groceries(app);
    final milk = app.addShoppingItem(listId: list.id, name: 'Milk')!;
    final device = _Device()
      ..ticks = [
        (list: list.id, item: milk.id, ticked: true),
        (list: 'gone', item: 'gone', ticked: true),
      ];
    final widgets = HomeWidgets(device);
    await widgets.sync(app);
    expect(app.itemsForList(list.id).single.state, ShoppingItemState.picked);
    final shopping = (jsonDecode(device.boards.single) as Map)['shopping'];
    expect(shopping, {
      'id': list.id,
      'name': 'Groceries',
      'items': [
        {'id': milk.id, 'name': 'Milk', 'ticked': true},
      ],
    });
    await widgets.sync(app);
    expect(device.boards, hasLength(1), reason: 'Nothing changed');
  });

  test('nothing is kept for widgets when none is on the home screen', () async {
    final device = _Device()..added = {};
    final widgets = HomeWidgets(device);
    await widgets.sync(_book());
    await widgets.sync(_book());
    expect(device.boards, isEmpty);
    expect(device.cleared, 1);
  });

  testWidgets('a tap on a widget opens its page once', (tester) async {
    final app = _book();
    final list = _groceries(app);
    await _open(tester, app, const CaptureRequestOpener(child: Scaffold()));
    Future<void> tap(WidgetPage page, String value, Finder shown) async {
      app.requestWidget((page: page, value: value));
      await tester.pumpAndSettle();
      expect(shown, findsOneWidget, reason: page.name);
      expect(app.widgetRequest, isNull);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
    }

    await tap(WidgetPage.budgets, '', find.byType(BudgetsScreen));
    await tap(WidgetPage.dues, '', find.byType(DuesScreen));
    await tap(WidgetPage.shopping, list.id, find.byType(ShoppingListScreen));
    await tap(WidgetPage.expense, '', find.byType(EntryFormScreen));
    await tap(WidgetPage.repeat, '', find.byType(EntryFormScreen));
    app.requestWidget((page: WidgetPage.category, value: 'Food'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EntryFormScreen>(find.byType(EntryFormScreen)).category,
      'Food',
    );
    expect(find.text('Food'), findsWidgets);
  });

  testWidgets('amounts are off until turned on, and then redraw', (
    tester,
  ) async {
    final device = _Device();
    await _open(tester, _book(), const HomeWidgetsScreen(), device: device);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      false,
    );
    expect(find.text('On your home screen'), findsOneWidget);
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();
    expect(device.amounts, isTrue);
    expect(device.boards.last, contains('₹4,500'));
    await tester.tap(find.text('Due next'));
    expect(device.asked, [HomeWidget.due]);
  });

  for (final dark in [false, true]) {
    testWidgets('the widgets page fits at 200% text, dark: $dark', (
      tester,
    ) async {
      final device = _Device()..canAdd = false;
      await _open(
        tester,
        _book(),
        const HomeWidgetsScreen(),
        device: device,
        text: 2,
        dark: dark,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Quick add'));
      await tester.pumpAndSettle();
      expect(find.textContaining('then choose Widgets'), findsOneWidget);
    });
  }
}
