import 'dart:convert';
import 'dart:io' show gzip;

import '../application/app_controller.dart';
import 'local_book.dart';

/// How the owner's book travels to the cloud.
///
/// The cloud tables hold plain rows that older app versions and Together can
/// read, but they cannot hold everything: some records have no table yet and
/// some values are longer than a column allows. So each upload also carries an
/// exact copy of the book, written in the same step as the rows. A restore
/// reads the exact copy and falls back to the rows when there is none.
const _exactKey = 'exact_copy';
const _exactVersion = 1;

/// Device-only parts of the book. Found payments never leave the phone.
const _deviceOnly = ['captures', 'captureApps', 'payeeRules'];

/// The cloud copy was written by a newer app. Reading only its plain rows
/// would lose records, so the app must be updated first.
class NewerCloudCopy implements Exception {
  const NewerCloudCopy();
}

/// The whole book as text, without the device-only parts.
String exactBook(AppController book) {
  final json = jsonDecode(encodeBook(book)) as Map<String, dynamic>;
  _deviceOnly.forEach(json.remove);
  return jsonEncode({'book': json, 'autoSave': book.captureAutoSaveLimit});
}

/// Adds the exact copy to [meta], inside the one column that keeps unknown
/// keys. App versions that do not know the key drop it on their next upload,
/// so it never outlives the rows it was saved with.
Map<String, dynamic> withExactCopy(
  Map<String, dynamic> meta,
  AppController book,
) => {
  ...meta,
  'savings_planning': {
    ...meta['savings_planning'] as Map,
    _exactKey: {
      'v': _exactVersion,
      'data': base64Encode(gzip.encode(utf8.encode(exactBook(book)))),
    },
  },
};

/// [payload] with [mark] beside its exact copy, naming this upload.
Map<String, dynamic> withMark(Map<String, dynamic> payload, String mark) {
  final meta = payload['meta'] as Map;
  final savings = meta['savings_planning'] as Map;
  return {
    ...payload,
    'meta': {
      ...meta,
      'savings_planning': {
        ...savings,
        _exactKey: {...savings[_exactKey] as Map, 'mark': mark},
      },
    },
  };
}

/// Selects only the mark from the meta row.
const markColumn = 'mark:savings_planning->$_exactKey->>mark';

/// The mark in a whole cloud copy, or empty when there is none.
String markIn(Object copy) {
  final meta = copy is Map ? copy['meta'] : null;
  final savings = meta is Map ? meta['savings_planning'] : null;
  final exact = savings is Map ? savings[_exactKey] : null;
  final mark = exact is Map ? exact['mark'] : null;
  return mark is String ? mark : '';
}

/// Reads the exact copy from [meta]. Null when there is none or it is damaged.
/// Throws [NewerCloudCopy] when a newer app wrote it.
AppController? readExactCopy(Map<String, dynamic>? meta, String profileName) {
  final savings = meta?['savings_planning'];
  final exact = savings is Map ? savings[_exactKey] : null;
  if (exact is! Map) return null;
  final version = exact['v'];
  if (version is num && version > _exactVersion) throw const NewerCloudCopy();
  try {
    final text = utf8.decode(
      gzip.decode(base64Decode(exact['data'] as String)),
    );
    final json = jsonDecode(text) as Map<String, dynamic>;
    return decodeBook(jsonEncode(json['book']), profileName)
      ..autoSms = meta!['auto_sms'] == true
      ..setCaptureAutoSaveLimit((json['autoSave'] as num?)?.toInt());
  } catch (_) {
    return null;
  }
}

/// [payload] with every value the cloud tables would refuse made acceptable.
///
/// One refused value fails the whole upload, so a long name must never stop
/// the rest of the book. The exact copy keeps the original values.
Map<String, dynamic> acceptedRows(Map<String, dynamic> payload) {
  List<Map<String, dynamic>> rows(String key) => [
    for (final row in payload[key] as List? ?? const [])
      Map<String, dynamic>.from(row as Map),
  ];

  final accounts = rows('accounts');
  for (final a in accounts) {
    a['name'] = _name(a['name'], 80, 'Account');
    if (!_accountIcons.contains(a['icon'])) a['icon'] = 'bank';
    a['bank_details'] = _small(a['bank_details'], 3000);
  }
  final accountIds = {for (final a in accounts) a['id']};

  final transactions = <Map<String, dynamic>>[];
  for (final t in rows('transactions')) {
    final postings = [
      for (final p in t['postings'] as List)
        if ((p as Map)['amount_paise'] != 0) p,
    ];
    var sum = 0;
    for (final p in postings) {
      sum += p['amount_paise'] as int;
    }
    if (postings.length < 2 ||
        sum != 0 ||
        !postings.every((p) => accountIds.contains(p['account_id']))) {
      continue;
    }
    transactions.add(
      t
        ..['title'] = _name(t['title'], 120, 'Record')
        ..['category'] = _cut(t['category'], 40)
        ..['account_label'] = _cut(t['account_label'], 120)
        ..['owner_share_bps'] = (t['owner_share_bps'] as int?)?.clamp(0, 10000)
        ..['postings'] = postings,
    );
  }
  final transactionIds = {for (final t in transactions) t['id']};
  for (final t in transactions) {
    if (!transactionIds.contains(t['refund_of'])) t['refund_of'] = null;
  }

  final goals = rows('goals')
    ..removeWhere((g) => g['target_paise'] as int <= 0);
  for (final g in goals) {
    g['title'] = _name(g['title'], 80, 'Goal');
    g['detail'] = _cut(g['detail'], 160);
    g['saved_paise'] = (g['saved_paise'] as int).clamp(
      0,
      g['target_paise'] as int,
    );
    if (!_goalIcons.contains(g['icon'])) g['icon'] = 'flag';
  }

  final budgets = rows('budgets')
    ..removeWhere((b) => b['limit_paise'] as int <= 0);
  for (final b in budgets) {
    b['title'] = _name(b['title'], 80, 'Budget');
  }

  final items = rows('planner_items');
  for (final i in items) {
    i['title'] = _name(i['title'], 120, 'Plan');
    i['amount_paise'] = _atLeastZero(i['amount_paise'] as int);
    i['basis_paise'] = _atLeastZero(i['basis_paise'] as int);
    if (!accountIds.contains(i['account_id'])) i['account_id'] = null;
    if (i.containsKey('payment_details')) {
      final details = _small(i['payment_details'], 700);
      if (details == null) {
        i.remove('payment_details');
      } else {
        i['payment_details'] = details;
      }
    }
  }

  final debts = rows('debts')
    ..removeWhere((d) => d['amount_paise'] as int <= 0);
  for (final d in debts) {
    d['person'] = _name(d['person'], 80, 'Someone');
    d['repaid_paise'] = (d['repaid_paise'] as int).clamp(
      0,
      d['amount_paise'] as int,
    );
    if (!accountIds.contains(d['account_id'])) d['account_id'] = null;
  }

  return _storable({
    ...payload,
    'accounts': accounts,
    'transactions': transactions,
    'goals': goals,
    'budgets': budgets,
    'planner_items': items,
    'debts': debts,
  }) as Map<String, dynamic>;
}

/// [rows] for a server without the Lists tables, which also has no record
/// kind for repayments. Lists and record links then live in the exact copy.
Map<String, dynamic> rowsWithoutLists(Map<String, dynamic> rows) => {
  for (final MapEntry(:key, :value) in rows.entries)
    if (!key.startsWith('list')) key: value,
  'transactions': [
    for (final t in rows['transactions'] as List)
      {...t as Map, if (t['kind'] == 'repayment') 'kind': 'transfer'},
  ],
};

const _accountIcons = {
  'bank',
  'cash',
  'card',
  'invest',
  'gold',
  'loan',
  'income',
  'expense',
};
const _goalIcons = {'flag', 'shield', 'travel', 'home', 'laptop'};

int _atLeastZero(int value) => value < 0 ? 0 : value;

/// The first [max] characters, counted the way Postgres counts them.
String? _cut(Object? text, int max) {
  if (text is! String) return null;
  return text.runes.length <= max
      ? text
      : String.fromCharCodes(text.runes.take(max));
}

String _name(Object? text, int max, String fallback) {
  final name = _cut((text as String? ?? '').trim(), max)!.trim();
  return name.isEmpty ? fallback : name;
}

/// [details], or null when they would not fit the column.
Object? _small(Object? details, int maxBytes) =>
    details != null && utf8.encode(jsonEncode(details)).length <= maxBytes
    ? details
    : null;

/// Postgres refuses text with a zero character or half of a character pair.
Object? _storable(Object? value) => switch (value) {
  final String s => _brokenText.hasMatch(s) ? s.replaceAll(_brokenText, '') : s,
  final List list => [for (final v in list) _storable(v)],
  final Map map => <String, dynamic>{
    for (final e in map.entries) _storable(e.key) as String: _storable(e.value),
  },
  _ => value,
};

final _brokenText = RegExp(r'[\u0000\uD800-\uDFFF]', unicode: true);
