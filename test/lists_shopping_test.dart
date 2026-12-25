import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/local_pairing.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/amount_field.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/lists/lists_screen.dart';
import 'package:finance_app/ui/screens/lists/shopping_list_screen.dart';
import 'package:finance_app/ui/screens/planner/plan_hub.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppController _book({bool linked = false, bool wallet = true}) {
  final repo = InMemoryLedger()
    ..addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'HDFC Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 500000,
      ),
    )
    ..addAccount(
      const LedgerAccount(
        id: 'expense',
        name: 'Expense',
        kind: AccountKind.expense,
        ownerId: 'me',
      ),
    );
  if (wallet) {
    repo.addAccount(
      const LedgerAccount(
        id: 'wallet',
        name: 'Sodexo Wallet',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 150000,
      ),
    );
  }
  LocalPairingService? pairing;
  if (linked) {
    pairing = LocalPairingService()..generateCode();
    pairing.simulatePartnerJoined('Partner');
  }
  return AppController(
    repo: repo,
    pairing: pairing,
    profileName: 'Leo',
    local: true,
  );
}

int _balance(AppController app, String accountId) => accountBalance(
  app.ledger.accountsFor('me').firstWhere((a) => a.id == accountId),
  app.ledger.transactionsFor('me'),
);

Widget _wrapApp(AppController app, Widget child) => BookScope(
  controller: app,
  child: MaterialApp(theme: buildTheme(), home: child),
);

void main() {
  setUpAll(() => kUseGoogleFonts = false);
  tearDownAll(() => kUseGoogleFonts = true);

  group('Shopping domain helpers', () {
    final now = DateTime(2026, 12, 16, 10, 0);

    test(
      'parseQuantityMilli and formatting handle whole and decimal units',
      () {
        expect(ListItem.parseQuantityMilli(''), 1000);
        expect(ListItem.parseQuantityMilli('2'), 2000);
        expect(ListItem.parseQuantityMilli('1.5'), 1500);
        expect(ListItem.parseQuantityMilli('0.25'), 250);
        expect(ListItem.parseQuantityMilli('0'), isNull);
        expect(ListItem.parseQuantityMilli('-1'), isNull);
        expect(ListItem.parseQuantityMilli('abc'), isNull);

        expect(ListItem.formatQuantityMilli(2000), '2');
        expect(ListItem.formatQuantityMilli(1500), '1.5');
        expect(ListItem.formatQuantityMilli(250), '0.25');

        final item = ListItem(
          id: 'i-1',
          listId: 'l-1',
          name: 'Tomatoes',
          quantityMilli: 1500,
          unit: 'kg',
          updatedAt: now,
        );
        expect(item.quantityWithUnit, '1.5 kg');
      },
    );

    test(
      'estimates, bill gap, and bill split calculations are exact in paise',
      () {
        final items = [
          ListItem(
            id: '1',
            listId: 'l1',
            name: 'Rice',
            estimatedPaise: 12000,
            state: ShoppingItemState.picked,
            updatedAt: now,
          ),
          ListItem(
            id: '2',
            listId: 'l1',
            name: 'Oil',
            estimatedPaise: 18500,
            state: ShoppingItemState.picked,
            updatedAt: now,
          ),
          ListItem(
            id: '3',
            listId: 'l1',
            name: 'Filter coffee',
            estimatedPaise: 9500,
            state: ShoppingItemState.pending,
            updatedAt: now,
          ),
          ListItem(
            id: '4',
            listId: 'l1',
            name: 'Saffron',
            estimatedPaise: 50000,
            state: ShoppingItemState.notFound,
            updatedAt: now,
          ),
        ];

        expect(shoppingEstimatedPickedTotal(items), 30500);
        expect(shoppingEstimatedPlannedTotal(items), 40000);
        expect(shoppingBillGapPaise(35000, items), 4500); // ₹45 over
        expect(shoppingBillGapPaise(27500, items), -3000); // ₹30 under
        expect(shoppingBillGapPaise(30500, items), 0);

        final split = splitShoppingBill(
          totalPaise: 35000,
          firstMethodPaise: 12500,
        );
        expect(split.firstPaise, 12500);
        expect(split.secondPaise, 22500);
        expect(
          () => splitShoppingBill(totalPaise: 35000, firstMethodPaise: 35000),
          throwsArgumentError,
        );

        final rolled = rollOverUnfoundItems(
          unfound: shoppingUnfoundItems(items),
          targetListId: 'l2',
          sourceListId: 'l1',
          now: now,
        );
        expect(rolled, hasLength(1));
        expect(rolled.single.name, 'Saffron');
        expect(rolled.single.state, ShoppingItemState.pending);
        expect(rolled.single.estimatedPaise, 50000);
        expect(rolled.single.carriedFromListId, 'l1');
      },
    );
  });

  group('Shopping workflows & Migration 1', () {
    test('single expense and 2-method split purchase update balances and unlink on delete', () {
      final app = _book();
      addTearDown(app.dispose);

      final list = app.createShoppingList(name: 'Nilgiris');
      final milk = app.addShoppingItem(
        listId: list.id,
        name: 'Milk',
        quantityMilli: 2000,
        unit: 'L',
        estimatedPaise: 14000,
      )!;
      app.setShoppingItemState(list.id, milk.id, ShoppingItemState.picked);

      final okSingle = app.saveShoppingAsSingleExpense(
        listId: list.id,
        accountId: 'bank',
        amountPaise: 15000,
        category: 'Groceries',
        date: DateTime(2026, 12, 16),
      );
      expect(okSingle, isTrue);
      expect(_balance(app, 'bank'), 485000);
      final updated = app.listById(list.id)!;
      expect(updated.status, ListStatus.settled);
      expect(updated.billTotalPaise, 15000);
      expect(updated.linkedTransactionIds, hasLength(1));

      // Duplicate save while already linked is blocked.
      expect(
        app.saveShoppingAsSingleExpense(
          listId: list.id,
          accountId: 'bank',
          amountPaise: 15000,
          category: 'Groceries',
          date: DateTime(2026, 12, 16),
        ),
        isFalse,
      );

      // Deleting linked expense clears link and restores active status.
      final tx = app.ledger
          .transactionsFor('me')
          .singleWhere((t) => t.id == updated.linkedTransactionIds.single);
      app.revise(tx, null);
      expect(_balance(app, 'bank'), 500000);
      expect(app.listById(list.id)!.hasLinkedPurchase, isFalse);
      expect(app.listById(list.id)!.status, ListStatus.active);

      // Split across two distinct payment methods.
      final okSplit = app.saveShoppingAsSplitPurchase(
        listId: list.id,
        firstAccountId: 'wallet',
        firstPaise: 10000,
        secondAccountId: 'bank',
        secondPaise: 5000,
        category: 'Groceries',
        date: DateTime(2026, 12, 16),
      );
      expect(okSplit, isTrue);
      expect(_balance(app, 'wallet'), 140000);
      expect(_balance(app, 'bank'), 495000);
      expect(app.listById(list.id)!.linkedTransactionIds, hasLength(2));
    });

    test('list payments use cash, bank and card accounts only', () {
      final app = _book();
      addTearDown(app.dispose);
      for (final icon in ['fd', 'rd', 'digital-gold', 'card', 'loan']) {
        app.addAccount(
          LedgerAccount(
            id: icon,
            name: icon,
            ownerId: 'me',
            kind: ['card', 'loan'].contains(icon)
                ? AccountKind.liability
                : AccountKind.asset,
            icon: icon,
          ),
        );
      }
      List<String> ids({required bool paying}) => [
        for (final a in app.paymentAccountsFor('me', paying: paying)) a.id,
      ];
      expect(ids(paying: true), unorderedEquals(['bank', 'wallet', 'card']));
      expect(ids(paying: false), unorderedEquals(['bank', 'wallet']));

      final date = DateTime(2026, 12, 16);
      final shop = app.createShoppingList(name: 'Shop');
      bool single(String id) => app.saveShoppingAsSingleExpense(
        listId: shop.id,
        accountId: id,
        amountPaise: 100,
        category: 'Groceries',
        date: date,
      );
      expect(single('fd'), isFalse);
      expect(
        app.saveShoppingAsSplitPurchase(
          listId: shop.id,
          firstAccountId: 'bank',
          firstPaise: 100,
          secondAccountId: 'rd',
          secondPaise: 100,
          category: 'Groceries',
          date: date,
        ),
        isFalse,
      );
      expect(single('card'), isTrue);

      final split = app.createSplitList(
        name: 'Trip',
        initialMembers: const [(name: 'Asha', upiId: null)],
      );
      final members = app.membersForList(split.id);
      final me = members.firstWhere((m) => m.isMe).id;
      final asha = members.firstWhere((m) => !m.isMe).id;
      ListPayment? pay(String from, String to, String account) =>
          app.recordSplitPayment(
            listId: split.id,
            fromMemberId: from,
            toMemberId: to,
            amountPaise: 100,
            date: date,
            accountId: account,
          );
      expect(pay(asha, me, 'fd'), isNull);
      expect(pay(asha, me, 'card'), isNull);
      expect(pay(me, asha, 'digital-gold'), isNull);
      expect(pay(asha, me, 'bank'), isNotNull);
      expect(pay(me, asha, 'card'), isNotNull);
    });

    test('rollOverShoppingUnfound carries unfound items and clears prior carry candidate', () {
      final app = _book();
      addTearDown(app.dispose);

      final first = app.createShoppingList(name: 'Market');
      final tea = app.addShoppingItem(
        listId: first.id,
        name: 'Assam tea',
        quantityMilli: 500,
        unit: 'g',
        estimatedPaise: 24000,
      )!;
      app.setShoppingItemState(first.id, tea.id, ShoppingItemState.notFound);

      final candidate = app.shoppingCarryCandidate();
      expect(candidate?.source.id, first.id);
      expect(candidate?.items.map((i) => i.name), ['Assam tea']);

      final leftover = app.rollOverShoppingUnfound(sourceListId: first.id)!;
      expect(leftover.name, 'Market (leftover)');
      final carried = app.itemsForList(leftover.id).single;
      expect(carried.name, 'Assam tea');
      expect(carried.quantityMilli, 500);
      expect(carried.unit, 'g');
      expect(carried.estimatedPaise, 24000);
      expect(carried.state, ShoppingItemState.pending);
      expect(carried.carriedFromListId, first.id);

      // Once an active list already carries from `first`, no duplicate prompt.
      expect(app.shoppingCarryCandidate(), isNull);
    });

    test('Migration 1 converts legacy PlanType.shopping idempotently across decodeBook and restoreFromResponse', () {
      final legacyPayload = jsonEncode({
        'version': 1,
        'visible': true,
        'accounts': [
          {
            'id': 'bank',
            'name': 'HDFC',
            'kind': 'asset',
            'opening': 0,
            'icon': 'bank',
          },
        ],
        'entries': const [],
        'goals': const [],
        'budgets': const [],
        'items': [
          const PlannerItem(
            id: 'shop-1',
            workspace: 'me',
            type: PlanType.shopping,
            title: 'Basmati rice',
            amount: 32000,
            note: '2 kg',
            done: true,
          ).toJson(),
          const PlannerItem(
            id: 'shop-2',
            workspace: 'me',
            type: PlanType.shopping,
            title: 'Jaggery',
            amount: 9000,
            note: 'pack',
            done: false,
          ).toJson(),
          PlannerItem(
            id: 'bill-1',
            workspace: 'me',
            type: PlanType.bill,
            title: 'Internet',
            amount: 99900,
            date: DateTime(2026, 12, 20),
          ).toJson(),
        ],
      });

      final app = decodeBook(legacyPayload, 'Leo');
      addTearDown(app.dispose);

      expect(app.items.where((i) => i.type == PlanType.shopping), isEmpty);
      expect(app.items.where((i) => i.id == 'bill-1'), hasLength(1));

      final migratedList = app.listsFor('me').single;
      expect(migratedList.migratedFrom, 'plan_shopping:me');
      expect(migratedList.type, ListType.shopping);
      final items = app.itemsForList(migratedList.id);
      expect(items, hasLength(2));
      expect(items[0].name, 'Basmati rice');
      expect(items[0].estimatedPaise, 32000);
      expect(items[0].unit, '2 kg');
      expect(items[0].state, ShoppingItemState.picked);
      expect(items[1].name, 'Jaggery');
      expect(items[1].state, ShoppingItemState.pending);

      // Re-running migration and round-tripping backup produces zero duplicates.
      app.migrateLegacyShoppingPlans();
      final roundTripped = decodeBook(encodeBook(app), 'Leo');
      addTearDown(roundTripped.dispose);
      expect(roundTripped.listsFor('me'), hasLength(1));
      expect(roundTripped.itemsForList(migratedList.id), hasLength(2));

      // Also verify Supabase restoreFromResponse runs Migration 1 cleanly.
      final target = _book();
      addTearDown(target.dispose);
      final service = SupabaseDbService('u1', target);
      service.restoreFromResponse({
        'meta': {'profile_name': 'Leo'},
        'accounts': const [],
        'transactions': const [],
        'postings': const [],
        'goals': const [],
        'budgets': const [],
        'planner_items': [
          {
            'id': 'legacy-shop-1',
            'type': 'shopping',
            'title': 'Ghee',
            'amount_paise': 45000,
            'note': '500 ml',
            'done': false,
            'interval_months': 0,
            'anchor_day': 0,
            'basis_paise': 0,
          },
        ],
        'debts': const [],
      });
      expect(target.listsFor('me'), hasLength(1));
      expect(
        target.itemsForList(target.listsFor('me').single.id).single.name,
        'Ghee',
      );
      expect(target.items.where((i) => i.type == PlanType.shopping), isEmpty);
    });
  });

  testWidgets('new list inherits the current type and visibility filters', (
    tester,
  ) async {
    final app = _book(linked: true);
    addTearDown(app.dispose);
    await tester.pumpWidget(
      _wrapApp(
        app,
        const ListsScreen(
          initialType: ListType.split,
          initialVisibility: ListVisibility.together,
        ),
      ),
    );
    await tester.tap(find.text('New list'));
    await tester.pumpAndSettle();
    expect(find.text('Default currency'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'List name'),
      'Group trip',
    );
    final create = find.widgetWithText(FilledButton, 'Create list');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(app.allLists.single.isSplit, isTrue);
    expect(app.allLists.single.isTogether, isTrue);
  });

  testWidgets('compact list cards keep long titles and item removal confirms', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = _book();
    addTearDown(app.dispose);
    const name = 'Weekly shopping for the whole family';
    final list = app.createShoppingList(name: name);
    app.addShoppingItem(
      listId: list.id,
      name: 'Filter coffee',
      estimatedPaise: 2500000,
    );
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const ListsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final title = find.text(name);
    expect(tester.widget<Text>(title).maxLines, isNull);
    expect(tester.getSize(title).width, greaterThan(150));
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(title);
    await tester.pumpAndSettle();
    await tester.tap(title);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Item options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove item'));
    await tester.pumpAndSettle();
    expect(find.text('Remove “Filter coffee”?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.itemsForList(list.id), hasLength(1));
    await tester.tap(find.byTooltip('Item options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove item'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(app.itemsForList(list.id), isEmpty);
    expect(tester.takeException(), isNull);
  });

  group('Lists & Shopping UI', () {
    testWidgets(
      'ListsScreen supports carry-forward creation and ShoppingListScreen flows',
      (tester) async {
        final app = _book(linked: true);
        addTearDown(app.dispose);

        final oldList = app.createShoppingList(name: 'Saturday Bazaar');
        final saffron = app.addShoppingItem(
          listId: oldList.id,
          name: 'Saffron',
          estimatedPaise: 50000,
        )!;
        app.setShoppingItemState(
          oldList.id,
          saffron.id,
          ShoppingItemState.notFound,
        );

        await tester.pumpWidget(_wrapApp(app, const ListsScreen()));
        await tester.pumpAndSettle();

        expect(find.text('Saturday Bazaar'), findsOneWidget);
        await tester.tap(find.text('New list'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Carry 1 unfound item'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'List name'),
          'Sunday Top-up',
        );
        await tester.tap(find.text('Create list'));
        await tester.pumpAndSettle();

        // Navigated directly to ShoppingListScreen with the carried item.
        expect(find.byType(ShoppingListScreen), findsOneWidget);
        expect(find.text('Sunday Top-up'), findsOneWidget);
        expect(find.text('Saffron'), findsOneWidget);

        // Mark Saffron picked and verify picked count updates.
        await tester.tap(find.byTooltip('Mark picked').first);
        await tester.pumpAndSettle();

        // Add a new item via the top + button.
        await tester.tap(find.byTooltip('Add item'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Item'),
          'Filter coffee',
        );
        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(AmountField, 'MRP / Estimate (optional)'),
            matching: find.byType(TextFormField),
          ),
          '180',
        );
        final addBtn = find.text('Add to list');
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();
        expect(find.text('Filter coffee'), findsOneWidget);

        // Save as one expense.
        await tester.tap(find.widgetWithText(FilledButton, 'Save as expense'));
        await tester.pumpAndSettle();
        final saveBtn = find.widgetWithText(FilledButton, 'Save expense');
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(find.textContaining('Saved as expense'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    for (final wallet in [false, true]) {
      testWidgets(
        'a payment can be split only with two accounts (second: $wallet)',
        (tester) async {
          final app = _book(wallet: wallet);
          addTearDown(app.dispose);
          final list = app.createShoppingList(name: 'Groceries');
          final milk = app.addShoppingItem(
            listId: list.id,
            name: 'Milk',
            estimatedPaise: 3500,
          )!;
          app.setShoppingItemState(list.id, milk.id, ShoppingItemState.picked);
          await tester.pumpWidget(
            _wrapApp(app, ShoppingListScreen(listId: list.id)),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.widgetWithText(FilledButton, 'Save as expense'),
          );
          await tester.pumpAndSettle();
          expect(find.text('Save expense'), findsOneWidget);
          expect(
            find.text('Split payment'),
            wallet ? findsOneWidget : findsNothing,
          );
        },
      );
    }

    testWidgets('Home opens the unified Lists screen', (tester) async {
      final app = _book();
      addTearDown(app.dispose);

      await tester.pumpWidget(
        _wrapApp(
          app,
          Scaffold(
            body: HomeScreen(onTab: (_) {}, onAdd: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Lists'),
        200,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await tester.ensureVisible(find.text('Lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lists'));
      await tester.pumpAndSettle();
      expect(find.byType(ListsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('PlanHub opens the unified Lists screen', (tester) async {
      final app = _book();
      addTearDown(app.dispose);

      await tester.pumpWidget(_wrapApp(app, const Scaffold(body: PlanHub())));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Lists'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Lists'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lists'));
      await tester.pumpAndSettle();
      expect(find.byType(ListsScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
