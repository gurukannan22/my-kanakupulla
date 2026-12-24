import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/data/cloud_wire.dart';
import 'package:finance_app/data/exact_book.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:flutter_test/flutter_test.dart';

import 'full_book.dart';

const _owner = 'ab000000-0000-4000-8000-000000000001';

SupabaseDbService _service(AppController book) =>
    SupabaseDbService(_owner, book);

/// What the server returns for [upload]: IDs become the phone's own, and a
/// server without Lists returns none.
Map<String, dynamic> _stored(Map<String, dynamic> upload) {
  final json = jsonDecode(jsonEncode(upload)) as Map<String, dynamic>;
  final names = <String, String>{};
  void collect(Object? value) {
    if (value is List) value.forEach(collect);
    if (value is! Map) return;
    if (value['local_id'] case final String local) {
      names[value['id'] as String] = local;
    }
    value.values.forEach(collect);
  }

  collect(json);
  Object? rename(Object? value) => switch (value) {
    final String s => names[s] ?? s,
    final List list => list.map(rename).toList(),
    final Map map => {
      for (final e in map.entries) e.key as String: rename(e.value),
    },
    _ => value,
  };
  return rename(json)! as Map<String, dynamic>;
}

void main() {
  test('every record comes back from a cloud without Lists', () async {
    final app = fullBook()..debtRepaymentsMigratedV1 = true;
    final upload = await _service(app).buildUpload(lists: false);
    expect(upload.keys.where((k) => k.startsWith('list')), isEmpty);

    final phone = emptyBook();
    expect(_service(phone).restoreFromResponse(_stored(upload)), isTrue);
    expect(bookLines(phone), bookLines(app));
  });

  test('the rows follow the limits of the tables', () async {
    final rows = await _service(fullBook()).buildUpload(lists: false);
    List<Map> table(String name) => (rows[name] as List).cast<Map>();
    void fits(String name, String field, int max) {
      for (final row in table(name)) {
        expect(
          (row[field] as String).trim().runes.length,
          inInclusiveRange(1, max),
        );
      }
    }

    fits('accounts', 'name', 80);
    fits('transactions', 'title', 120);
    fits('goals', 'title', 80);
    fits('budgets', 'title', 80);
    fits('planner_items', 'title', 120);
    fits('debts', 'person', 80);
    for (final g in table('goals')) {
      expect((g['detail'] as String).runes.length, lessThanOrEqualTo(160));
      expect(g['saved_paise'], lessThanOrEqualTo(g['target_paise'] as int));
    }
    expect(
      table('transactions').map((t) => t['kind']),
      isNot(contains('repayment')),
    );
    for (final t in table('transactions')) {
      final amounts = [
        for (final p in t['postings'] as List)
          (p as Map)['amount_paise'] as int,
      ];
      expect(amounts.length, greaterThanOrEqualTo(2));
      expect(amounts.fold(0, (a, b) => a + b), 0);
    }
  });

  test('text and values the tables refuse are repaired', () {
    final rows = acceptedRows({
      'accounts': [
        {'id': 'a', 'name': ' \u0000 ', 'icon': 'rocket', 'bank_details': null},
      ],
      'transactions': [
        {
          'id': 't',
          'title': '😀' * 130,
          'category': 'c' * 60,
          'account_label': '',
          'postings': [
            {'account_id': 'a', 'amount_paise': 5},
            {'account_id': 'a', 'amount_paise': -5},
            {'account_id': 'a', 'amount_paise': 0},
          ],
        },
        {
          'id': 'unbalanced',
          'title': 'x',
          'postings': [
            {'account_id': 'a', 'amount_paise': 5},
          ],
        },
      ],
      'goals': const [],
      'budgets': const [],
      'planner_items': const [],
      'debts': const [],
    });
    final account = (rows['accounts'] as List).single as Map;
    expect(account['icon'], 'bank');
    final record = (rows['transactions'] as List).single as Map;
    expect((record['title'] as String).runes.length, 120);
    expect((record['category'] as String).length, 40);
    expect(record['postings'], hasLength(2));
  });

  test('changing a debt or plan kind replaces its row', () async {
    final app = fullBook();
    final json = jsonDecode(encodeBook(app)) as Map<String, dynamic>;
    for (final d in json['debts'] as List) {
      (d as Map)['kind'] = d['kind'] == 'lent' ? 'borrowed' : 'lent';
    }
    final edited = decodeBook(jsonEncode(json), 'Owner');
    Future<Set<Object?>> ids(AppController book) async => {
      for (final d in (await _service(book).buildUpload())['debts'] as List)
        (d as Map)['id'],
    };
    expect((await ids(app)).intersection(await ids(edited)), isEmpty);
  });

  test('found payments and payee rules are never uploaded', () {
    final book = (jsonDecode(exactBook(fullBook())) as Map)['book'] as Map;
    expect(book.containsKey('captures'), isFalse);
    expect(book.containsKey('captureApps'), isFalse);
    expect(book.containsKey('payeeRules'), isFalse);
  });

  test('a damaged exact copy falls back to the rows', () async {
    final app = fullBook();
    final copy = _stored(await _service(app).buildUpload(lists: false));
    ((copy['meta'] as Map)['savings_planning'] as Map)['exact_copy'] = {
      'v': 1,
      'data': 'broken',
    };
    final phone = emptyBook();
    expect(_service(phone).restoreFromResponse(copy), isTrue);
    expect(phone.debtsFor('me'), hasLength(app.debtsFor('me').length));
    expect(phone.itemsFor('me'), hasLength(app.itemsFor('me').length));
  });

  test('a copy from a newer app is left alone', () async {
    final copy = _stored(await _service(fullBook()).buildUpload(lists: false));
    ((copy['meta'] as Map)['savings_planning'] as Map)['exact_copy'] = {
      'v': 99,
    };
    final phone = emptyBook();
    expect(
      () => _service(phone).restoreFromResponse(copy),
      throwsA(isA<NewerCloudCopy>()),
    );
    expect(phone.ledger.accountsFor('me'), isEmpty);
  });

  test('an older copy does not erase what it could not hold', () async {
    final app = fullBook();
    final copy = _stored(await _service(app).buildUpload(lists: false));
    ((copy['meta'] as Map)['savings_planning'] as Map).remove('exact_copy');
    final before = bookLines(app);
    expect(_service(app).restoreFromResponse(copy), isTrue);
    List<String> kept(List<String> lines) => [
      for (final line in lines)
        if (RegExp('^(list|goldLoans|theme|home_order)').hasMatch(line)) line,
    ];
    expect(kept(before), isNotEmpty);
    expect(kept(bookLines(app)), kept(before));
  });

  // The phone database refuses two rows with one ID.
  test('restoring over the same lists adds no duplicates', () {
    List<String> lists(AppController app) => [
      for (final line in bookLines(app))
        if (line.startsWith('list')) line,
    ];
    final app = fullBook();
    final copy = fullBook();
    app.restorePersonal(copy);
    expect(lists(app), isNotEmpty);
    expect(lists(app), lists(copy));
  });

  test('device details travel with the book', () {
    final since = DateTime(2026, 12, 2, 9), seen = DateTime(2026, 12, 24, 10);
    final payload = withState(
      {
        'meta': withExactCopy({'savings_planning': <String, dynamic>{}}, '{}'),
      },
      CloudState(
        mark: 'a:1',
        devices: [
          SignedInDevice(
            id: 'p',
            name: 'Pixel',
            system: 'Android 16',
            app: '1.0.0 (1)',
            since: since,
            seen: seen,
            main: true,
          ),
        ],
      ),
    );
    final read = stateIn(jsonDecode(jsonEncode(payload)) as Object).devices;
    expect(read.single.system, 'Android 16');
    expect(read.single.app, '1.0.0 (1)');
    expect(read.single.main, isTrue);
    expect([read.single.since, read.single.seen], [since, seen]);
  });

  test('a device listed by an older app still reads', () {
    final read = readState({
      'mark': 'a:1',
      'devices': [
        {'id': 'p', 'name': 'Pixel', 'seen': '2026-12-20T00:00:00Z'},
      ],
    }).devices.single;
    expect(read.since, read.seen);
    expect([read.system, read.app, read.main], ['', '', false]);
  });
}
