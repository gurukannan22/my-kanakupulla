import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/book_transfer.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/application/earlier_copies.dart';
import 'package:finance_app/data/device_book_transfer.dart';
import 'package:finance_app/data/device_copies.dart';
import 'package:finance_app/data/exact_book.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'full_book.dart';

/// Keeps copies in memory instead of the owner's database.
class _Copies implements DeviceCopies {
  final kept = <({String text, CopyReason reason})>[];

  @override
  Future<void> keep(
    String text,
    CopyReason reason, {
    bool important = false,
  }) async => kept.add((text: text, reason: reason));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LedgerAccount _account(String id, {int opening = 0}) => LedgerAccount(
  id: id,
  name: id,
  kind: AccountKind.asset,
  ownerId: 'me',
  openingPaise: opening,
);

LedgerTransaction _spent(String id, int paise) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: DateTime(2026, 12, 1),
  kind: TransactionKind.expense,
  postings: [Posting('cash', -paise), Posting('expense', paise)],
);

void main() {
  const storage = FlutterSecureStorage();
  late AppController app;
  late _Copies copies;
  late DeviceBookTransfer transfer;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    app = decodeBook(null, 'Owner');
    copies = _Copies();
    transfer = DeviceBookTransfer(app, copies, storage);
  });
  tearDown(() => app.dispose());

  Set<String> records() => {
    for (final t in app.ledger.transactionsFor('me')) t.id,
  };

  group('a backup file', () {
    test('brings every kind of record to an empty book', () async {
      final full = fullBook();
      addTearDown(full.dispose);
      final text = await DeviceBookTransfer(full, copies, storage).backupFile();
      final file = await transfer.openFile(text);
      expect(file.records, full.ledger.transactionsFor('me').length);
      await file.add();
      expect(sameExactBook(exactBook(app), exactBook(full)), isTrue);
    });

    test('adds to the present records and keeps a copy first', () async {
      app.addTransaction(_spent('old', 100));
      final text = await transfer.backupFile();
      app
        ..deleteRecord(app.ledger.transactionsFor('me').single)
        ..addTransaction(_spent('new', 200));
      final before = exactBook(app);
      final file = await transfer.openFile(text);
      await file.add();
      expect(records(), {'old', 'new'});
      expect(copies.kept.single.reason, CopyReason.added);
      expect(copies.kept.single.text, before);
      await (await transfer.openFile(text)).add();
      expect(records(), {'old', 'new'}, reason: 'adding twice repeats nothing');
    });

    test('with a password hides the records and needs it', () async {
      app.addTransaction(_spent('secret-lunch', 100));
      final text = await transfer.backupFile(password: 'right');
      expect(text, isNot(contains('secret-lunch')));
      await expectLater(
        transfer.openFile(text),
        throwsA(isA<BackupLocked>().having((e) => e.wrong, 'wrong', false)),
      );
      await expectLater(
        transfer.openFile(text, password: 'other'),
        throwsA(isA<BackupLocked>().having((e) => e.wrong, 'wrong', true)),
      );
      expect((await transfer.openFile(text, password: 'right')).records, 1);
    });

    test('that is wrong or too new changes nothing', () async {
      final before = exactBook(app);
      for (final text in ['', 'hello', '[]', '{}', '{"v":1,"data":{}}']) {
        await expectLater(
          transfer.openFile(text),
          throwsFormatException,
          reason: text,
        );
      }
      await expectLater(
        transfer.openFile('{"format":"kanakupulla-book","v":999,"data":{}}'),
        throwsA(isA<NewerCloudCopy>()),
      );
      expect(exactBook(app), before);
    });
  });

  group('records from before signing in', () {
    Future<AppController?> Function() old(void Function(AppController) fill) =>
        () async {
          final book = decodeBook(null, 'there');
          fill(book);
          return book;
        };

    Future<String?> marker() =>
        storage.read(key: 'kanakupulla.before_sign_in.added');

    test('are offered until they are saved in the account', () async {
      final open = old(
        (b) => b
          ..addAccount(_account('bank', opening: 5000))
          ..addTransaction(_spent('lunch', 100)),
      );
      app.addTransaction(_spent('mine', 200));
      await transfer.findBeforeSignIn(open);
      final offer = transfer.beforeSignIn!;
      expect((offer.records, offer.accounts), (1, 2));
      expect(records(), {'mine'}, reason: 'nothing is added without asking');

      await offer.add();
      expect(records(), {'mine', 'lunch'});
      expect(app.accounts.map((a) => a.id), contains('bank'));
      expect(transfer.beforeSignIn, isNull);
      // Until the phone has saved them, a restart offers them again.
      expect(await marker(), isNull);
      await transfer.bookSaved(app.durableRevision - 1);
      expect(await marker(), isNull);
      await transfer.bookSaved(app.durableRevision);
      expect(await marker(), isNotNull);

      final next = DeviceBookTransfer(app, copies, storage);
      await next.findBeforeSignIn(open);
      expect(next.beforeSignIn, isNull);
    });

    test('bring their cash opening balance when none was set', () async {
      app.addTransaction(_spent('mine', 200));
      await transfer.findBeforeSignIn(
        old(
          (b) => b
            ..editAccount(b.accounts.first, 'Cash', 5000)
            ..addTransaction(_spent('lunch', 100)),
        ),
      );
      await transfer.beforeSignIn!.add();
      expect(app.accounts.firstWhere((a) => a.id == 'cash').openingPaise, 5000);
    });

    test('can be left out and added later', () async {
      final open = old((b) => b.addTransaction(_spent('lunch', 100)));
      await transfer.findBeforeSignIn(open);
      await transfer.leaveOut();
      final next = DeviceBookTransfer(app, copies, storage);
      await next.findBeforeSignIn(open);
      expect(next.leftOut, isTrue);
      expect(next.beforeSignIn!.records, 1);
    });

    test('an empty or unreadable book is not offered', () async {
      await transfer.findBeforeSignIn(() async => throw StateError('locked'));
      expect(transfer.beforeSignIn, isNull);
      expect(await marker(), isNull, reason: 'it is looked for again');
      await transfer.findBeforeSignIn(old((_) {}));
      expect(transfer.beforeSignIn, isNull);
      expect(await marker(), 'empty');
    });
  });
}
