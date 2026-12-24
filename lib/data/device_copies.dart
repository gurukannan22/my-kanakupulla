import 'dart:convert';

import '../application/app_controller.dart';
import '../application/earlier_copies.dart';
import 'exact_book.dart';
import 'local_db.dart';

/// How many of the newest copies are kept whatever their age.
const _newest = 10;

/// How long one copy a day is kept.
const _daily = Duration(days: 30);

/// Earlier copies in the owner's own database.
class DeviceCopies implements EarlierCopies {
  DeviceCopies(this._db, this._book, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final LocalDatabase _db;
  final AppController _book;
  final DateTime Function() _now;

  @override
  Future<List<EarlierCopy>> list() async => [
    for (final r in await _db.bookCopies())
      EarlierCopy(
        id: r['id'] as int,
        at: DateTime.parse(r['at'] as String).toLocal(),
        reason: CopyReason.values.asNameMap()[r['reason']] ?? CopyReason.daily,
        accounts: r['accounts'] as int,
        records: r['records'] as int,
      ),
  ];

  /// Keeps today's copy of the open book, if there is none yet. Checked first,
  /// because writing out a large book slows down opening the app.
  Future<void> keepToday() async {
    final today = _day(_now());
    if ((await list()).any((c) => _day(c.at) == today)) return;
    await keep(exactBook(_book), CopyReason.daily);
  }

  /// Keeps [text]. Unless it is [important], one copy a day is enough.
  Future<void> keep(
    String text,
    CopyReason reason, {
    bool important = false,
  }) async {
    final at = _now();
    final all = await list();
    final today = all.where((c) => _day(c.at) == _day(at));
    if (!important && today.isNotEmpty) return;
    final json = (jsonDecode(text) as Map)['book'] as Map;
    final accounts = [
      for (final a in json['accounts'] as List? ?? const [])
        if (const {'asset', 'liability'}.contains((a as Map)['kind'])) a,
    ];
    final records = (json['entries'] as List? ?? const []).length;
    // The blank book of a new phone is not worth keeping.
    if (!important && records == 0 && accounts.length < 2) return;
    if (all.isNotEmpty) {
      final last = await _db.bookCopy(all.first.id);
      if (last != null && sameExactBook(last, text)) return;
    }
    await _db.addBookCopy(
      book: text,
      at: at,
      reason: reason.name,
      accounts: accounts.length,
      records: records,
    );
    await _prune(at);
  }

  Future<void> _prune(DateTime at) async {
    final days = <int>{};
    final drop = <int>[];
    for (final (i, c) in (await list()).indexed) {
      final first = days.add(_day(c.at));
      if (i >= _newest && !(first && at.difference(c.at) <= _daily)) {
        drop.add(c.id);
      }
    }
    await _db.deleteBookCopies(drop);
  }

  @override
  Future<bool> bringBack(int id) async {
    final text = await _db.bookCopy(id);
    if (text == null) return false;
    // Opened first, so a damaged copy changes nothing.
    bookFromExact(text, _book.profileName).dispose();
    await keep(exactBook(_book), CopyReason.restore, important: true);
    showExactBook(_book, text);
    return true;
  }

  static int _day(DateTime at) => at.year * 10000 + at.month * 100 + at.day;
}
