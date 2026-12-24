/// A copy of the book kept on this phone.
class EarlierCopy {
  const EarlierCopy({
    required this.id,
    required this.at,
    required this.reason,
    required this.accounts,
    required this.records,
  });

  final int id;
  final DateTime at;
  final CopyReason reason;
  final int accounts, records;
}

enum CopyReason {
  /// The first copy of a day.
  daily,

  /// This phone's book, before another device's changes came in.
  phone,

  /// The cloud's book, when both sides had changed the same thing.
  cloud,

  /// The book as it was before an earlier copy was brought back.
  restore,

  /// The book as it was before records from another book were added.
  added,
}

/// Copies this phone keeps so that a mistake can be undone.
abstract interface class EarlierCopies {
  /// Newest first.
  Future<List<EarlierCopy>> list();

  /// Shows the copy [id] in the open book. The present book is kept first.
  /// False when that copy is gone.
  Future<bool> bringBack(int id);
}
