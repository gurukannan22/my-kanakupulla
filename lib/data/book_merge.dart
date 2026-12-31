import 'dart:convert';
import 'dart:math' as math;

typedef BookJson = Map<String, Object?>;

/// Settings that belong to one device. A merge leaves them as they are here,
/// and a difference in them alone is not a change worth sending.
const deviceSettings = {'visible', 'theme', 'lock'};

/// Two copies of a book put together.
class MergedBook {
  const MergedBook(this.book, {required this.clashed, required this.removed});

  final BookJson book;

  /// Both sides changed the same thing, so one value had to be chosen.
  final bool clashed;

  /// Records on this phone that were deleted on the other device.
  final int removed;
}

/// Joins the book on this phone ([mine]) with the cloud copy ([theirs]).
///
/// [base] is the last book both sides had. A side that still matches it did
/// not change, so the other side's value is used. Without it nothing can be
/// known to be deleted, so every record on either side is kept. When both
/// sides changed the same value, this phone's is used.
MergedBook mergeBooks({
  required BookJson? base,
  required BookJson mine,
  required BookJson theirs,
}) => _Merge(base).run(mine, theirs);

/// A text that is equal for two books holding the same records, whatever the
/// order they were saved in.
String bookFingerprint(BookJson book) => _canon({
  for (final e in book.entries)
    if (!deviceSettings.contains(e.key) && !_fileNotes.contains(e.key))
      e.key: e.value,
});

/// Notes about the file itself, not a change to the owner's records.
const _fileNotes = {'version', 'debtRepaymentsMigratedV1'};

const _absent = Object();

/// Lists whose order is the owner's choice or part of the value.
const _ordered = {'home_order', 'schedule'};

/// Text lists where each side can add or remove one value.
const _sets = {'labels', 'hidden', 'linkedTransactionIds', 'spentForChoices'};

/// Running totals: both sides' additions count.
const _totals = {'saved'};

/// Values that only make sense together, so they are never mixed.
const _units = <String, Set<String>>{
  'entries': {
    'kind',
    'postings',
    'refund',
    'split',
    'foreignCurrency',
    'foreignMinor',
    'account',
    'settlesListPaymentId',
    'settlesDebtId',
  },
  'items': {
    'type',
    'date',
    'anchor',
    'interval',
    'done',
    'recordId',
    'cycleStart',
    'payment',
  },
  'debts': {'amount', 'status', 'closedDate', 'interest'},
  'goals': {'paused', 'reachedDate'},
  'budgets': {'period', 'start', 'end'},
  'listEntries': {
    'kind',
    'refundOfEntryId',
    'payerMemberId',
    'originalMinor',
    'currencyCode',
    'rateToInrMicros',
    'amountPaise',
    'splitMode',
    'taxPaise',
    'tipPaise',
    'discountPaise',
    _entryItems,
    _entryShares,
  },
  'listPayments': {'fromMemberId', 'toMemberId', 'amountPaise'},
  'goldLoans': {'terms', 'opening', 'unpaid', 'collected', 'schedule'},
  'tags': {'kind'},
};

const _entryItems = 'listEntryItems', _entryShares = 'listEntryShares';
const _listChildren = [
  'listItems',
  'listMembers',
  'listEntries',
  'listPayments',
];

String _canon(Object? value, [String key = '']) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return '{${[for (final k in keys)
      if (value[k] != null) '${jsonEncode(k)}:${_canon(value[k], k)}'].join(',')}}';
  }
  if (value is List) {
    final parts = [for (final v in value) _canon(v)];
    if (!_ordered.contains(key)) parts.sort();
    return '[${parts.join(',')}]';
  }
  return jsonEncode(value);
}

bool _same(Object? a, Object? b, [String key = '']) {
  if (identical(a, b)) return true;
  if (identical(a, _absent)) return b == null;
  if (identical(b, _absent)) return a == null;
  return _canon(a, key) == _canon(b, key);
}

List<BookJson> _rows(BookJson? book, String key) => [
  for (final row in (book?[key] as List?) ?? const [])
    Map<String, Object?>.from(row as Map),
];

bool _isRecords(List list) =>
    list.isNotEmpty && list.every((e) => e is Map && e['id'] is String);

class _Merge {
  _Merge(BookJson? base) : base = base == null ? null : _embed(base);

  final BookJson? base;
  bool clashed = false;
  int removed = 0;

  MergedBook run(BookJson mineRaw, BookJson theirsRaw) {
    final mine = _embed(mineRaw), theirs = _embed(theirsRaw);
    if (base case final base?) {
      _keepListInUse(base, deletedFrom: mine, usedIn: theirs);
      _keepListInUse(base, deletedFrom: theirs, usedIn: mine);
    }
    final merged = <String, Object?>{};
    for (final key in {...mine.keys, ...theirs.keys}) {
      if (deviceSettings.contains(key)) {
        merged[key] = mine.containsKey(key) ? mine[key] : theirs[key];
        continue;
      }
      final value = key == 'audit'
          ? _history(mine, theirs)
          : _units.containsKey(key) || key == 'accounts'
          ? _records(
              key,
              base == null ? null : _rows(base, key),
              _rows(mine, key),
              _rows(theirs, key),
            )
          : _value(
              key,
              base == null ? _absent : _at(base!, key),
              _at(mine, key),
              _at(theirs, key),
            );
      if (!identical(value, _absent)) merged[key] = value;
    }
    if (mine['debtRepaymentsMigratedV1'] == true ||
        theirs['debtRepaymentsMigratedV1'] == true) {
      merged['debtRepaymentsMigratedV1'] = true;
    }
    _debtTotals(merged, mine, theirs);
    _restoreNeeded(merged, [theirs, mine, ?base]);
    return MergedBook(_flatten(merged), clashed: clashed, removed: removed);
  }

  Object? _at(Map map, String key) => map.containsKey(key) ? map[key] : _absent;

  Object? _value(String key, Object? b, Object? m, Object? t) {
    if (_same(m, t, key)) return m;
    final known = base != null;
    if (known && _same(b, m, key)) return t;
    if (known && _same(b, t, key)) return m;
    // A changed value is kept over a cleared one.
    if (identical(m, _absent) || m == null) return t;
    if (identical(t, _absent) || t == null) return m;
    if (key == 'updatedAt') return '$m'.compareTo('$t') >= 0 ? m : t;
    if (_totals.contains(key) && b is int && m is int && t is int) {
      return math.max(0, m + t - b);
    }
    if (m is Map && t is Map) return _map(b, m, t);
    if (m is List && t is List) {
      if (_sets.contains(key)) return _set(b, m, t);
      if (_isRecords(m) && _isRecords(t)) {
        return _records(
          key,
          !known
              ? null
              : [
                  if (b is List)
                    for (final row in b)
                      if (row is Map) Map<String, Object?>.from(row),
                ],
          [for (final row in m) Map<String, Object?>.from(row as Map)],
          [for (final row in t) Map<String, Object?>.from(row as Map)],
        );
      }
    }
    clashed = true;
    return m;
  }

  BookJson _map(Object? b, Map m, Map t) {
    final before = b is Map ? b : const {};
    final result = <String, Object?>{};
    for (final key in {...m.keys, ...t.keys}.cast<String>()) {
      final value = _value(key, _at(before, key), _at(m, key), _at(t, key));
      if (!identical(value, _absent)) result[key] = value;
    }
    return result;
  }

  List<Object?> _set(Object? b, List m, List t) {
    final before = {if (b is List) ...b};
    final inMine = m.toSet(), inTheirs = t.toSet();
    return [
      for (final v in {...m, ...t})
        if ((inMine.contains(v) && inTheirs.contains(v)) ||
            base == null ||
            !before.contains(v))
          v,
    ];
  }

  /// [before] is null when nothing is known about the last shared copy.
  List<BookJson> _records(
    String kind,
    List<BookJson>? before,
    List<BookJson> mine,
    List<BookJson> theirs,
  ) {
    final b = _byId(before ?? const []);
    final m = _byId(mine), t = _byId(theirs);
    final result = <BookJson>[];
    for (final id in {...m.keys, ...t.keys}) {
      final here = m[id], there = t[id], old = b[id];
      if (here != null && there != null) {
        result.add(_record(kind, old, here, there));
      } else if (old != null && _same(old, here ?? there)) {
        // Deleted on one side and untouched on the other.
        if (here != null) removed++;
      } else {
        // New on one side, or edited there after the other side deleted it.
        if (old != null) clashed = true;
        result.add((here ?? there)!);
      }
    }
    return result;
  }

  /// Two records with one id in the same book both stay.
  Map<String, BookJson> _byId(List<BookJson> rows) {
    final result = <String, BookJson>{};
    for (final row in rows) {
      var id = '${row['id']}', n = 1;
      while (result.containsKey(id)) {
        id = '${row['id']}#${n++}';
      }
      result[id] = row;
    }
    return result;
  }

  BookJson _record(String kind, BookJson? b, BookJson m, BookJson t) {
    if (_same(m, t)) return m;
    final unit = _units[kind] ?? const <String>{};
    BookJson part(BookJson? row, bool inUnit) => {
      if (row != null)
        for (final e in row.entries)
          if (unit.contains(e.key) == inUnit) e.key: e.value,
    };
    final rest = _map(
      b == null ? null : part(b, false),
      part(m, false),
      part(t, false),
    );
    final um = part(m, true), ut = part(t, true);
    final BookJson together;
    if (_same(um, ut) || (b != null && _same(part(b, true), ut))) {
      together = um;
    } else if (b != null && _same(part(b, true), um)) {
      together = ut;
    } else if (kind == 'items' && _isAhead(ut, um)) {
      // Both paid the bill: the schedule that moved further is right.
      together = ut;
    } else {
      if (!(kind == 'items' && _isAhead(um, ut))) clashed = true;
      together = um;
    }
    return {
      for (final key in {...m.keys, ...t.keys})
        if (unit.contains(key)
            ? together.containsKey(key)
            : rest.containsKey(key))
          key: unit.contains(key) ? together[key] : rest[key],
    };
  }

  /// Whether schedule [a] is the same plan as [b] on a later due date.
  bool _isAhead(BookJson a, BookJson b) =>
      a['type'] == b['type'] &&
      a['interval'] == b['interval'] &&
      _same(a['anchor'], b['anchor']) &&
      '${a['date']}'.compareTo('${b['date']}') > 0;

  List<Object?> _history(BookJson mine, BookJson theirs) {
    Map<String, BookJson> lines(BookJson? book) => {
      for (final row in _rows(book, 'audit')) _canon(row): row,
    };
    final m = lines(mine), t = lines(theirs);
    final b = lines(base);
    final all = [
      for (final e in {...m, ...t}.entries)
        if (!b.containsKey(e.key) ||
            (m.containsKey(e.key) && t.containsKey(e.key)))
          e.value,
    ];
    final at = {for (final (i, row) in all.indexed) row: i};
    all.sort((a, b) {
      final byTime = '${a['time']}'.compareTo('${b['time']}');
      return byTime != 0 ? byTime : at[a]!.compareTo(at[b]!);
    });
    return all.length > 500 ? all.sublist(all.length - 500) : all;
  }

  /// A list deleted on one side stays when the other side added to it.
  void _keepListInUse(
    BookJson base, {
    required BookJson deletedFrom,
    required BookJson usedIn,
  }) {
    final gone = {for (final l in _rows(deletedFrom, 'lists')) l['id']};
    final kept = {for (final l in _rows(usedIn, 'lists')) l['id']};
    for (final list in _rows(base, 'lists')) {
      final id = list['id'];
      if (gone.contains(id) || !kept.contains(id)) continue;
      List<BookJson> of(BookJson book, String key) => [
        for (final row in _rows(book, key))
          if (row['listId'] == id) row,
      ];
      final edited =
          !_same(
            _rows(usedIn, 'lists').firstWhere((l) => l['id'] == id),
            list,
          ) ||
          _listChildren.any((key) => !_same(of(usedIn, key), of(base, key)));
      if (!edited) continue;
      clashed = true;
      deletedFrom['lists'] = [..._rows(deletedFrom, 'lists'), list];
      for (final key in _listChildren) {
        deletedFrom[key] = [..._rows(deletedFrom, key), ...of(base, key)];
      }
    }
  }

  /// A debt's repaid total is what its repayment records add up to, plus what
  /// was marked repaid without a record.
  void _debtTotals(BookJson merged, BookJson mine, BookJson theirs) {
    Map<String, int> recorded(BookJson? book) {
      final totals = <String, int>{};
      for (final entry in _rows(book, 'entries')) {
        final debt = _debtPaidBy(entry);
        if (debt == null) continue;
        var paid = 0;
        for (final p in (entry['postings'] as List?) ?? const []) {
          final amount = (p as List)[1] as int;
          if (amount > 0) paid += amount;
        }
        totals[debt] = (totals[debt] ?? 0) + paid;
      }
      return totals;
    }

    Map<String, BookJson> debts(BookJson? book) => _byId(_rows(book, 'debts'));
    int repaid(BookJson? debt) => (debt?['repaid'] as int?) ?? 0;

    final m = debts(mine), t = debts(theirs), b = debts(base);
    final mPaid = recorded(mine), tPaid = recorded(theirs);
    final bPaid = recorded(base), nowPaid = recorded(merged);
    final rows = _rows(merged, 'debts');
    for (final debt in rows) {
      final id = '${debt['id']}';
      final here = m[id], there = t[id], old = b[id];
      if (here == null || there == null) continue;
      if (repaid(here) == repaid(there) &&
          (mPaid[id] ?? 0) == (nowPaid[id] ?? 0) &&
          (tPaid[id] ?? 0) == (nowPaid[id] ?? 0)) {
        debt['repaid'] = repaid(here);
      } else {
        final hereOther = repaid(here) - (mPaid[id] ?? 0);
        final thereOther = repaid(there) - (tPaid[id] ?? 0);
        final oldOther = repaid(old) - (bPaid[id] ?? 0);
        final other = hereOther == thereOther
            ? hereOther
            : old == null
            ? math.max(hereOther, thereOther)
            : hereOther + thereOther - oldOther;
        final amount = debt['amount'] as int;
        debt['repaid'] = (other + (nowPaid[id] ?? 0)).clamp(0, amount);
      }
      if (debt['status'] == 'forgiven') continue;
      if (debt['repaid'] == debt['amount']) {
        debt['status'] = 'repaid';
        debt['closedDate'] ??=
            here['closedDate'] ?? there['closedDate'] ?? _lastPaid(merged, id);
      } else if (debt['status'] == 'repaid') {
        debt['status'] = 'active';
        debt['closedDate'] = null;
      }
    }
    if (merged.containsKey('debts')) merged['debts'] = rows;
  }

  /// Paying back borrowed money is a transfer, which names its debt in its id.
  static final _repaymentId = RegExp(r'^debt-repay-(.+)-\d+$');
  static String? _debtPaidBy(BookJson entry) =>
      entry['settlesDebtId'] as String? ??
      _repaymentId.firstMatch('${entry['id']}')?.group(1);

  Object? _lastPaid(BookJson book, String debt) {
    String? last;
    for (final entry in _rows(book, 'entries')) {
      final date = '${entry['date']}';
      if (_debtPaidBy(entry) == debt &&
          (last == null || date.compareTo(last) > 0)) {
        last = date;
      }
    }
    return last;
  }

  /// Brings back anything a kept record cannot be shown without, such as the
  /// account of a payment added while the other device deleted that account.
  void _restoreNeeded(BookJson merged, List<BookJson> sources) {
    bool restore(String kind, Object? id) {
      if (id is! String || id.isEmpty) return false;
      if (_rows(merged, kind).any((row) => row['id'] == id)) return false;
      for (final source in sources) {
        for (final row in _rows(source, kind)) {
          if (row['id'] != id) continue;
          merged[kind] = [..._rows(merged, kind), row];
          clashed = true;
          return true;
        }
      }
      return false;
    }

    var changed = true;
    while (changed) {
      changed = false;
      void need(String kind, Object? id) {
        if (restore(kind, id)) changed = true;
      }

      for (final entry in _rows(merged, 'entries')) {
        need('entries', entry['refund']);
        for (final p in (entry['postings'] as List?) ?? const []) {
          need('accounts', (p as List).first);
        }
      }
      for (final item in _rows(merged, 'items')) {
        need('accounts', item['account']);
        need('accounts', item['destinationAccount']);
      }
      for (final debt in _rows(merged, 'debts')) {
        need('accounts', debt['accountId']);
      }
      for (final loan in _rows(merged, 'goldLoans')) {
        need('accounts', loan['id']);
        for (final p in _rows(loan, 'payments')) {
          need('accounts', p['account']);
        }
      }
      for (final kind in _listChildren) {
        for (final row in _rows(merged, kind)) {
          need('lists', row['listId']);
          need('listEntries', row['refundOfEntryId']);
          for (final key in ['payerMemberId', 'fromMemberId', 'toMemberId']) {
            need('listMembers', row[key]);
          }
          for (final share in _rows(row, _entryShares)) {
            need('listMembers', share['memberId']);
          }
        }
      }
    }
  }

  /// Puts each list expense's items and shares inside it while merging, so a
  /// split always adds up to its own expense.
  static BookJson _embed(BookJson book) {
    final result = {...book};
    final entries = _rows(book, 'listEntries');
    for (final key in [_entryItems, _entryShares]) {
      final rows = _rows(book, key);
      for (final entry in entries) {
        final own = [
          for (final row in rows)
            if (row['entryId'] == entry['id']) row,
        ];
        if (own.isNotEmpty) entry[key] = own;
      }
      result.remove(key);
    }
    if (book.containsKey('listEntries')) result['listEntries'] = entries;
    return result;
  }

  static BookJson _flatten(BookJson book) {
    final entries = _rows(book, 'listEntries');
    final items = <BookJson>[], shares = <BookJson>[];
    for (final entry in entries) {
      items.addAll(_rows({'x': entry.remove(_entryItems)}, 'x'));
      shares.addAll(_rows({'x': entry.remove(_entryShares)}, 'x'));
    }
    return {
      ...book,
      'listEntries': entries,
      _entryItems: items,
      _entryShares: shares,
    };
  }
}
