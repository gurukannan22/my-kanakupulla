import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('skipping record selection does not request contacts', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    const contacts = MethodChannel('flutter_contacts');
    final calls = <String>[];
    final messages =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messages.setMockMethodCallHandler(contacts, (call) async {
      calls.add(call.method);
      return 'denied';
    });
    addTearDown(() => messages.setMockMethodCallHandler(contacts, null));

    await tester.pumpWidget(
      FinanceApp(controller: app, services: const PlatformDeviceServices()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NavigationDestination, 'Plan'));
    await tester.pumpAndSettle();
    final debts = find.text('Debts and loans');
    await tester.scrollUntilVisible(
      debts,
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await Scrollable.ensureVisible(tester.element(debts), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(debts);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add a debt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No, skip'));
    await tester.pumpAndSettle();

    expect(calls, isEmpty);
    expect(find.byType(DebtFormPage), findsOneWidget);
    expect(
      find.text('Contacts access is off. Type the name instead.'),
      findsNothing,
    );
    final name = find.byType(TextField).first;
    await tester.enterText(name, 'Sample person');
    await tester.pumpAndSettle();
    expect(find.text('Sample person'), findsOneWidget);
    // Typing a name asks once, quietly. A refusal leaves a plain field.
    expect(calls, ['permissions.request']);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Choose from contacts'));
    await tester.pumpAndSettle();
    expect(calls, ['permissions.request', 'permissions.request']);
    expect(find.text('Sample person'), findsOneWidget);
    expect(
      find.text('Contacts access is off. Type the name instead.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
