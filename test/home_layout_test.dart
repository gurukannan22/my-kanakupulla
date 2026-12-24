import 'package:finance_app/ui/screens/home/home_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no saved order keeps the default Home order', () {
    expect(orderedHomeSections(const []), homeSectionTitles.keys.toList());
  });

  test('saved order is kept and unknown or repeated keys drop out', () {
    final order = orderedHomeSections(const [
      'Monthly summary',
      'Old card',
      'Accounts',
      'Monthly summary',
    ]);
    expect(
      order.indexOf('Monthly summary'),
      lessThan(order.indexOf('Accounts')),
    );
    expect(order, isNot(contains('Old card')));
    expect(order.toSet(), homeSectionTitles.keys.toSet());
    expect(order.length, homeSectionTitles.length);
  });

  test('a section missing from an older saved order keeps its place', () {
    final saved = homeSectionTitles.keys.where((k) => k != 'Loans').toList();
    final order = orderedHomeSections(saved);
    expect(
      order.indexOf('Loans'),
      order.indexOf('Upcoming planned payments') + 1,
    );
  });
}
