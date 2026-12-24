import 'dart:convert';

import '../application/app_controller.dart';
import '../application/cloud_backup.dart';
import 'book_merge.dart';
import 'local_book.dart';

/// Device-only parts of the book. Found payments never leave the phone.
const _deviceOnly = ['captures', 'captureApps', 'payeeRules'];

/// The whole book as text, without the device-only parts.
///
/// Cloud copies, sync points and earlier copies all hold this text.
String exactBook(AppController book) {
  final json = jsonDecode(encodeBook(book)) as Map<String, dynamic>;
  _deviceOnly.forEach(json.remove);
  return jsonEncode({'book': json, 'autoSave': book.captureAutoSaveLimit});
}

/// Opens a book written by [exactBook].
AppController bookFromExact(String text, String profileName) {
  final json = jsonDecode(text) as Map<String, dynamic>;
  return decodeBook(jsonEncode(json['book']), profileName)
    ..setCaptureAutoSaveLimit((json['autoSave'] as num?)?.toInt());
}

BookJson _bookIn(String text) =>
    (jsonDecode(text) as Map<String, dynamic>)['book'] as BookJson;

/// Whether two texts from [exactBook] hold the same records.
bool sameExactBook(String a, String b) =>
    a == b || bookFingerprint(_bookIn(a)) == bookFingerprint(_bookIn(b));

/// Puts two texts from [exactBook] together. [base] is the last text both
/// sides had, or null when that is not known.
CloudMerge mergeExactBooks({
  required String mine,
  required String theirs,
  required String? base,
  required String profileName,
}) {
  final merged = mergeBooks(
    base: base == null ? null : _bookIn(base),
    mine: _bookIn(mine),
    theirs: _bookIn(theirs),
  );
  // Opened once, so it is compared the way the app will save it.
  final opened = decodeBook(jsonEncode(merged.book), profileName)
    ..setCaptureAutoSaveLimit(
      ((jsonDecode(mine) as Map)['autoSave'] as num?)?.toInt(),
    );
  final book = exactBook(opened);
  opened.dispose();
  return CloudMerge(
    book: book,
    cloud: theirs,
    changesPhone: !sameExactBook(book, mine),
    sameAsCloud: sameExactBook(book, theirs),
    risky: merged.clashed || merged.removed > 0,
  );
}

/// Shows [restored] in the open [book] and disposes it. Found payments and
/// payee rules stay on the phone, never in a copy. Saved, skipped and dismissed
/// payments are kept too, or a second message about one would offer it again.
void showBook(AppController book, AppController restored) {
  final queue = book.captureQueue;
  final rules = book.payeeRules.values.toList();
  book.restorePersonal(restored);
  restored.dispose();
  final accounts = {for (final a in book.ledger.accountsFor('me')) a.id};
  final records = {for (final t in book.ledger.transactionsFor('me')) t.id};
  // A payment whose record is not in this book waits to be saved again.
  for (final c in queue.captures) {
    if (c.transactionId case final id? when !records.contains(id)) {
      queue.onTransactionDeleted(id);
    }
  }
  book.loadCaptures(
    captures: queue.captures,
    appLinkedAccounts: {
      for (final e in queue.appLinkedAccounts.entries)
        if (accounts.contains(e.value)) e.key: e.value,
    },
    rules: rules.where(
      (r) => r.accountId == null || accounts.contains(r.accountId),
    ),
  );
}

/// Shows a text from [exactBook], keeping this phone's own settings.
void showExactBook(AppController book, String text) => showBook(
  book,
  bookFromExact(text, book.profileName)
    ..autoSms = book.autoSms
    ..setCaptureAutoSaveLimit(book.captureAutoSaveLimit),
);
