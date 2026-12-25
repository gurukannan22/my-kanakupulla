import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/contact_picker.dart';
import 'package:finance_app/ui/common/name_suggestions.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/lists/lists_screen.dart';
import 'package:finance_app/ui/screens/lists/split_list_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeContactDeviceServices extends PlatformDeviceServices {
  _FakeContactDeviceServices({this.grants = true});

  /// Whether access is allowed already, and what the owner answers if asked.
  bool allowed = false, grants;
  int asked = 0;

  @override
  Future<ContactDirectory> readContacts({bool ask = true}) async {
    if (!allowed && ask) {
      asked++;
      allowed = grants;
    }
    return allowed
        ? (contacts: _sampleContacts, denied: false)
        : (contacts: const <DeviceContact>[], denied: true);
  }
}

const _sampleContacts = <DeviceContact>[
  (name: 'Arun Kumar', phone: '+91 98765 43210'),
  (name: 'Divya S', phone: '+91 91234 56789'),
  (name: 'Karthik Raja', phone: '+91 99887 76655'),
  (name: 'Meera Nair', phone: null),
];

AppController _book() {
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
        id: 'cash',
        name: 'Cash',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 50000,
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
  return AppController(repo: repo, profileName: 'Leo', local: true);
}

Widget _wrap(AppController app, Widget child, DeviceServices services) =>
    BookScope(
      controller: app,
      overrides: [deviceServicesProvider.overrideWithValue(services)],
      child: MaterialApp(theme: buildTheme(), home: child),
    );

void main() {
  setUpAll(() => kUseGoogleFonts = false);
  tearDownAll(() => kUseGoogleFonts = true);

  setUp(ContactSuggestions.forgetRefusal);

  test('addNames trims and leaves out blanks and repeats', () {
    expect(addNames(['Arun'], [' divya ', 'ARUN', '', 'Meera']), [
      'Arun',
      'divya',
      'Meera',
    ]);
  });

  testWidgets(
    'ListsScreen and SplitListScreen search and select contacts (single & multi)',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = _book();
      addTearDown(app.dispose);
      final services = _FakeContactDeviceServices();

      await tester.pumpWidget(_wrap(app, const ListsScreen(), services));
      await tester.pumpAndSettle();

      await tester.tap(find.text('New list'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'List name'),
        'Coorg Trip',
      );
      await tester.tap(find.text('Split').last);
      await tester.pumpAndSettle();

      // Open searchable multi-select contacts sheet for friends.
      await tester.tap(find.byTooltip('Add from contacts'));
      await tester.pumpAndSettle();

      final search = find.byKey(const ValueKey('contact-picker-search'));
      expect(search, findsOneWidget);

      // Search by name and pick Arun Kumar.
      await tester.enterText(search, 'arun');
      await tester.pumpAndSettle();
      expect(find.text('Arun Kumar'), findsOneWidget);
      expect(find.text('Divya S'), findsNothing);
      await tester.tap(find.text('Arun Kumar'));
      await tester.pumpAndSettle();

      // Clear search, pick Meera Nair as well, then confirm Add (2).
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meera Nair'));
      await tester.pumpAndSettle();
      expect(find.text('Add (2)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('contact-picker-confirm')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Arun Kumar'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Meera Nair'), findsOneWidget);

      await tester.tap(find.text('Create list'));
      await tester.pumpAndSettle();
      expect(find.byType(SplitListScreen), findsOneWidget);

      // Members tab -> Add from contacts (multi-select, marks already-added).
      await tester.tap(find.textContaining('Members'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add from contacts'));
      await tester.pumpAndSettle();
      expect(find.text('Added'), findsNWidgets(2));

      // Search by phone digits to find Divya S.
      await tester.enterText(
        find.byKey(const ValueKey('contact-picker-search')),
        '91234',
      );
      await tester.pumpAndSettle();
      expect(find.text('Divya S'), findsOneWidget);
      expect(find.text('Karthik Raja'), findsNothing);
      await tester.tap(find.text('Divya S'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('contact-picker-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Divya S'), findsOneWidget);

      // Single-select contact search inside Add member sheet (plus custom query).
      await tester.tap(find.byTooltip('Add member'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Choose from contacts'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('contact-picker-search')),
        'karthik',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Karthik Raja'));
      await tester.pumpAndSettle();
      expect(find.text('Karthik Raja'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add member').last);
      await tester.pumpAndSettle();
      expect(find.text('Karthik Raja'), findsOneWidget);

      // Permission denied shows snackbar fallback.
      services
        ..allowed = false
        ..grants = false;
      await tester.tap(find.byTooltip('Add member'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Choose from contacts'));
      await tester.pumpAndSettle();
      expect(
        find.text('Contacts access is off. Type the name instead.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('the debt form searches and selects contacts', (tester) async {
    final app = _book();
    addTearDown(app.dispose);
    final services = _FakeContactDeviceServices();

    // DebtFormPage searches by phone number and picks Arun Kumar.
    await tester.pumpWidget(
      _wrap(app, const DebtFormPage(kind: DebtKind.lent), services),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose from contacts'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('contact-picker-search')),
      '98765',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arun Kumar'));
    await tester.pumpAndSettle();
    expect(find.text('Arun Kumar'), findsWidgets);
  });

  Future<void> type(WidgetTester tester, Finder field, String text) async {
    await tester.tap(field);
    await tester.pumpAndSettle();
    await tester.enterText(field, text);
    await tester.pumpAndSettle();
  }

  Future<Finder> newSplit(
    WidgetTester tester,
    AppController app,
    DeviceServices services,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(app, const ListsScreen(), services));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New list'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'List name'),
      'Coorg trip',
    );
    await tester.tap(find.text('Split').last);
    await tester.pumpAndSettle();
    return find.widgetWithText(TextField, 'Friends (optional)');
  }

  List<String> members(AppController app) => [
    for (final m in app.membersForList(app.allLists.single.id))
      if (!m.isMe) m.name,
  ];

  testWidgets('typing a friend offers contacts without opening the list', (
    tester,
  ) async {
    final app = _book();
    addTearDown(app.dispose);
    final services = _FakeContactDeviceServices();
    final field = await newSplit(tester, app, services);
    expect(services.asked, 0, reason: 'asked only when the field is used');

    await type(tester, field, 'ku');
    expect(services.asked, 1);
    expect(find.text('Arun Kumar'), findsOneWidget);
    expect(find.text('+91 98765 43210'), findsOneWidget);
    expect(find.text('Divya S'), findsNothing);
    await tester.tap(find.text('Arun Kumar'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputChip, 'Arun Kumar'), findsOneWidget);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);

    // Chosen people are not offered again, and a number finds a person too.
    await type(tester, field, 'arun');
    expect(find.text('+91 98765 43210'), findsNothing);
    await type(tester, field, '91234');
    await tester.tap(find.text('Divya S'));
    await tester.pumpAndSettle();

    // A comma adds a name, a repeat is left out, and what is still being
    // typed is saved with the list.
    await type(tester, field, 'Ravi, arun kumar, Sana');
    expect(find.widgetWithText(InputChip, 'Ravi'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Divya S'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create list'));
    await tester.pumpAndSettle();
    expect(members(app), ['Arun Kumar', 'Ravi', 'Sana']);
  });

  testWidgets('names can be typed when contacts are refused', (tester) async {
    final app = _book();
    addTearDown(app.dispose);
    final services = _FakeContactDeviceServices(grants: false);
    final field = await newSplit(tester, app, services);
    await type(tester, field, 'Arun');
    expect(find.text('Arun Kumar'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.text('Add “Arun”'));
    await tester.pumpAndSettle();
    await type(tester, field, 'Divya');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Create list'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create list'));
    await tester.pumpAndSettle();
    expect(members(app), ['Arun', 'Divya']);

    // A refusal holds: the next field does not ask again.
    await tester.tap(find.textContaining('Members'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add member'));
    await tester.pumpAndSettle();
    expect(services.asked, 1);
  });

  testWidgets('a member is completed from earlier lists and contacts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = _book();
    addTearDown(app.dispose);
    app.createSplitList(
      name: 'Old trip',
      visibility: ListVisibility.private,
      myName: 'Leo',
      initialMembers: [(name: 'Karan', upiId: 'karan@okaxis')],
    );
    final list = app.createSplitList(
      name: 'New trip',
      visibility: ListVisibility.private,
      myName: 'Leo',
      initialMembers: [(name: 'Meera Nair', upiId: null)],
    );
    await tester.pumpWidget(
      _wrap(
        app,
        SplitListScreen(listId: list.id),
        _FakeContactDeviceServices(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Members'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add member'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Name');

    // Two people here with one name could not be told apart.
    await tester.enterText(name, 'meera nair');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add member').last);
    await tester.pumpAndSettle();
    expect(find.text('Someone here already has this name'), findsOneWidget);

    await tester.enterText(name, 'kar');
    await tester.pumpAndSettle();
    expect(find.text('Karthik Raja'), findsOneWidget);
    await tester.tap(find.text('Karan'));
    await tester.pumpAndSettle();
    expect(find.text('Karthik Raja'), findsNothing);
    expect(find.text('karan@okaxis'), findsOneWidget);
    await tester.ensureVisible(
      find.widgetWithText(FilledButton, 'Add member').last,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add member').last);
    await tester.pumpAndSettle();
    expect(app.membersForList(list.id).last.upiId, 'karan@okaxis');
  });

  testWidgets('a note offers earlier notes and never asks for contacts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = _book();
    addTearDown(app.dispose);
    app.addTransaction(
      LedgerTransaction(
        id: 'old',
        workspaceId: 'me',
        title: 'Metro card',
        date: DateTime(2026, 12, 16),
        kind: TransactionKind.expense,
        category: 'Public transport',
        accountLabel: 'HDFC Bank',
        status: RecordStatus.verified,
        postings: const [Posting('bank', -10000), Posting('expense', 10000)],
      ),
    );
    final services = _FakeContactDeviceServices();
    await tester.pumpWidget(
      _wrap(app, const EntryFormScreen(entry: EntryKind.expense), services),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add a note'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Choose from contacts'), findsNothing);
    final note = find.widgetWithText(TextField, 'Note');
    await type(tester, note, 'me');
    expect(find.widgetWithText(ActionChip, 'Metro card'), findsOneWidget);
    expect(find.text('Meera Nair'), findsNothing);
    expect(services.asked, 0);

    // Once allowed, for a split list say, people are offered here too.
    services.allowed = true;
    await type(tester, note, 'mee');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ActionChip, 'Meera Nair'), findsOneWidget);
    await type(tester, note, 'met');
    final chip = find.widgetWithText(ActionChip, 'Metro card');
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('Metro card'), findsWidgets);
    expect(chip, findsNothing);
    expect(find.text('Public transport'), findsWidgets);
  });
}
