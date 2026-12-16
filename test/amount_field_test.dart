import 'package:finance_app/domain/money.dart';
import 'package:finance_app/ui/common/amount_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('groupAmountText', () {
    test('groups whole rupees in Indian style', () {
      expect(groupAmountText('1250000'), '12,50,000');
      expect(groupAmountText('999'), '999');
      expect(groupAmountText('100000'), '1,00,000');
    });

    test('keeps up to two decimals and adds a zero before a leading dot', () {
      expect(groupAmountText('1250000.5'), '12,50,000.5');
      expect(groupAmountText('.5'), '0.5');
      expect(groupAmountText(''), '');
    });

    test('rejects text that is not an amount', () {
      expect(groupAmountText('1.234'), isNull);
      expect(groupAmountText('12a'), isNull);
      expect(groupAmountText('1234567890'), isNull);
    });
  });

  group('amountWordsFor', () {
    test('is empty for blank or unparseable input', () {
      expect(amountWordsFor(''), isNull);
      expect(amountWordsFor('abc'), isNull);
    });

    test('capitalises the words for a typed amount', () {
      final words = amountWordsFor('2500');
      expect(words, isNotNull);
      expect(words![0], words[0].toUpperCase());
      expect(words, rupeesInWords(250000).replaceRange(0, 1, words[0]));
    });

    test('treats a trailing dot as an in-progress amount', () {
      expect(amountWordsFor('25.'), amountWordsFor('25'));
    });
  });

  group('IndianAmountFormatter', () {
    TextEditingValue type(String text, {TextEditingValue? from}) =>
        const IndianAmountFormatter().formatEditUpdate(
          from ?? TextEditingValue.empty,
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );

    test('groups as the user types and keeps the cursor at the end', () {
      final value = type('1250000');
      expect(value.text, '12,50,000');
      expect(value.selection.extentOffset, value.text.length);
    });

    test('keeps text it cannot group so the validator can report it', () {
      final value = type('0.555');
      expect(value.text, '0.555');
    });
  });

  group('AmountField widget', () {
    setUp(() => TestWidgetsFlutterBinding.ensureInitialized());

    testWidgets('groups digits and shows the words below the field', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(
            body: AmountField(labelText: 'Amount', controller: controller),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '1250000');
      await tester.pump();

      expect(controller.text, '12,50,000');
      expect(find.text(amountWordsFor('1250000')!), findsOneWidget);
    });

    testWidgets('leaves non-rupee amounts ungrouped without a prefix', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AmountField(
              labelText: 'Weight',
              controller: controller,
              rupees: false,
            ),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField), '1250000');
      await tester.pump();

      expect(controller.text, '1250000');
      expect(find.text('₹ '), findsNothing);
    });

    testWidgets('groups an initial value supplied through initialValue', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AmountField(labelText: 'Amount', initialValue: '250000'),
          ),
        ),
      );

      expect(find.text('2,50,000'), findsOneWidget);
    });
  });

  test('positiveRupees rejects zero and blanks with the given message', () {
    final check = positiveRupees('Enter a positive amount');
    expect(check(''), 'Enter a positive amount');
    expect(check('0'), 'Enter a positive amount');
    expect(check('10'), isNull);
  });
}
