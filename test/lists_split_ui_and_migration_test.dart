import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/local_pairing.dart';
import 'package:finance_app/application/together_repository.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_pdf_model.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/shared_finances.dart';
import 'package:finance_app/ui/common/amount_field.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/category_picker.dart';
import 'package:finance_app/ui/common/pill_choices.dart';
import 'package:finance_app/ui/screens/lists/lists_screen.dart';
import 'package:finance_app/ui/screens/lists/split_list_screen.dart';
import 'package:finance_app/ui/screens/online_couple/online_couple_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

AppController _book({bool linked = false}) {
  final repo = InMemoryLedger()
    ..addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'HDFC Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 1000000,
      ),
    )
    ..addAccount(
      const LedgerAccount(
        id: 'expense',
        name: 'Expense',
        kind: AccountKind.expense,
        ownerId: 'me',
      ),
    )
    ..addAccount(
      const LedgerAccount(
        id: 'income',
        name: 'Income',
        kind: AccountKind.income,
        ownerId: 'me',
      ),
    );
  LocalPairingService? pairing;
  if (linked) {
    pairing = LocalPairingService()..generateCode();
    pairing.simulatePartnerJoined('Asha');
  }
  return AppController(
    repo: repo,
    pairing: pairing,
    profileName: 'Leo',
    local: true,
  );
}

Widget _wrapApp(
  AppController app,
  Widget child, {
  TogetherRepository? together,
  double textScale = 1,
}) => ProviderScope(
  overrides: [
    if (together != null)
      togetherRepositoryProvider.overrideWithValue(together),
  ],
  child: BookScope(
    controller: app,
    child: MaterialApp(
      theme: buildTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: child,
    ),
  ),
);

final _splitAmount = find.widgetWithText(TextFormField, 'Amount');
final _submitSplit = find.widgetWithText(FilledButton, 'Add entry');
Finder _shares(String label) => find.widgetWithText(TextFormField, label);

Future<void> _tapSplit(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _typeSplit(WidgetTester tester, Finder field, String value) async {
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _pickSplitCategory(
  WidgetTester tester, [
  String name = 'Groceries',
]) async {
  await _tapSplit(tester, find.byType(CategoryField));
  await _tapSplit(tester, find.text(name).last);
}

Future<void> _openSplit(
  WidgetTester tester,
  AppController app,
  String mode, {
  int people = 3,
  double textScale = 1,
}) async {
  addTearDown(app.dispose);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 760);
  addTearDown(tester.view.reset);
  final list = app.createSplitList(
    name: 'Dinner',
    myName: 'Leo',
    initialMembers: [
      for (var i = 1; i < people; i++) (name: 'Guest $i', upiId: null),
    ],
  );
  await tester.pumpWidget(
    _wrapApp(app, SplitListScreen(listId: list.id), textScale: textScale),
  );
  await tester.pumpAndSettle();
  await _tapSplit(tester, find.byTooltip('Add entry'));
  await _typeSplit(tester, find.widgetWithText(TextFormField, 'Title'), 'Meal');
  await _typeSplit(tester, _splitAmount, '1000');
  await _pickSplitCategory(tester);
  await _tapSplit(tester, find.text(mode));
}

class _FakeTogetherListsRepo
    implements TogetherRepository, TogetherListsGateway {
  _FakeTogetherListsRepo(this._overview);

  final TogetherOverview _overview;
  TogetherListsSnapshot remoteLists = const TogetherListsSnapshot();
  Completer<TogetherListsSnapshot>? pendingFetch;
  TogetherFailure? fetchFailure;
  int pushCalls = 0;

  @override
  TogetherOverview? get cached => _overview;

  @override
  Future<TogetherOverview> refresh() async => _overview;

  @override
  Future<TogetherListsSnapshot> fetchTogetherLists(String workspaceId) async {
    if (fetchFailure case final failure?) throw failure;
    if (pendingFetch case final pending?) return pending.future;
    return remoteLists;
  }

  @override
  Future<void> pushTogetherLists(
    String workspaceId,
    TogetherListsSnapshot snapshot, {
    required TogetherListsSnapshot shared,
  }) async {
    pushCalls++;
    remoteLists = snapshot;
  }

  @override
  Future<void> addBudget(
    String workspaceId,
    String title,
    int limitPaise,
  ) async {}

  @override
  Future<void> addGoal(
    String workspaceId,
    String title,
    int targetPaise,
  ) async {}

  @override
  Future<void> updateBudget(String id, String title, int limitPaise) async {}

  @override
  Future<void> removeBudget(String id) async {}

  @override
  Future<void> updateGoal(String id, String title, int targetPaise) async {}

  @override
  Future<void> removeGoal(String id) async {}

  @override
  Future<void> cancelInvite(String code) async {}

  @override
  Future<void> contribute(String goalId, int amountPaise) async {}

  @override
  Future<void> createInvite() async {}

  @override
  Future<bool> join(String code) async => true;

  @override
  Future<void> leave() async {}

  @override
  Future<void> publishTotals(
    String workspaceId,
    SharedMonthlyTotals totals, {
    required bool replace,
  }) async {}

  @override
  Future<void> recordExpense(
    TogetherOverview overview, {
    required String title,
    required int amountPaise,
    required bool paidByMe,
    required int shareBps,
  }) async {}

  @override
  Future<void> removeTotals(String workspaceId, String month) async {}

  @override
  Future<void> settle(int expectedPaise, int amountPaise) async {}
}

const _householdBudget = (id: 'house', title: 'Household', limitPaise: 150000);

TogetherOverview _householdFor(String owner, String partner, String name) =>
    TogetherOverview(
      memberId: owner,
      workspaceId: 'ws-1',
      partnerId: partner,
      partnerName: name,
      budgets: const [_householdBudget],
    );

TogetherListsSnapshot _asViewer(
  TogetherListsSnapshot snapshot,
  String owner,
) => TogetherListsSnapshot(
  lists: snapshot.lists,
  members: [
    for (final member in snapshot.members)
      member.copyWith(isMe: member.userId == owner),
  ],
  entries: snapshot.entries,
  entryShares: snapshot.entryShares,
);

void _addDinner(AppController app, AppList list, List<ListMember> participants) {
  expect(
    app.addSplitEntry(
      listId: list.id,
      title: 'Dinner',
      date: DateTime.now(),
      payerMemberId: participants.first.id,
      originalMinor: 100000,
      participants: participants,
    ),
    isNotNull,
  );
}

TogetherListsSnapshot _sharedBill(DateTime date, {String? migratedFrom}) {
  const listId = 'trip';
  const entryId = 'dinner';
  return TogetherListsSnapshot(
    lists: [
      AppList(
        id: listId,
        workspaceId: 'together',
        name: 'Trip',
        type: ListType.split,
        visibility: ListVisibility.together,
        status: migratedFrom == null ? ListStatus.archived : ListStatus.active,
        migratedFrom: migratedFrom,
        createdAt: date,
        updatedAt: date,
      ),
    ],
    members: [
      ListMember(
        id: 'first',
        listId: listId,
        name: 'Leo',
        userId: 'u-me',
        isMe: true,
        joinedAt: date,
      ),
      ListMember(
        id: 'second',
        listId: listId,
        name: 'Asha',
        userId: 'u-partner',
        joinedAt: date,
      ),
    ],
    entries: [
      ListEntry(
        id: entryId,
        listId: listId,
        title: 'Dinner',
        date: date,
        payerMemberId: 'first',
        originalMinor: 60000,
        amountPaise: 60000,
        updatedAt: date,
      ),
    ],
    entryShares: const [
      ListEntryShare(entryId: entryId, memberId: 'first', sharePaise: 20000),
      ListEntryShare(entryId: entryId, memberId: 'second', sharePaise: 40000),
    ],
    payments: [
      ListPayment(
        id: 'settlement',
        listId: listId,
        fromMemberId: 'second',
        toMemberId: 'first',
        amountPaise: 10000,
        date: date,
        updatedAt: date,
      ),
    ],
  );
}

class _FakeShareDeviceServices extends PlatformDeviceServices {
  String? sharedPdfName;
  String? exportedPdfName;
  String? sharedTextBody;

  @override
  Future<bool> shareSplitListPdf({
    required String fileName,
    required ListPdfReport report,
  }) async {
    sharedPdfName = fileName;
    return true;
  }

  @override
  Future<bool> exportSplitListPdf({
    required String fileName,
    required ListPdfReport report,
  }) async {
    exportedPdfName = fileName;
    return true;
  }

  @override
  Future<bool> shareText({
    required String subject,
    required String text,
  }) async {
    sharedTextBody = text;
    return true;
  }
}

void main() {
  setUpAll(() => kUseGoogleFonts = false);
  tearDownAll(() => kUseGoogleFonts = true);

  testWidgets('exact balance follows the bill and only selected shares', (
    tester,
  ) async {
    await _openSplit(tester, _book(), 'Exact');
    final shares = _shares('₹');
    await _typeSplit(tester, shares.first, '600');
    expect(find.text('₹400 left to share'), findsOneWidget);
    await _typeSplit(tester, _splitAmount, '500');
    expect(find.text('₹100 too much'), findsOneWidget);
    expect(tester.widget<TextFormField>(shares.first).controller!.text, '600');
    expect(tester.widget<TextFormField>(shares.last).controller!.text, isEmpty);

    await _typeSplit(tester, _splitAmount, '1000');
    await _typeSplit(tester, shares.last, '200.01');
    expect(find.text('₹199.99 left to share'), findsOneWidget);
    final selected = find.byType(CheckboxListTile).last;
    await _tapSplit(tester, selected);
    expect(find.text('₹400 left to share'), findsOneWidget);
    await _tapSplit(tester, selected);
    expect(find.text('₹199.99 left to share'), findsOneWidget);

    await _typeSplit(tester, shares.last, 'oops');
    expect(find.textContaining('left to share'), findsNothing);
    await _tapSplit(tester, _submitSplit);
    expect(find.textContaining('Enter a valid share for'), findsOneWidget);
    await _typeSplit(tester, shares.last, '');
    expect(find.text('₹400 left to share'), findsOneWidget);
    await _typeSplit(tester, _splitAmount, '');
    expect(find.textContaining('left to share'), findsNothing);
    expect(find.textContaining('too much'), findsNothing);
  });

  testWidgets('Save scrolls to the exact balance and announces it once', (
    tester,
  ) async {
    final announcements = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockDecodedMessageHandler(SystemChannels.accessibility, (
      event,
    ) async {
      if (event case {
        'type': 'announce',
        'data': {'message': final String m},
      }) {
        announcements.add(m);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockDecodedMessageHandler(
        SystemChannels.accessibility,
        null,
      ),
    );
    await _openSplit(tester, _book(), 'Exact', people: 2, textScale: 2);
    final shares = _shares('₹');
    await _typeSplit(tester, shares.first, '600');
    await _typeSplit(tester, shares.last, '200');
    final line = find.text('₹200 left to share');
    expect(tester.widget<Text>(line).style!.color, K.muted);
    expect(announcements, isEmpty);

    await _typeSplit(tester, _splitAmount, '1000');
    await _tapSplit(tester, _submitSplit);
    final errorIcon = find.byIcon(Icons.error_outline_rounded);
    expect(errorIcon, findsOneWidget);
    expect(
      tester.widget<Text>(line).style!.color,
      Theme.of(tester.element(line)).colorScheme.error,
    );
    expect(
      tester.getTopLeft(line).dy,
      greaterThan(tester.getBottomLeft(find.byType(AppBar)).dy),
    );
    expect(
      tester.getBottomLeft(line).dy,
      lessThan(tester.getTopLeft(_submitSplit).dy),
    );
    expect(announcements, ['₹200 left to share']);
    expect(find.byType(SnackBar), findsNothing);

    await _typeSplit(tester, shares.last, '399.99');
    expect(find.text('₹0.01 left to share'), findsOneWidget);
    expect(errorIcon, findsOneWidget);
    expect(announcements, ['₹200 left to share']);
    await _typeSplit(tester, shares.last, '400');
    expect(find.textContaining('left to share'), findsNothing);
    expect(errorIcon, findsNothing);
    await _typeSplit(tester, shares.last, '401');
    expect(tester.widget<Text>(find.text('₹1 too much')).style!.color, K.muted);
    expect(announcements, ['₹200 left to share']);
    await _typeSplit(tester, shares.last, '400');
    await _tapSplit(tester, _submitSplit);
    expect(find.text('Meal'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('percent balance tracks hundredths and requires exactly 100%', (
    tester,
  ) async {
    final app = _book();
    await _openSplit(tester, app, 'Percent');
    final shares = _shares('%');
    for (var i = 0; i < 3; i++) {
      await _typeSplit(tester, shares.at(i), '30');
    }
    expect(find.text('10% left to share'), findsOneWidget);
    expect(find.text('Use equal split'), findsNothing);
    expect(find.text('Split the rest equally'), findsNothing);
    await _tapSplit(tester, _submitSplit);
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);

    await _typeSplit(tester, shares.last, '50');
    expect(find.text('10% too much'), findsOneWidget);
    await _typeSplit(tester, shares.last, '39.9');
    expect(find.text('0.1% left to share'), findsOneWidget);
    await _typeSplit(tester, shares.last, '39.99');
    expect(find.text('0.01% left to share'), findsOneWidget);
    expect(find.text('Use equal split'), findsNothing);
    await _typeSplit(tester, shares.last, '40');
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    await _typeSplit(tester, _splitAmount, '');
    await _typeSplit(tester, shares.last, '39.99');
    expect(find.textContaining('left to share'), findsNothing);
    await _typeSplit(tester, _splitAmount, '1000');
    await _typeSplit(tester, shares.last, 'invalid');
    expect(find.textContaining('left to share'), findsNothing);
    await _tapSplit(tester, _submitSplit);
    expect(
      find.textContaining('Enter a positive percentage for'),
      findsOneWidget,
    );
    await _typeSplit(tester, shares.last, '40');
    await _tapSplit(tester, _submitSplit);
    expect(find.text('Meal'), findsOneWidget);
  });

  for (final (people, share, remainder) in [
    (3, '33.33', '0.01'),
    (6, '16.66', '0.04'),
  ]) {
    testWidgets('rounded percentages offer Equal for $people people', (
      tester,
    ) async {
      await _openSplit(tester, _book(), 'Percent', people: people);
      final shares = _shares('%');
      for (var i = 0; i < people; i++) {
        await _typeSplit(tester, shares.at(i), share);
      }
      expect(find.text('$remainder% left to share'), findsOneWidget);
      await _tapSplit(tester, find.text('Use equal split'));
      expect(
        tester.widget<PillChoices>(find.byType(PillChoices)).selected,
        'Equal',
      );
      expect(shares, findsNothing);
      expect(find.textContaining('left to share'), findsNothing);
      expect(find.text('Use equal split'), findsNothing);
    });
  }

  group('Split UI, Pick from expenses & Lock guards', () {
    testWidgets('a new split list starts with adding people', (tester) async {
      final app = _book();
      addTearDown(app.dispose);
      final list = app.createSplitList(
        name: 'Ooty trip',
        myName: ListMember.unnamedMe,
      );
      await tester.pumpWidget(_wrapApp(app, SplitListScreen(listId: list.id)));
      await tester.pumpAndSettle();
      expect(find.text('Only you so far'), findsOneWidget);
      await tester.tap(find.text('Add people'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Arun',
      );
      final add = find.widgetWithText(FilledButton, 'Add member');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Add people'), findsNothing);
      await tester.tap(find.byTooltip('Add entry'));
      await tester.pumpAndSettle();
      expect(find.text('Me'), findsWidgets);
      expect(find.textContaining('(You)'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    test('the placeholder name never becomes a member name', () {
      final app = AppController(
        repo: InMemoryLedger(),
        profileName: 'there',
        local: true,
      );
      addTearDown(app.dispose);
      expect(app.ownName, isNull);
      expect(
        ListMember(
          id: 'm',
          listId: 'l',
          name: 'Leo',
          isMe: true,
          joinedAt: DateTime(2026, 12, 1),
        ).label,
        'Leo (You)',
      );
      final list = app.createSplitList(name: 'Trip', myName: 'there');
      app.hydrateFromDb(
        visible: true,
        lock: false,
        smsEnabled: false,
        hidden: const {},
        loadedBudgets: const [],
        loadedItems: const [],
        loadedDebts: const [],
        loadedMatched: const {},
        loadedHistory: const [],
        loadedLists: [list],
        loadedListMembers: app.membersForList(list.id),
      );
      expect(app.membersForList(list.id).single.name, 'Me');
    });

    testWidgets(
      'new split entry starts without a default category and requires one',
      (tester) async {
        final app = _book();
        addTearDown(app.dispose);
        final list = app.createSplitList(
          name: 'Flat',
          myName: 'Leo',
          initialMembers: const [(name: 'Arun', upiId: null)],
        );
        await tester.pumpWidget(_wrapApp(app, SplitListScreen(listId: list.id)));
        await tester.pumpAndSettle();

        await _tapSplit(tester, find.byTooltip('Add entry'));
        expect(find.text('Dining out'), findsNothing);
        expect(find.text('Choose category'), findsWidgets);

        await _typeSplit(
          tester,
          find.widgetWithText(TextFormField, 'Title'),
          'Electricity bill',
        );
        await _typeSplit(tester, _splitAmount, '1200');
        await _tapSplit(tester, _submitSplit);
        expect(find.text('Choose a category.'), findsOneWidget);
        expect(app.entriesForList(list.id), isEmpty);

        await _pickSplitCategory(tester, 'Electricity');
        await _tapSplit(tester, _submitSplit);
        expect(app.entriesForList(list.id).single.category, 'Electricity');
      },
    );

    testWidgets('missing payer notice opens the relevant entries', (
      tester,
    ) async {
      final app = _book();
      addTearDown(app.dispose);
      final list = app.createSplitList(name: 'Weekend', myName: 'Leo');
      final members = app.membersForList(list.id);
      for (final (title, payer) in [
        ('Taxi', null),
        ('Hotel', members.single.id),
      ]) {
        final entry = app.addSplitEntry(
          listId: list.id,
          title: title,
          date: DateTime(2026, 12, 16),
          payerMemberId: payer,
          originalMinor: 100000,
          mode: SplitMode.equal,
          participants: members,
        );
        expect(entry, isNotNull);
      }
      await tester.pumpWidget(_wrapApp(app, SplitListScreen(listId: list.id)));
      await tester.pumpAndSettle();
      final review = find.text('Review entries without a payer');
      await tester.ensureVisible(review);
      await tester.tap(review);
      await tester.pumpAndSettle();
      expect(find.text('Taxi'), findsOneWidget);
      expect(find.text('Hotel'), findsNothing);
      expect(find.text('All'), findsOneWidget);
    });

    testWidgets(
      'ListsScreen creates a Split list, opens SplitListScreen, adds entry, and settles',
      (tester) async {
        final app = _book();
        addTearDown(app.dispose);

        await tester.pumpWidget(_wrapApp(app, const ListsScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('New list'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'List name'),
          'Ooty Weekend',
        );
        await tester.tap(find.text('Split').last);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Friends (optional)'),
          'Arun',
        );
        await tester.tap(find.text('Create list'));
        await tester.pumpAndSettle();

        expect(find.byType(SplitListScreen), findsOneWidget);
        expect(find.text('Ooty Weekend'), findsOneWidget);

        // Add an equal ₹1,000 split entry paid by Leo.
        await tester.tap(find.byTooltip('Add entry'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Title'),
          'Homestay',
        );
        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(AmountField, 'Amount'),
            matching: find.byType(TextFormField),
          ),
          '1000',
        );
        await _pickSplitCategory(tester);
        final submitEntry = find.widgetWithText(FilledButton, 'Add entry').last;
        await tester.ensureVisible(submitEntry);
        await tester.tap(submitEntry);
        await tester.pumpAndSettle();

        expect(find.text('Homestay'), findsOneWidget);
        expect(find.text('Owed ₹500'), findsOneWidget);

        // Switch to Settle up and verify suggested transfer.
        await tester.tap(find.text('Settle up'));
        await tester.pumpAndSettle();
        expect(find.text('Suggested transfers'), findsOneWidget);
        await tester.tap(find.text('Record'));
        await tester.pumpAndSettle();
        final savePay = find.widgetWithText(FilledButton, 'Save payment');
        await tester.ensureVisible(savePay);
        await tester.tap(savePay);
        await tester.pumpAndSettle();

        expect(find.text('Everyone is settled up.'), findsOneWidget);

        // Lock list and verify Add entry / Record payment are disabled.
        await tester.tap(find.textContaining('Entries'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Lock list'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Locked'), findsOneWidget);
        expect(
          find.textContaining('List is locked for final settlement'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Pick from expenses enforces 1-to-1 link and updates Leo share in summarize()',
      (tester) async {
        final app = _book();
        addTearDown(app.dispose);
        final day = DateTime(2026, 12, 14);

        app.addTransaction(
          LedgerTransaction(
            id: 'tx-dinner',
            workspaceId: 'me',
            title: 'Saravana Bhavan',
            date: day,
            kind: TransactionKind.expense,
            category: 'Dining out',
            accountLabel: 'HDFC Bank',
            status: RecordStatus.verified,
            postings: const [
              Posting('bank', -90000),
              Posting('expense', 90000),
            ],
          ),
        );

        final list = app.createSplitList(
          name: 'Team Lunch',
          myName: 'Leo',
          initialMembers: const [
            (name: 'Arun', upiId: null),
            (name: 'Divya', upiId: null),
          ],
        );

        await tester.pumpWidget(
          _wrapApp(app, SplitListScreen(listId: list.id)),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Add entry'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Pick from expenses'));
        await tester.tap(find.text('Pick from expenses'));
        await tester.pumpAndSettle();
        expect(find.text('Saravana Bhavan'), findsOneWidget);
        await tester.tap(find.text('Saravana Bhavan'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Linked to personal expense'),
          findsOneWidget,
        );
        final addBtn = find.widgetWithText(FilledButton, 'Add entry').last;
        await tester.ensureVisible(addBtn);
        await tester.tap(addBtn);
        await tester.pumpAndSettle();

        // Personal transaction now counts only Leo's ₹300 share instead of ₹900!
        expect(summarize(app.transactions, day).expensePaise, 30000);
        expect(app.linkedPersonalTransactionIds, contains('tx-dinner'));

        // Reopening Pick from expenses shows Saravana Bhavan as Already linked.
        await tester.tap(find.byTooltip('Add entry'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Pick from expenses'));
        await tester.tap(find.text('Pick from expenses'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Already linked'), findsOneWidget);

        // Deleting the personal transaction clears the Split entry's link cleanly.
        final linkedTx = app.transactions.firstWhere(
          (t) => t.id == 'tx-dinner',
        );
        app.revise(linkedTx, null);
        expect(app.entriesForList(list.id).single.linkedTransactionId, isNull);
      },
    );

    testWidgets(
      'Share sheet shares/downloads Kanakupulla PDF and Kitty pool UI tracks contributions',
      (tester) async {
        final app = _book();
        addTearDown(app.dispose);
        final services = _FakeShareDeviceServices();
        final list = app.createSplitList(
          name: 'Coorg Trek',
          myName: 'Leo',
          initialMembers: const [(name: 'Arun', upiId: null)],
        );

        await tester.pumpWidget(
          BookScope(
            controller: app,
            overrides: [deviceServicesProvider.overrideWithValue(services)],
            child: MaterialApp(
              theme: buildTheme(),
              home: SplitListScreen(listId: list.id),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Share sheet exposes Share PDF, Download PDF, Share settle summary,
        // and uses the kanakupulla-prefixed filename.
        await tester.tap(find.byTooltip('Share or download'));
        await tester.pumpAndSettle();
        expect(find.textContaining('kanakupulla-coorg-trek-'), findsOneWidget);

        await tester.tap(find.text('Share PDF'));
        await tester.pumpAndSettle();
        expect(services.sharedPdfName, startsWith('kanakupulla-coorg-trek-'));
        expect(services.sharedPdfName, endsWith('.pdf'));

        await tester.tap(find.byTooltip('Share or download'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Download PDF'));
        await tester.pumpAndSettle();
        expect(services.exportedPdfName, startsWith('kanakupulla-coorg-trek-'));

        await tester.tap(find.byTooltip('Share or download'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Share settle summary'));
        await tester.pumpAndSettle();
        expect(services.sharedTextBody, contains('Coorg Trek'));

        // Members tab -> Add kitty pool -> pre-populates Trip Kitty with Kitty switch on.
        await tester.tap(find.textContaining('Members'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add kitty pool'));
        await tester.pumpAndSettle();
        expect(find.text('Trip Kitty'), findsOneWidget);
        final saveMember = find.widgetWithText(FilledButton, 'Add member').last;
        await tester.ensureVisible(saveMember);
        await tester.tap(saveMember);
        await tester.pumpAndSettle();

        expect(find.text('Pooled kitty'), findsOneWidget);
        await tester.ensureVisible(find.text('Contribute'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Contribute'));
        await tester.pumpAndSettle();
        expect(find.text('Contribute to kitty'), findsOneWidget);
        await tester.enterText(
          find.descendant(
            of: find.widgetWithText(AmountField, 'Amount'),
            matching: find.byType(TextFormField),
          ),
          '500',
        );
        final saveContribution = find.widgetWithText(
          FilledButton,
          'Save payment',
        );
        await tester.ensureVisible(saveContribution);
        await tester.tap(saveContribution);
        await tester.pumpAndSettle();

        expect(find.textContaining('Contributions: Leo: ₹500'), findsOneWidget);
      },
    );
  });

  group('PlanType.bill -> Split list & Backup / Supabase round-trip', () {
    test('linked PlanType.bill creates a single deterministic ListEntry across repeated executions', () {
      final app = _book();
      addTearDown(app.dispose);
      final due = DateTime(2026, 12, 15);

      final list = app.createSplitList(
        name: 'Flatmates',
        myName: 'Leo',
        initialMembers: const [(name: 'Arun', upiId: null)],
      );
      final bill = PlannerItem(
        id: 'bill-wifi',
        workspace: 'me',
        type: PlanType.bill,
        title: 'ACT Fibernet',
        amount: 120000,
        date: due,
        note: 'Utilities',
        account: 'bank',
        interval: 1,
        anchorDay: 15,
        autoPost: true,
        payment: PlannedPayment(linkedListId: list.id),
      );
      app.saveItem(bill);

      app.recordDueBills(DateTime(2026, 12, 16));
      // Second call / stale-device recording of the same occurrence must NOT duplicate the entry.
      app.recordDueBills(DateTime(2026, 12, 16));
      app.recordPlan(bill);

      final entries = app.entriesForList(list.id);
      expect(entries, hasLength(1));
      expect(entries.single.id, 'plan-bill-wifi-2026-12-15');
      expect(entries.single.amountPaise, 120000);
      expect(app.splitSummary(list.id)!.myNetPaise, 60000);

      // Backup & Supabase payload round-trip preserves linkedListId & Split data.
      final decoded = decodeBook(encodeBook(app), 'Leo');
      addTearDown(decoded.dispose);
      expect(decoded.items.single.linkedListId, list.id);
      expect(decoded.entriesForList(list.id), hasLength(1));
      expect(decoded.transactions.first.split?.mySharePaise, 60000);
    });

    test('SupabaseDbService buildPayload & restoreFromResponse round-trips Phase 2/3 split & repayment fields', () async {
      final app = _book();
      addTearDown(app.dispose);
      final day = DateTime(2026, 12, 16);

      final list = app.createSplitList(
        name: 'Goa',
        currency: 'THB',
        myName: 'Leo',
        initialMembers: const [(name: 'Arun', upiId: 'arun@oksbi')],
      );
      final members = app.membersForList(list.id);
      final me = members.firstWhere((m) => m.isMe);
      final arun = members.firstWhere((m) => !m.isMe);

      app.addSplitEntry(
        listId: list.id,
        title: 'Boat',
        date: day,
        payerMemberId: me.id,
        originalMinor: 100000,
        currencyCode: 'THB',
        rateToInrMicros: 2450000,
        mode: SplitMode.equal,
        participants: members,
      );
      app.recordSplitPayment(
        listId: list.id,
        fromMemberId: arun.id,
        toMemberId: me.id,
        amountPaise: 100000,
        date: day,
        accountId: 'bank',
      );

      final svc = SupabaseDbService('user-1', app);
      final payload = await svc.buildPayload();
      expect(payload['list_members'], hasLength(2));
      expect(payload['list_entries'], hasLength(1));
      expect(payload['list_entry_shares'], hasLength(2));
      expect(payload['list_payments'], hasLength(1));

      final repRow = (payload['transactions'] as List)
          .cast<Map<String, dynamic>>()
          .firstWhere((t) => t['kind'] == 'repayment');
      expect(repRow['settles_list_payment_id'], isNotNull);

      final restoredApp = _book();
      addTearDown(restoredApp.dispose);
      SupabaseDbService('user-1', restoredApp).restoreFromResponse({
        ...payload,
        'meta': payload['meta'],
        'accounts': payload['accounts'],
        'transactions': payload['transactions'],
        'postings': payload['postings'],
        'goals': const [],
        'budgets': const [],
        'planner_items': const [],
        'debts': const [],
      });
      expect(restoredApp.allListMembers, hasLength(2));
      expect(restoredApp.allListEntries, hasLength(1));
      expect(restoredApp.allListPayments, hasLength(1));
      expect(
        restoredApp.transactions.any(
          (t) => t.kind == TransactionKind.repayment,
        ),
        isTrue,
      );
    });
  });

  group('Together Migration 2 & balance parity gate', () {
    testWidgets('Together split forms skip a typed copy of the partner', (
      tester,
    ) async {
      final app = _book();
      addTearDown(app.dispose);
      final leo = _householdFor('u-me', 'u-partner', 'Asha');
      app.openTogetherSpace(leo.workspaceId, overview: leo);
      await tester.pumpWidget(
        _wrapApp(
          app,
          const ListsScreen(
            initialType: ListType.split,
            initialVisibility: ListVisibility.together,
            adding: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Asha is already in.'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'List name'),
        'Trip',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Friends (optional)'),
        ' a sHA , Ravi',
      );
      final create = find.text('Create list');
      await tester.ensureVisible(create);
      await tester.tap(create);
      await tester.pumpAndSettle();
      final list = app.listsFor('together').single;
      expect(app.membersForList(list.id).map((m) => m.name), [
        'Leo',
        'Asha',
        'Ravi',
      ]);

      app.createSplitList(
        name: 'Private trip',
        myName: 'Leo',
        visibility: ListVisibility.private,
        initialMembers: [
          (name: 'Kiran', upiId: 'private@bank'),
          (name: 'Maya', upiId: 'one@bank'),
        ],
      );
      app.createSplitList(
        name: 'Other private trip',
        myName: 'Leo',
        visibility: ListVisibility.private,
        initialMembers: [(name: 'MAYA', upiId: 'two@bank')],
      );
      expect(
        app.knownPeople.firstWhere((p) => p.name.toLowerCase() == 'maya').upiId,
        isNull,
      );
      await tester.tap(find.textContaining('Members'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add member'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'ASHA',
      );
      final add = find.widgetWithText(FilledButton, 'Add member');
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(find.text('Asha is already a member.'), findsOneWidget);
      expect(app.membersForList(list.id), hasLength(3));
      expect(app.addSplitMember(listId: list.id, name: ' a sha '), isNull);
      await tester.enterText(find.widgetWithText(TextFormField, 'Name'), 'Kir');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kiran'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(add);
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(
        app.membersForList(list.id).firstWhere((m) => m.name == 'Kiran').upiId,
        isNull,
      );
    });

    testWidgets('new Together lists count both partners on both phones', (
      tester,
    ) async {
      final first = _book();
      final second = _book();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      final leo = _householdFor('u-me', 'u-partner', 'Asha');
      final asha = _householdFor('u-partner', 'u-me', 'Leo');
      final leoRepo = _FakeTogetherListsRepo(leo);
      await tester.pumpWidget(
        _wrapApp(first, Scaffold(body: OnlineCoupleScreen(repository: leoRepo))),
      );
      await tester.pumpAndSettle();

      final list = first.createSplitList(
        name: 'Trip',
        visibility: ListVisibility.together,
        initialMembers: const [(name: 'Friend', upiId: null)],
      );
      final members = first.membersForList(list.id);
      expect(members.map((m) => m.userId), ['u-me', 'u-partner', null]);
      _addDinner(first, list, members.take(2).toList());
      expect(
        first.addSplitEntry(
          listId: list.id,
          title: 'Snacks',
          date: DateTime.now(),
          payerMemberId: members.first.id,
          originalMinor: 30000,
          participants: members,
        ),
        isNotNull,
      );
      await tester.pumpAndSettle();
      expect(find.text('₹1,200 of ₹1,500'), findsOneWidget);
      expect(find.text('₹300 left'), findsNWidgets(2));

      final ashaRepo = _FakeTogetherListsRepo(asha)
        ..remoteLists = _asViewer(leoRepo.remoteLists, asha.memberId);
      await tester.pumpWidget(_wrapApp(
        second,
        Scaffold(body: OnlineCoupleScreen(key: const ValueKey('asha'), repository: ashaRepo)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('₹1,200 of ₹1,500'), findsOneWidget);
      expect(find.text('₹300 left'), findsNWidgets(2));
      expect(second.splitSummary(list.id)?.myNetPaise, -60000);
    });

    testWidgets('an archived trip can identify an old unlinked member', (
      tester,
    ) async {
      final app = _book();
      addTearDown(app.dispose);
      final leo = _householdFor('u-me', 'u-partner', 'Asha');
      app.openTogetherSpace(leo.workspaceId);
      final list = app.createSplitList(
        name: 'Old trip',
        visibility: ListVisibility.together,
      );
      final other = app.addSplitMember(listId: list.id, name: 'Travel buddy')!;
      // The wire stores the creator's account even on lists created without
      // the overview. Use that synced view for this existing trip.
      final me = app.membersForList(list.id).first;
      expect(app.updateSplitMember(me.copyWith(userId: leo.memberId)), isTrue);
      _addDinner(app, list, app.membersForList(list.id));
      app.archiveAppList(list.id);
      final repo = _FakeTogetherListsRepo(leo)
        ..remoteLists = app.togetherListsSnapshot;
      await tester.pumpWidget(_wrapApp(
        app,
        Scaffold(body: OnlineCoupleScreen(repository: repo)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Total incomplete'), findsOneWidget);
      expect(find.text('Link the missing partner in Old trip.'), findsOneWidget);
      expect(find.textContaining(' left'), findsNothing);
      expect(app.setSplitListLocked(list.id, true), isTrue);
      expect(app.partnerLinkForMember(other), isNull);
      expect(app.setSplitListLocked(list.id, false), isTrue);

      await tester.pumpWidget(_wrapApp(app, SplitListScreen(listId: list.id)));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Members'));
      await tester.pumpAndSettle();
      final editMember = find.byTooltip('Edit member').last;
      await tester.ensureVisible(editMember);
      await tester.tap(editMember);
      await tester.pumpAndSettle();
      await tester.tap(find.text('This is Asha'));
      await tester.pumpAndSettle();

      expect(app.listById(list.id)?.isArchived, isTrue);
      expect(app.membersForList(list.id).last.id, other.id);
      expect(app.membersForList(list.id).last.userId, leo.partnerId);
      final second = _book();
      addTearDown(second.dispose);
      second.replaceTogetherLists(_asViewer(repo.remoteLists, 'u-partner'));
      expect(second.splitSummary(list.id)?.myNetPaise, -50000);

      await tester.pumpWidget(_wrapApp(
        app,
        Scaffold(body: OnlineCoupleScreen(repository: repo)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('₹1,000 of ₹1,500'), findsOneWidget);
      expect(find.text('₹500 left'), findsNWidgets(2));
    });

    test('partner identity survives restart and is cleared on relinking', () {
      final app = _book();
      addTearDown(app.dispose);
      final leo = _householdFor('u-me', 'u-partner', 'Asha');
      app.openTogetherSpace(leo.workspaceId, overview: leo);
      final reopened = _book();
      addTearDown(reopened.dispose);
      reopened.hydrateFromDb(
        visible: true,
        lock: false,
        smsEnabled: false,
        hidden: const {},
        loadedBudgets: const [],
        loadedItems: const [],
        loadedDebts: const [],
        loadedMatched: const {},
        loadedHistory: const [],
        togetherLists: app.togetherListsState,
      );
      expect(reopened.linked, isTrue);
      final offline = reopened.createSplitList(
        name: 'Before first refresh',
        visibility: ListVisibility.together,
      );
      expect(reopened.membersForList(offline.id).map((m) => (m.name, m.userId)), [
        ('Me', 'u-me'),
        ('Asha', 'u-partner'),
      ]);

      app.openTogetherSpace(null);
      expect(app.linked, isFalse);
      expect(app.togetherListsState, isNull);
      app.openTogetherSpace('ws-2');
      expect(app.togetherListsState, {'space': 'ws-2'});
      final unknown = app.createSplitList(
        name: 'Unknown partner',
        visibility: ListVisibility.together,
      );
      expect(app.membersForList(unknown.id).single.userId, isNull);

      app.openTogetherSpace('ws-2', overview: TogetherOverview(
        memberId: 'u-me',
        workspaceId: 'ws-2',
        partnerId: 'new-partner',
      ));
      final fresh = app.createSplitList(
        name: 'New partner',
        visibility: ListVisibility.together,
      );
      expect(app.membersForList(fresh.id).map((m) => m.userId), [
        'u-me',
        'new-partner',
      ]);
      expect(app.membersForList(fresh.id).last.name, 'Partner');
      expect(app.addSplitMember(
        listId: fresh.id, name: 'Duplicate', userId: 'new-partner',
      ), isNull);
    });

    test('old saved Together state without identities still loads', () {
      final app = _book();
      addTearDown(app.dispose);
      app.hydrateFromDb(
        visible: true,
        lock: false,
        smsEnabled: false,
        hidden: const {},
        loadedBudgets: const [],
        loadedItems: const [],
        loadedDebts: const [],
        loadedMatched: const {},
        loadedHistory: const [],
        togetherLists: const {'space': 'ws-1'},
      );
      expect(app.togetherListsState, {'space': 'ws-1'});
      expect(app.newTogetherSplitPartnerName, isNull);
    });

    test('a settlement changes the split balance but not budget spending', () {
      final app = _book();
      addTearDown(app.dispose);
      final now = DateTime(2026, 12, 10);
      app.replaceTogetherLists(_sharedBill(now));

      expect(app.splitSummary('trip')?.myNetPaise, 30000);
      expect(
        app.togetherBudgetSpendingIn(
          now,
          memberId: 'u-me',
          partnerId: 'u-partner',
        ),
        (spentPaise: 60000, incomplete: false, unlinkedListName: null),
      );
    });

    test('migrateLegacyTogetherSplits enforces 0-paisa parity and rolls back on mismatch', () {
      final app = _book(linked: true);
      addTearDown(app.dispose);

      final expenses = [
        SharedExpense(
          title: 'Nov Rent',
          date: DateTime(2026, 11, 5),
          amountPaise: 200000,
          ownerId: 'u-me',
          payerId: 'u-me',
          ownerShareBps: 5000,
        ),
        SharedExpense(
          title: 'Dec Groceries',
          date: DateTime(2026, 12, 10),
          amountPaise: 90001,
          ownerId: 'u-partner',
          payerId: 'u-partner',
          ownerShareBps: 3333,
        ),
      ];
      const repayments = [(payerId: 'u-partner', amountPaise: 25000)];
      final expectedBalance =
          expenses.fold<int>(0, (s, e) => s + e.balanceFor('u-me')) +
          repayments.fold<int>(0, (s, r) => s - r.amountPaise);

      // Mismatched legacy balance triggers rollback & error.
      final bad = app.migrateLegacyTogetherSplits(
        myUserId: 'u-me',
        myName: 'Leo',
        partnerUserId: 'u-partner',
        partnerName: 'Asha',
        expenses: expenses,
        repayments: repayments,
        expectedLegacyBalancePaise: expectedBalance + 1,
      );
      expect(bad.migrated, isFalse);
      expect(bad.error, isNotNull);
      expect(app.listsFor('together'), isEmpty);

      // Exact balance succeeds and is idempotent.
      final ok = app.migrateLegacyTogetherSplits(
        myUserId: 'u-me',
        myName: 'Leo',
        partnerUserId: 'u-partner',
        partnerName: 'Asha',
        expenses: expenses,
        repayments: repayments,
        expectedLegacyBalancePaise: expectedBalance,
      );
      expect(ok.migrated, isTrue);
      expect(ok.migratedBalancePaise, expectedBalance);
      expect(ok.lists.map((l) => l.name), [
        'Together · Nov 2026',
        'Together · Dec 2026',
      ]);
      expect(app.togetherSplitNetPaise, expectedBalance);

      final repeat = app.migrateLegacyTogetherSplits(
        myUserId: 'u-me',
        myName: 'Leo',
        partnerUserId: 'u-partner',
        partnerName: 'Asha',
        expenses: expenses,
        repayments: repayments,
        expectedLegacyBalancePaise: expectedBalance,
      );
      expect(repeat.migrated, isTrue);
      expect(app.listsFor('together'), hasLength(2));
    });

    testWidgets(
      'migrated spending counts once after the parity check',
      (tester) async {
        final app = _book();
        addTearDown(app.dispose);
        final overview = TogetherOverview(
          memberId: 'u-me',
          workspaceId: 'ws-1',
          partnerId: 'u-partner',
          partnerName: 'Asha',
          linkedAt: DateTime(2026, 12, 1),
          expenses: [
            SharedExpense(
              title: 'Dinner',
              date: DateTime.now(),
              amountPaise: 100000,
              ownerId: 'u-me',
              payerId: 'u-me',
              ownerShareBps: 5000,
            ),
          ],
          budgets: const [_householdBudget],
        );
        final repo = _FakeTogetherListsRepo(overview);

        await tester.pumpWidget(
          _wrapApp(
            app,
            Scaffold(body: OnlineCoupleScreen(repository: repo)),
            together: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(repo.pushCalls, 1);
        expect(find.text('1 active'), findsOneWidget);
        expect(find.text('Shared split lists'), findsWidgets);
        expect(find.text('Asha owes you'), findsOneWidget);
        expect(find.text('₹500 left'), findsNWidgets(2));
        expect(find.text('₹1,000 of ₹1,500'), findsOneWidget);
        // Legacy add/settlement controls are retired once Migration 2 parity passes.
        expect(find.text('Record settlement'), findsNothing);
        expect(find.text('Add shared expense'), findsNothing);
      },
    );

    testWidgets('archived list shares count and survive a failed refresh', (
      tester,
    ) async {
      final app = _book();
      addTearDown(app.dispose);
      final repo = _FakeTogetherListsRepo(
        TogetherOverview(
          memberId: 'u-me',
          workspaceId: 'ws-1',
          partnerId: 'u-partner',
          budgets: const [_householdBudget],
        ),
      )..remoteLists = _sharedBill(DateTime.now());

      await tester.pumpWidget(
        _wrapApp(app, Scaffold(body: OnlineCoupleScreen(repository: repo))),
      );
      await tester.pumpAndSettle();

      expect(app.listsFor('together').single.isArchived, isTrue);
      expect(find.text('₹600 of ₹1,500'), findsOneWidget);
      expect(find.text('₹900 left'), findsNWidgets(2));

      repo.fetchFailure = const TogetherFailure('Lists unavailable');
      await tester.tap(find.byTooltip('Refresh shared space'));
      await tester.pumpAndSettle();
      expect(find.text('Lists unavailable'), findsOneWidget);
      expect(find.text('₹600 of ₹1,500'), findsOneWidget);
      expect(find.text('₹900 left'), findsNWidgets(2));
    });

    testWidgets('failed migration shows legacy spending as incomplete', (
      tester,
    ) async {
      final app = _book();
      addTearDown(app.dispose);
      final now = DateTime.now();
      final month = isoMonth(now).substring(0, 7);
      final repo = _FakeTogetherListsRepo(
        TogetherOverview(
          memberId: 'u-me',
          workspaceId: 'ws-1',
          partnerId: 'u-partner',
          budgets: const [_householdBudget],
          expenses: [
            SharedExpense(
              title: 'Legacy bill',
              date: now,
              amountPaise: 100000,
              ownerId: 'u-me',
              payerId: 'u-me',
              ownerShareBps: 5000,
            ),
          ],
        ),
      )..remoteLists = _sharedBill(now, migratedFrom: 'together_split:$month');

      await tester.pumpWidget(
        _wrapApp(app, Scaffold(body: OnlineCoupleScreen(repository: repo))),
      );
      await tester.pumpAndSettle();

      expect(repo.pushCalls, 0);
      expect(find.text('Total incomplete'), findsOneWidget);
      expect(find.text('₹1,000 of ₹1,500'), findsOneWidget);
      expect(find.textContaining(' left'), findsNothing);
      expect(find.textContaining('Over ₹'), findsNothing);
    });

    testWidgets('waiting for the first lists and offline show no spending', (
      tester,
    ) async {
      final app = _book();
      addTearDown(app.dispose);
      final fetch = Completer<TogetherListsSnapshot>();
      final repo = _FakeTogetherListsRepo(
        TogetherOverview(
          memberId: 'u-me',
          workspaceId: 'ws-1',
          partnerId: 'u-partner',
          budgets: const [_householdBudget],
        ),
      )..pendingFetch = fetch;

      await tester.pumpWidget(
        _wrapApp(app, Scaffold(body: OnlineCoupleScreen(repository: repo))),
      );
      await tester.pump();

      expect(find.text('Waiting for lists'), findsOneWidget);
      expect(find.text('₹0 of ₹1,500'), findsNothing);
      expect(find.textContaining(' left'), findsNothing);

      fetch.completeError(const TogetherFailure('Lists unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('Waiting for lists'), findsOneWidget);
      expect(find.text('Total incomplete'), findsNothing);
      expect(find.text('₹0 of ₹1,500'), findsNothing);
      expect(find.textContaining(' left'), findsNothing);
    });
  });
}
