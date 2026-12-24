import 'package:finance_app/ui/screens/online_couple/shared_amount_form.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'shared expenses require a name and amount and preserve the selected payer',
    (tester) async {
      kUseGoogleFonts = false;
      SharedAmount? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => saved = await showSharedAmountForm(
                  context,
                  SharedEntry.expense,
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share expense'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      expect(find.text('Enter a positive amount'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).first, 'Groceries');
      await tester.enterText(find.byType(TextFormField).last, '250.50');
      await tester.ensureVisible(find.text('Paid by partner'));
      await tester.tap(find.text('Paid by partner'));
      await tester.tap(find.text('Share expense'));
      await tester.pumpAndSettle();
      expect(saved, (
        name: 'Groceries',
        paise: 25050,
        paidByMe: false,
        shareBps: 5000,
      ));
    },
  );

  testWidgets('quick split presets update the split share percentage', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    SharedAmount? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => saved = await showSharedAmountForm(
                context,
                SharedEntry.expense,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Internet');
    await tester.enterText(find.byType(TextFormField).last, '1000');
    await tester.tap(find.text('100% yours'));
    await tester.pumpAndSettle();
    expect(find.text('Your share 100%'), findsOneWidget);
    await tester.tap(find.text('Share expense'));
    await tester.pumpAndSettle();
    expect(saved?.shareBps, 10000);
  });
}
