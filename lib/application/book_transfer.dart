/// Another book whose records can be added to the open one.
class OtherBook {
  const OtherBook({
    required this.accounts,
    required this.records,
    required this.add,
  });

  final int accounts, records;

  /// Adds these records to the open book. Nothing already there is removed or
  /// changed, and adding the same records again repeats nothing.
  final Future<void> Function() add;
}

/// The file needs a password. [wrong] when the one given did not open it.
class BackupLocked implements Exception {
  const BackupLocked({this.wrong = false});
  final bool wrong;
}

/// Moves whole books in and out of the open one.
abstract interface class BookTransfer {
  /// Records saved on this phone before signing in was required. Null when
  /// there are none, or once they were added to an account.
  OtherBook? get beforeSignIn;

  /// Whether the owner chose to leave [beforeSignIn] out for now.
  bool get leftOut;
  Future<void> leaveOut();

  /// The open book as the text of a backup file. An empty [password] leaves
  /// the file readable by anyone who has it.
  Future<String> backupFile({String password = ''});

  /// Reads a backup file. Throws [BackupLocked] when it needs a password,
  /// `NewerCloudCopy` when a newer app wrote it, and a [FormatException] when
  /// it is not a backup.
  Future<OtherBook> openFile(String text, {String password = ''});
}
