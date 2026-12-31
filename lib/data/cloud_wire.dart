import 'dart:convert';
import 'dart:io' show gzip;

import '../application/app_controller.dart';
import '../application/cloud_backup.dart';
import 'exact_book.dart';

/// How the owner's book travels to the cloud.
///
/// The cloud tables hold plain rows that older app versions and Together can
/// read, but they cannot hold everything: some records have no table yet and
/// some values are longer than a column allows. So each upload also carries an
/// exact copy of the book, written in the same step as the rows. A restore
/// reads the exact copy and falls back to the rows when there is none.
const _exactKey = 'exact_copy';
const exactVersion = 8;

/// Adds the exact copy to [meta], inside the one column that keeps unknown
/// keys. App versions that do not know the key drop it on their next upload,
/// so it never outlives the rows it was saved with.
Map<String, dynamic> withExactCopy(Map<String, dynamic> meta, String exact) => {
  ...meta,
  'savings_planning': {
    ...meta['savings_planning'] as Map,
    _exactKey: {
      'v': exactVersion,
      'data': base64Encode(gzip.encode(utf8.encode(exact))),
    },
  },
};

/// [payload] with [state] beside its exact copy, describing this upload.
Map<String, dynamic> withState(Map<String, dynamic> payload, CloudState state) {
  final meta = payload['meta'] as Map;
  final savings = meta['savings_planning'] as Map;
  return {
    ...payload,
    'meta': {
      ...meta,
      'savings_planning': {
        ...savings,
        _exactKey: {
          ...savings[_exactKey] as Map,
          'mark': state.mark,
          'seen': state.seen,
          'devices': [
            for (final d in state.devices)
              {
                'id': d.id,
                'name': d.name,
                if (d.phone != null) 'phone': d.phone,
                'seen': d.seen.toUtc().toIso8601String(),
                'since': d.since.toUtc().toIso8601String(),
                if (d.system.isNotEmpty) 'system': d.system,
                if (d.app.isNotEmpty) 'app': d.app,
                if (d.main) 'main': true,
                if (d.signOut) 'out': true,
              },
          ],
        },
      },
    },
  };
}

/// Selects only the state from the meta row, without the book.
const stateColumns =
    'mark:savings_planning->$_exactKey->>mark,'
    'seen:savings_planning->$_exactKey->seen,'
    'devices:savings_planning->$_exactKey->devices';

/// Reads a row selected with [stateColumns], or an exact copy itself.
/// Anything unreadable counts as missing, so the whole copy is fetched.
CloudState readState(Map<dynamic, dynamic> row) {
  final mark = row['mark'], seen = row['seen'], devices = row['devices'];
  return CloudState(
    mark: mark is String ? mark : '',
    seen: {
      if (seen is Map)
        for (final e in seen.entries)
          if (e.value is num) '${e.key}': (e.value as num).toInt(),
    },
    devices: [
      if (devices is List)
        for (final d in devices)
          if (d is Map && d['id'] is String)
            SignedInDevice(
              id: d['id'] as String,
              name: d['name'] is String ? d['name'] as String : 'Phone',
              phone: d['phone'] is String && (d['phone'] as String).isNotEmpty
                  ? d['phone'] as String
                  : null,
              seen:
                  DateTime.tryParse('${d['seen']}')?.toLocal() ??
                  DateTime.fromMillisecondsSinceEpoch(0),
              since: DateTime.tryParse('${d['since']}')?.toLocal(),
              system: d['system'] is String ? d['system'] as String : '',
              app: d['app'] is String ? d['app'] as String : '',
              main: d['main'] == true && d['out'] != true,
              signOut: d['out'] == true,
            ),
    ],
  );
}

/// The state inside a whole cloud copy.
CloudState stateIn(Object copy) {
  final meta = copy is Map ? copy['meta'] : null;
  final savings = meta is Map ? meta['savings_planning'] : null;
  final exact = savings is Map ? savings[_exactKey] : null;
  return exact is Map ? readState(exact) : const CloudState();
}

bool hasExactCopy(Object copy) {
  final meta = copy is Map ? copy['meta'] : null;
  return meta is Map && _hasReadableCopy(Map<String, dynamic>.from(meta));
}

bool _hasReadableCopy(Map<String, dynamic> meta) {
  final book = readExactCopy(meta, '');
  book?.dispose();
  return book != null;
}

/// Plain rows carry server IDs. [phoneRows] are this phone's own rows, with
/// both, so records already on the phone are recognised in [text].
String withPhoneIds(String text, Map<String, dynamic> phoneRows) {
  final ids = <String, String>{};
  void collect(Object? value) {
    if (value is List) return value.forEach(collect);
    if (value is! Map) return;
    if (value['id'] is String && value['local_id'] is String) {
      ids[value['id'] as String] = value['local_id'] as String;
    }
    value.values.forEach(collect);
  }

  Object? swap(Object? value) => switch (value) {
    final String s => ids[s] ?? s,
    final List<Object?> all => [for (final v in all) swap(v)],
    final Map<String, Object?> all => {
      for (final e in all.entries) ids[e.key] ?? e.key: swap(e.value),
    },
    _ => value,
  };

  collect(phoneRows);
  return jsonEncode(swap(jsonDecode(text)));
}

/// Reads the exact copy from [meta]. Null when there is none or it is damaged.
/// Throws [NewerCloudCopy] when a newer app wrote it.
AppController? readExactCopy(Map<String, dynamic>? meta, String profileName) {
  final savings = meta?['savings_planning'];
  final exact = savings is Map ? savings[_exactKey] : null;
  if (exact is! Map) return null;
  final version = exact['v'];
  if (version is num && version > exactVersion) throw const NewerCloudCopy();
  try {
    final text = utf8.decode(
      gzip.decode(base64Decode(exact['data'] as String)),
    );
    return bookFromExact(text, profileName)
      ..autoSms = meta!['auto_sms'] == true;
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
    a['name'] = namedText(a['name'], 80, 'Account');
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
        ..['title'] = namedText(t['title'], 120, 'Record')
        ..['category'] = cutText(t['category'], 40)
        ..['account_label'] = cutText(t['account_label'], 120)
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
    g['title'] = namedText(g['title'], 80, 'Goal');
    g['detail'] = cutText(g['detail'], 160);
    g['saved_paise'] = (g['saved_paise'] as int).clamp(
      0,
      g['target_paise'] as int,
    );
    if (!_goalIcons.contains(g['icon'])) g['icon'] = 'flag';
  }

  final budgets = rows('budgets')
    ..removeWhere((b) => b['limit_paise'] as int <= 0);
  for (final b in budgets) {
    b['title'] = namedText(b['title'], 80, 'Budget');
  }

  final items = rows('planner_items');
  for (final i in items) {
    i['title'] = namedText(i['title'], 120, 'Plan');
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
    d['person'] = namedText(d['person'], 80, 'Someone');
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
/// [text] with at most [max] characters, counted the way Postgres does.
String? cutText(Object? text, int max) {
  if (text is! String) return null;
  return text.runes.length <= max
      ? text
      : String.fromCharCodes(text.runes.take(max));
}

String namedText(Object? text, int max, String fallback) {
  final name = cutText((text as String? ?? '').trim(), max)!.trim();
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
