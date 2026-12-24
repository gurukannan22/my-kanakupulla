import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/contact_picker.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/lists/lists_screen.dart';
import 'package:finance_app/ui/screens/lists/split_list_screen.dart';
import 'package:finance_app/ui/screens/record_editor/record_editor.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeContactDeviceServices extends PlatformDeviceServices {
  _FakeContactDeviceServices(this.responses);

  final List<ContactDirectory> responses;
  int _index = 0;

  @override
  Future<ContactDirectory> readContacts() async {
    if (_index >= responses.length) {
      return (contacts: const <DeviceContact>[], denied: false);
    }
    return responses[_index++];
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

  test('appendContactName and appendContactNames deduplicate', () {
    expect(appendContactName('', 'Arun'), 'Arun');
    expect(appendContactName('Arun', 'Divya'), 'Arun, Divya');
    expect(appendContactName('Arun, Divya', 'arun'), 'Arun, Divya');
    expect(
      appendContactNames('Arun', ['divya', 'ARUN', 'Meera']),
      'Arun, divya, Meera',
    );
    expect(parseCommaNames(' Arun , , Divya '), ['Arun', 'Divya']);
  });

  testWidgets(
    'ListsScreen and SplitListScreen search and select contacts (single & multi)',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = _book();
      addTearDown(app.dispose);
      final services = _FakeContactDeviceServices([
        (contacts: _sampleContacts, denied: false),
        (contacts: _sampleContacts, denied: false),
        (contacts: _sampleContacts, denied: false),
        (contacts: const <DeviceContact>[], denied: true),
      ]);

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
      expect(find.text('Arun Kumar, Meera Nair'), findsOneWidget);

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

  testWidgets(
    'DebtFormPage, EntryFormScreen, and RecordEditor search and select contacts',
    (tester) async {
      final app = _book();
      addTearDown(app.dispose);
      final services = _FakeContactDeviceServices([
        (contacts: _sampleContacts, denied: false),
        (contacts: _sampleContacts, denied: false),
        (contacts: _sampleContacts, denied: false),
      ]);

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

      // EntryFormScreen searches and picks Meera Nair as payee/payer.
      await tester.pumpWidget(
        _wrap(app, const EntryFormScreen(entry: EntryKind.repayment), services),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byTooltip('More record details'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More record details'));
      await tester.pumpAndSettle();

      final contactBtn = find.byTooltip('Choose from contacts');
      await tester.ensureVisible(contactBtn);
      await tester.pumpAndSettle();
      await tester.tap(contactBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('contact-picker-search')),
        'meera',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Meera Nair'));
      await tester.pumpAndSettle();
      expect(find.text('Meera Nair'), findsWidgets);

      // RecordEditor allows choosing a searched custom contact name ("Use ...").
      final tx = LedgerTransaction(
        id: 'tx-edit',
        workspaceId: 'me',
        title: 'Old Note',
        date: DateTime(2026, 12, 16),
        kind: TransactionKind.expense,
        category: 'Other',
        accountLabel: 'HDFC Bank',
        status: RecordStatus.verified,
        postings: const [Posting('bank', -10000), Posting('expense', 10000)],
      );
      app.addTransaction(tx);

      await tester.pumpWidget(_wrap(app, RecordEditor(tx), services));
      await tester.pumpAndSettle();
      final editContactBtn = find.byTooltip('Choose from contacts');
      await tester.ensureVisible(editContactBtn);
      await tester.pumpAndSettle();
      await tester.tap(editContactBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('contact-picker-search')),
        'Vikram',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use “Vikram”'));
      await tester.pumpAndSettle();
      expect(find.text('Vikram'), findsWidgets);
    },
  );
}
