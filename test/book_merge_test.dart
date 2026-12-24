import 'dart:convert';

import 'package:finance_app/data/book_merge.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:flutter_test/flutter_test.dart';

import 'full_book.dart';

BookJson copy(Object? book) => Map<String, Object?>.from(
  jsonDecode(jsonEncode(book)) as Map<String, dynamic>,
);

BookJson start() => copy(jsonDecode(encodeBook(fullBook())));

List<Map<String, dynamic>> rows(BookJson book, String key) =>
    (book[key]! as List).cast<Map<String, dynamic>>();

Map<String, dynamic> row(BookJson book, String key, String id) =>
    rows(book, key).firstWhere((r) => r['id'] == id);

void drop(BookJson book, String key, String id) =>
    rows(book, key).removeWhere((r) => r['id'] == id);

Map<String, dynamic> payment(String id, {String account = 'bank'}) => {
  'id': id,
  'title': id,
  'date': '2026-12-20T00:00:00.000',
  'kind': 'expense',
  'refund': null,
  'labels': <String>[],
  'category': 'Food',
  'account': account,
  'status': rows(start(), 'entries').first['status'],
  'postings': [
    [account, -1000],
    ['expense', 1000],
  ],
};

void main() {
  late BookJson base, mine, theirs;
  setUp(() {
    base = start();
    // One start for all three, because history lines carry the time.
    mine = copy(base);
    theirs = copy(base);
  });

  MergedBook merge({bool known = true}) =>
      mergeBooks(base: known ? base : null, mine: mine, theirs: theirs);

  test('the same book on both sides stays the same', () {
    for (final known in [true, false]) {
      final merged = merge(known: known);
      expect(bookFingerprint(merged.book), bookFingerprint(base));
      expect(merged.clashed, isFalse);
      expect(merged.removed, 0);
    }
  });

  test('every kind of change on one device reaches the other', () {
    for (final entry in base.entries) {
      final list = entry.value;
      if (list is! List || list.isEmpty || list.first is! Map) continue;
      final changed = copy(base);
      (changed[entry.key]! as List).removeLast();
      expect(
        bookFingerprint(
          mergeBooks(base: base, mine: base, theirs: changed).book,
        ),
        // A child of a kept list or account may be needed by other records.
        entry.key == 'accounts' || entry.key.startsWith('list')
            ? anything
            : bookFingerprint(changed),
        reason: entry.key,
      );
      expect(
        bookFingerprint(
          mergeBooks(base: changed, mine: changed, theirs: base).book,
        ),
        bookFingerprint(base),
        reason: 'new ${entry.key}',
      );
    }
  });

  test('records added on both devices are all kept, in both directions', () {
    rows(mine, 'entries').add(payment('a'));
    rows(theirs, 'entries').add(payment('b'));
    final one = merge().book;
    expect(rows(one, 'entries').map((e) => e['id']), containsAll(['a', 'b']));
    final other = mergeBooks(base: base, mine: theirs, theirs: mine).book;
    expect(bookFingerprint(one), bookFingerprint(other));
  });

  test('changes to different parts of one record are both kept', () {
    row(mine, 'entries', 'plain')['title'] = 'Lunch';
    row(theirs, 'entries', 'plain')['category'] = 'Travel';
    final merged = merge();
    final entry = row(merged.book, 'entries', 'plain');
    expect(entry['title'], 'Lunch');
    expect(entry['category'], 'Travel');
    expect(merged.clashed, isFalse);
  });

  test('the phone value wins when both changed the same thing', () {
    row(mine, 'entries', 'plain')['title'] = 'Mine';
    row(theirs, 'entries', 'plain')['title'] = 'Theirs';
    final merged = merge();
    expect(row(merged.book, 'entries', 'plain')['title'], 'Mine');
    expect(merged.clashed, isTrue);
  });

  test('an amount is never mixed from two devices', () {
    row(mine, 'entries', 'plain')['postings'] = [
      ['bank', -700],
      ['expense', 700],
    ];
    row(theirs, 'entries', 'plain')['postings'] = [
      ['card', -900],
      ['expense', 900],
    ];
    row(theirs, 'entries', 'plain')['account'] = 'Card';
    final entry = row(merge().book, 'entries', 'plain');
    expect(entry['postings'], [
      ['bank', -700],
      ['expense', 700],
    ]);
    expect(entry['account'], row(base, 'entries', 'plain')['account']);
  });

  test('a delete is applied only when the other device left it alone', () {
    drop(theirs, 'entries', 'half');
    var merged = merge();
    expect(rows(merged.book, 'entries').any((e) => e['id'] == 'half'), isFalse);
    expect(merged.removed, 1);

    row(mine, 'entries', 'half')['title'] = 'Edited';
    merged = merge();
    expect(row(merged.book, 'entries', 'half')['title'], 'Edited');
    expect(merged.removed, 0);
  });

  test('a record that has a refund is not lost with a delete elsewhere', () {
    // The other device deleted the refund and then its payment.
    drop(theirs, 'entries', 'plain');
    drop(theirs, 'entries', 'refund');
    row(mine, 'entries', 'refund')['title'] = 'Edited';
    final merged = merge().book;
    expect(row(merged, 'entries', 'plain')['id'], 'plain');
  });

  test('without a shared copy nothing is treated as deleted', () {
    drop(theirs, 'entries', 'plain');
    drop(mine, 'budgets', '${rows(mine, 'budgets').first['id']}');
    final merged = merge(known: false).book;
    expect(rows(merged, 'entries').length, rows(base, 'entries').length);
    expect(rows(merged, 'budgets').length, rows(base, 'budgets').length);
  });

  test('an account another device deleted comes back for a new payment', () {
    final unused = {
      'id': 'spare',
      'name': 'Spare',
      'kind': 'asset',
      'opening': 0,
      'icon': 'cash',
    };
    for (final book in [base, mine]) {
      rows(book, 'accounts').add({...unused});
    }
    rows(mine, 'entries').add(payment('late', account: 'spare'));
    final merged = merge();
    expect(row(merged.book, 'accounts', 'spare')['name'], 'Spare');
    expect(row(merged.book, 'entries', 'late')['title'], 'late');
  });

  test('money added to a goal on both devices adds up', () {
    final id = '${rows(base, 'goals').first['id']}';
    final saved = rows(base, 'goals').first['saved'] as int;
    row(mine, 'goals', id)['saved'] = saved + 300;
    row(theirs, 'goals', id)['saved'] = saved + 500;
    expect(row(merge().book, 'goals', id)['saved'], saved + 800);
  });

  test('repayments on both devices add up and can close the debt', () {
    Map<String, dynamic> debt(int repaid) => {
      'id': 'd',
      'space': 'me',
      'kind': 'lent',
      'person': 'Test',
      'amount': 3000,
      'repaid': repaid,
      'date': '2026-12-01T00:00:00.000',
      'dueDate': null,
      'closedDate': null,
      'note': '',
      'accountId': 'bank',
      'status': 'active',
    };
    rows(base, 'debts').add(debt(1000));
    rows(mine, 'debts').add(debt(2000));
    rows(theirs, 'debts').add(debt(2000));
    rows(mine, 'entries').add({...payment('m'), 'settlesDebtId': 'd'});
    // Repaid once here and once there: both count.
    rows(theirs, 'entries').add({...payment('t'), 'settlesDebtId': 'd'});
    var merged = row(merge().book, 'debts', 'd');
    expect(merged['repaid'], 3000);
    expect(merged['status'], 'repaid');
    expect(merged['closedDate'], '2026-12-20T00:00:00.000');

    // The same repayment seen on both sides counts once.
    drop(mine, 'entries', 'm');
    rows(mine, 'entries').add({...payment('t'), 'settlesDebtId': 'd'});
    merged = row(merge().book, 'debts', 'd');
    expect(merged['repaid'], 2000);
    expect(merged['status'], 'active');
  });

  test('a bill paid on both devices keeps the later due date', () {
    final item = rows(base, 'items').firstWhere((i) => i['interval'] != null);
    final id = '${item['id']}';
    row(mine, 'items', id)['date'] = '2027-01-16T00:00:00.000';
    row(theirs, 'items', id)['date'] = '2027-02-16T00:00:00.000';
    expect(row(merge().book, 'items', id)['date'], startsWith('2027-02'));
    final other = mergeBooks(base: base, mine: theirs, theirs: mine);
    expect(row(other.book, 'items', id)['date'], startsWith('2027-02'));
  });

  test('a list one device deleted stays when the other added to it', () {
    final list = '${rows(base, 'listEntries').first['listId']}';
    for (final key in [
      'listItems',
      'listMembers',
      'listEntries',
      'listPayments',
    ]) {
      rows(mine, key).removeWhere((r) => r['listId'] == list);
    }
    mine['listEntryShares'] = <Object?>[];
    drop(mine, 'lists', list);
    // Untouched on the other device: the delete is applied.
    expect(rows(merge().book, 'lists').any((l) => l['id'] == list), isFalse);
    expect(merge().book['listEntryShares'], isEmpty);

    rows(theirs, 'listEntries').first['title'] = 'Changed';
    final kept = merge().book;
    expect(row(kept, 'lists', list)['id'], list);
    expect(rows(kept, 'listMembers').length, rows(base, 'listMembers').length);
    expect(
      rows(kept, 'listEntryShares').length,
      rows(base, 'listEntryShares').length,
    );
  });

  test('lock, theme and hidden amounts stay as they are on each device', () {
    theirs
      ..['lock'] = true
      ..['theme'] = 'light'
      ..['visible'] = false;
    final merged = merge().book;
    expect(merged['lock'], mine['lock']);
    expect(merged['theme'], mine['theme']);
    expect(merged['visible'], mine['visible']);
    expect(bookFingerprint(theirs), bookFingerprint(mine));
  });

  test('history keeps lines from both devices in time order', () {
    Map<String, dynamic> line(String time) => {
      'workspace': 'me',
      'action': 'Added',
      'time': time,
      'id': time,
    };
    rows(mine, 'audit').add(line('2027-01-02'));
    rows(theirs, 'audit').add(line('2027-01-01'));
    final audit = rows(merge().book, 'audit');
    expect(audit.length, rows(base, 'audit').length + 2);
    expect(audit.last['time'], '2027-01-02');
  });

  test('a merged book opens again with nothing lost', () {
    rows(mine, 'entries').add(payment('a'));
    rows(theirs, 'entries').add(payment('b'));
    row(theirs, 'accounts', 'bank')['name'] = 'Renamed';
    final merged = merge().book;
    final reopened = copy(
      jsonDecode(encodeBook(decodeBook(jsonEncode(merged), 'Owner'))),
    );
    expect(
      bookFingerprint(reopened),
      bookFingerprint({...merged, 'debtRepaymentsMigratedV1': true}),
    );
  });

  test('paying back borrowed money on both phones counts both payments', () {
    Map<String, dynamic> debt(int repaid) => {
      'id': 'loan-1',
      'space': 'me',
      'kind': 'borrowed',
      'person': 'Asha',
      'amount': 5000,
      'repaid': repaid,
      'date': '2026-12-01T00:00:00.000',
      'dueDate': null,
      'closedDate': null,
      'note': '',
      'accountId': null,
      'status': 'active',
    };
    rows(base, 'debts').add(debt(0));
    rows(mine, 'debts').add(debt(1000));
    rows(theirs, 'debts').add(debt(1000));
    rows(mine, 'entries').add(payment('debt-repay-loan-1-111'));
    rows(theirs, 'entries').add(payment('debt-repay-loan-1-222'));
    expect(row(merge().book, 'debts', 'loan-1')['repaid'], 2000);
  });
}
