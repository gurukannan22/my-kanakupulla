import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/account_type_field.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/common/calendar_date_field.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'small card form billing day is cancellable, clearable and saved',
    (tester) async {
      kUseGoogleFonts = false;
      tester.view.physicalSize = const Size(320, 650);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(1.6)),
              child: child!,
            ),
            home: const AddAccountScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byType(AccountTypeField));
      await tap(tester, find.text('Credit card').last);
      await tester.enterText(find.byType(TextFormField).first, 'Card fixture');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      await tap(tester, find.text('Choose day'));
      final day31 = find.byKey(const ValueKey('billing-day-31'));
      await tap(tester, day31);
      expect(find.text('Day 31 each month'), findsOneWidget);

      await tap(tester, find.text('Day 31 each month'));
      await tap(tester, find.widgetWithText(TextButton, 'Cancel'));
      expect(find.text('Day 31 each month'), findsOneWidget);

      await tap(tester, find.byTooltip('Clear billing cycle day'));
      expect(find.text('Choose day'), findsOneWidget);
      await tap(tester, find.text('Choose day'));
      await tap(tester, find.byKey(const ValueKey('billing-day-17')));

      final billDue = find.widgetWithText(
        CalendarDateField,
        'Next payment due',
      );
      await tap(
        tester,
        find.descendant(of: billDue, matching: find.text('Choose date')),
      );
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
      expect(app.accounts.last.cardDetails?.billingDay, 17);
      expect(app.accounts.last.cardDetails?.paymentDue, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('outlined date field keeps the year and can clear it', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    DateTime? date = DateTime(2027, 1, 13);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, setState) => Padding(
              padding: const EdgeInsets.all(20),
              child: CalendarDateField(
                label: 'Target date',
                value: date,
                onSelected: (value) => setState(() => date = value),
                onClear: () => setState(() => date = null),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Jan 13, 2027'), findsOneWidget);
    await tap(tester, find.text('Jan 13, 2027'));
    await tap(tester, find.widgetWithText(TextButton, 'OK'));
    expect(date, DateTime(2027, 1, 13));
    await tap(tester, find.byTooltip('Clear target date'));
    expect(date, isNull);
    expect(find.text('Choose date'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
