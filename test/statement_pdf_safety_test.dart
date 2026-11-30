import 'package:finance_app/data/statements.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('text PDF keeps unambiguous expense and income signs', () {
    final rows = parsePdfText(
      'Statement\n2026-11-30 Coffee order 23 -499.00\n'
      '2026-11-30 Refund +499.00\n2026-11-30 Interest 16.25',
    );
    expect(rows.map((row) => row.signed), [-49900, 49900, 1625]);
    expect(rows.first.description, 'Coffee order 23');
  });

  test('running balance or a second amount blocks the entire preview', () {
    for (final row in [
      '2026-11-30 Coffee -499.00 9501.00',
      '2026-11-30 Coffee 499.00 9501.00',
      '2026-11-30 Coffee 499 9501',
      '2026-11-30 Refund +499 +9501',
      '2026-11-30 Coffee 1,499 9,501',
      '2026-11-30 Coffee -499.00 -9501.00',
      '2026-11-30 Coffee ₹499.00 9501.00',
      '2026-11-30 Coffee 499 DR 9501.00',
      'Date Description Debit Credit Balance',
      'Running Balance',
    ]) {
      expect(
        () => parsePdfText('2026-11-18 Lunch -12.50\n$row'),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'reason',
            contains('single clear amount'),
          ),
        ),
        reason: row,
      );
    }
  });
}
