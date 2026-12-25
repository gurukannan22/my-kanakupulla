import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/application/together_repository.dart';
import 'package:finance_app/data/exact_book.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/data/together_lists_wire.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/domain/payment_capture.dart';
import 'package:finance_app/domain/statistics_period.dart';
import 'package:flutter_test/flutter_test.dart';

final _day = DateTime(2026, 12, 5, 10, 22);

AppController _book() {
  final repo = InMemoryLedger();
  for (final (id, kind) in [
    ('bank', AccountKind.asset),
    ('expense', AccountKind.expense),
    ('income', AccountKind.income),
    ('equity', AccountKind.equity),
  ]) {
    repo.addAccount(
      LedgerAccount(
        id: id,
        name: id == 'bank' ? 'HDFC Bank' : id,
        kind: kind,
        ownerId: 'me',
        openingPaise: id == 'bank' ? 1000000 : 0,
      ),
    );
  }
  final app = AppController(repo: repo, profileName: 'Leo', local: true);
  addTearDown(app.dispose);
  return app;
}

LedgerAccount _bank(AppController app) =>
    app.accounts.firstWhere((a) => a.id == 'bank');

LedgerTransaction _record(AppController app, String id) =>
    app.transactions.firstWhere((t) => t.id == id);

LedgerTransaction _spend(
  String id,
  int paise, {
  String? refundOf,
  List<String> labels = const [],
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: _day,
  kind: TransactionKind.expense,
  category: 'Food',
  accountLabel: 'HDFC Bank',
  refundOf: refundOf,
  labels: labels,
  postings: [Posting('bank', -paise), Posting('expense', paise)],
);

LedgerTransaction _resized(LedgerTransaction t, int paise) =>
    t.revised(amount: paise);

CapturedMessage _credit({String from = 'Arun', String ref = '123456789012'}) =>
    (
      key: 'k',
      source: CaptureSource.sms,
      sender: 'VM-HDFCBK',
      text:
          'Rs.500.00 credited to HDFC Bank a/c XX1234 from $from UPI Ref $ref',
      receivedAt: _day,
      possibleDuplicate: false,
    );

Debt _lent({int amount = 50000, int repaid = 0}) => Debt(
  id: 'd1',
  workspaceId: 'me',
  kind: DebtKind.lent,
  person: 'Arun',
  amountPaise: amount,
  repaidPaise: repaid,
  date: _day,
);

({AppList list, ListMember me, ListMember other}) _split(AppController app) {
  final list = app.createSplitList(
    name: 'Trip',
    initialMembers: const [(name: 'Divya', upiId: null)],
  );
  final members = app.membersForList(list.id);
  return (
    list: list,
    me: members.firstWhere((m) => m.isMe),
    other: members.firstWhere((m) => !m.isMe),
  );
}

void main() {
  group('statement repayments', () {
    test('close the payment waiting for the same UPI reference', () {
      final app = _book()..addDebt(_lent());
      app.ingestCapturedMessages([_credit()]);
      final line = StatementLine('s1', _day, 'UPI/ARUN/123456789012', 50000);
      expect(
        app.addStatementLineAsDebtRepayment(
          line,
          _bank(app),
          'csv',
          app.debts.single,
        ),
        isTrue,
      );
      expect(app.capturesToReview, isEmpty);
      expect(app.debts.single.status, DebtStatus.repaid);
    });

    test('are refused when a payment alert already saved them', () {
      final app = _book();
      app.ingestCapturedMessages([_credit()]);
      expect(
        app.saveCapture(
          app.captureQueue.captures.single.id,
          accountId: 'bank',
          category: 'Gift',
        ),
        isNotNull,
      );
      app.addDebt(_lent());
      final split = _split(app);
      app.addSplitEntry(
        listId: split.list.id,
        title: 'Hotel',
        date: _day,
        payerMemberId: split.me.id,
        originalMinor: 100000,
        participants: [split.me, split.other],
      );
      final line = StatementLine('s1', _day, 'UPI/ARUN/123456789012', 50000);
      expect(
        app.addStatementLineAsDebtRepayment(
          line,
          _bank(app),
          'csv',
          app.debts.single,
        ),
        isFalse,
      );
      expect(
        app.addStatementLineAsSplitRepayment(
          line,
          _bank(app),
          'csv',
          list: split.list,
          fromMember: split.other,
          toMe: split.me,
        ),
        isFalse,
      );
      expect(app.transactions, hasLength(1));
      expect(app.debts.single.repaidPaise, 0);
    });
  });

  group('repeated payment messages', () {
    for (final skipped in [false, true]) {
      test(
        'undo import restores a ${skipped ? 'skipped' : 'pending'} alert',
        () {
          final app = _book();
          const ref = '123456789012';
          final capture = app.captureQueue
              .ingest(
                ParsedMoneyMessage(
                  source: CaptureSource.sms,
                  sender: 'HDFCBK',
                  direction: CaptureDirection.debit,
                  amountPaise: 25000,
                  upiRef: ref,
                  receivedAt: _day,
                ),
              )
              .capture!;
          if (skipped) app.skipCapture(capture.id);
          final bank = _bank(app);
          final line = StatementLine(
            'undo-import',
            _day,
            'Shop UPI $ref',
            -25000,
          );
          List<String> add() =>
              app.addImportLines([(line, bank)], 'csv', sms: false);
          final ids = add();
          expect(ids, hasLength(1));
          expect(app.captureQueue[capture.id]?.status, CaptureStatus.recorded);
          expect(app.undoImport(ids), 0);
          expect(
            app.captureQueue[capture.id]?.status,
            skipped ? CaptureStatus.skipped : CaptureStatus.pending,
          );
          expect(app.matchedImports.values, isNot(contains(ids.single)));
          expect(add(), ids);
        },
      );
    }

    test('a reference that arrives after saving stops a statement copy', () {
      final app = _book();
      final capture = app.captureQueue
          .ingest(
            ParsedMoneyMessage(
              source: CaptureSource.notification,
              sender: 'com.google.android.apps.nbu.paisa.user',
              direction: CaptureDirection.debit,
              amountPaise: 25000,
              payeeName: 'Tea Shop',
              receivedAt: _day,
            ),
          )
          .capture!;
      final saved = app.saveCapture(
        capture.id,
        accountId: 'bank',
        category: 'Food',
      )!;
      app.ingestCapturedMessages([
        (
          key: 'k2',
          source: CaptureSource.sms,
          sender: 'VM-HDFCBK',
          text:
              'Sent Rs.250.00\nFrom HDFC Bank A/C *1234\nTo Tea Shop\n'
              'On 05/12/26\nRef 633912345678',
          receivedAt: _day.add(const Duration(seconds: 20)),
          possibleDuplicate: false,
        ),
      ]);
      expect(app.captureQueue.captures, hasLength(1));
      final line = StatementLine('s1', _day, 'UPI-TEA-633912345678', -25000);
      expect(app.recordedFromAlert(line, _bank(app))?.id, saved);
      expect(app.addStatementLine(line, _bank(app), 'csv'), isFalse);
    });

    test('saved and skipped payments survive a merge from the cloud', () {
      final app = _book();
      app.ingestCapturedMessages([_credit()]);
      final id = app.captureQueue.captures.single.id;
      app.saveCapture(id, accountId: 'bank', category: 'Gift');
      app.ingestCapturedMessages([_credit(from: 'Mala', ref: '999999999999')]);
      final other = app.capturesToReview.single.id;
      app.skipCapture(other);

      showExactBook(app, exactBook(app));

      expect(app.captureQueue[id]?.status, CaptureStatus.recorded);
      expect(app.captureQueue[other]?.status, CaptureStatus.skipped);
      app.ingestCapturedMessages([_credit()]);
      expect(app.capturesToReview, isEmpty);
    });

    test('a payment whose record the other phone deleted waits again', () {
      final app = _book();
      final without = exactBook(app);
      app.ingestCapturedMessages([_credit()]);
      final id = app.captureQueue.captures.single.id;
      app.saveCapture(id, accountId: 'bank', category: 'Gift');
      showExactBook(app, without);
      expect(app.captureQueue[id]?.status, CaptureStatus.pending);
    });
  });

  group('debts', () {
    test('a payment larger than what is left is not linked', () {
      final app = _book()..addDebt(_lent(amount: 100000, repaid: 60000));
      expect(app.lentDebtCandidatesForInflow(50000, title: 'Arun'), isEmpty);
      expect(app.applyDebtRepaymentProgress('d1', 50000), isFalse);
      expect(
        app.addStatementLineAsDebtRepayment(
          StatementLine('s1', _day, 'ARUN', 50000),
          _bank(app),
          'csv',
          app.debts.single,
        ),
        isFalse,
      );
      expect(app.transactions, isEmpty);
      expect(app.debts.single.repaidPaise, 60000);
    });

    test('deleting an imported repayment gives back exactly its amount', () {
      final app = _book()..addDebt(_lent(amount: 100000, repaid: 20000));
      app.addStatementLineAsDebtRepayment(
        StatementLine('s1', _day, 'ARUN', 80000),
        _bank(app),
        'csv',
        app.debts.single,
      );
      expect(app.debts.single.status, DebtStatus.repaid);
      app.deleteRecord(app.transactions.single);
      expect(app.debts.single.repaidPaise, 20000);
      expect(app.debts.single.status, DebtStatus.active);
    });
  });

  group('split lists follow their record', () {
    for (final (mode, inputs, share) in [
      (SplitMode.equal, const <int>[], 30000),
      (SplitMode.percent, const [2500, 7500], 15000),
      (SplitMode.exact, const [10000, 30000], 15000),
    ]) {
      test('a new amount keeps each part of a ${mode.name} split', () {
        final app = _book()..addTransaction(_spend('hotel', 40000));
        final (:list, :me, :other) = _split(app);
        final entry = app.addSplitEntry(
          listId: list.id,
          title: 'Hotel',
          date: _day,
          payerMemberId: me.id,
          originalMinor: 40000,
          mode: mode,
          participants: [me, other],
          inputValues: inputs.isEmpty
              ? const {}
              : {me.id: inputs[0], other.id: inputs[1]},
          linkedTransactionId: 'hotel',
        )!;
        final old = _record(app, 'hotel');
        app.revise(old, _resized(old, 60000));

        expect(app.entriesForList(list.id).single.amountPaise, 60000);
        final shares = app.sharesForEntry(entry.id);
        expect(shares.fold(0, (sum, s) => sum + s.sharePaise), 60000);
        expect(_record(app, 'hotel').split?.mySharePaise, share);
        expect(app.splitSummary(list.id)!.myNetPaise, 60000 - share);
      });
    }

    test('a locked list keeps its amount', () {
      final app = _book()..addTransaction(_spend('hotel', 40000));
      final (:list, :me, :other) = _split(app);
      app.addSplitEntry(
        listId: list.id,
        title: 'Hotel',
        date: _day,
        payerMemberId: me.id,
        originalMinor: 40000,
        participants: [me, other],
        linkedTransactionId: 'hotel',
      );
      expect(app.setSplitListLocked(list.id, true), isTrue);
      final old = _record(app, 'hotel');
      expect(() => app.revise(old, _resized(old, 60000)), throwsStateError);
      expect(_record(app, 'hotel').amountPaise, 40000);
    });

    test('a settlement takes the new amount of its record', () {
      final app = _book()..addTransaction(_spend('hotel', 40000));
      final (:list, :me, :other) = _split(app);
      app.addSplitEntry(
        listId: list.id,
        title: 'Hotel',
        date: _day,
        payerMemberId: me.id,
        originalMinor: 40000,
        participants: [me, other],
        linkedTransactionId: 'hotel',
      );
      app.recordSplitPayment(
        listId: list.id,
        fromMemberId: other.id,
        toMemberId: me.id,
        amountPaise: 20000,
        date: _day,
        accountId: 'bank',
      );
      final paid = app.transactions.firstWhere(
        (t) => t.kind == TransactionKind.repayment,
      );
      app.revise(paid, _resized(paid, 15000));
      expect(app.splitSummary(list.id)!.myNetPaise, 5000);
      expect(app.listById(list.id)!.status, ListStatus.active);
    });
  });

  test('a refund lowers the label of its purchase', () {
    final records = [
      _spend('shoes', 10000, labels: ['Trip']),
      _spend('back', -4000, refundOf: 'shoes'),
    ];
    final span = StatSpan(DateTime(2026, 12), DateTime(2026, 12, 31));
    final before = StatSpan(DateTime(2026, 11), DateTime(2026, 11, 30));
    final groups = groupStats(
      cashEntries(records),
      span,
      before,
      by: StatGroup.label,
    );
    expect(groups.map((g) => (g.name, g.amount)), [('Trip', 6000)]);
  });

  group('Together lists', () {
    AppList list(String id, {String? name}) => AppList(
      id: id,
      workspaceId: 'together',
      name: name ?? id,
      type: ListType.shopping,
      visibility: ListVisibility.together,
      createdAt: _day,
      updatedAt: _day,
    );
    ListItem item(String id, {String name = 'Milk', String unit = ''}) =>
        ListItem(
          id: id,
          listId: 'l1',
          name: name,
          quantityMilli: 1000,
          unit: unit,
          carriedFromListId: 'not-shared',
          sortOrder: 0,
          updatedAt: _day,
        );
    Future<TogetherRows> rows(TogetherListsSnapshot lists) => togetherRows(
      lists,
      workspaceId: 'w',
      owner: 'u',
      uuidFor: (kind, id) async => '$kind-$id',
    );

    test('a value the tables refuse is cut or left out', () async {
      final read = await rows(
        TogetherListsSnapshot(
          lists: [list('l1', name: 'n' * 100)],
          items: [item('i1', name: ' ', unit: 'u' * 30)],
          members: [
            ListMember(
              id: 'm1',
              listId: 'l1',
              name: 'm' * 70,
              userId: 'partner',
              joinedAt: _day,
              leftAt: _day.subtract(const Duration(days: 1)),
            ),
          ],
        ),
      );
      expect(read['lists']!.values.single['name'], 'n' * 80);
      final saved = read['list_items']!.values.single;
      expect(saved['name'], 'Item');
      expect(saved['unit'], 'u' * 24);
      expect(saved['carried_from_list_id'], isNull);
      final member = read['list_members']!.values.single;
      expect(member['name'], 'm' * 60);
      expect(member['user_id'], isNull);
      expect(member['left_at'], member['joined_at']);
    });

    test('only what this phone changed is sent', () async {
      final shared = await rows(
        TogetherListsSnapshot(
          lists: [list('l1'), list('l2')],
          items: [item('i1'), item('i2'), item('i3')],
        ),
      );
      final changes = togetherChanges(
        shared,
        await rows(
          TogetherListsSnapshot(
            lists: [list('l1')],
            items: [
              item('i1', name: 'Curd'),
              item('i2'),
              item('i4'),
            ],
          ),
        ),
      );
      expect(changes.added.keys, ['list_items']);
      expect(changes.added['list_items']!.single['local_id'], 'i4');
      expect(changes.changed.single.key, {'id': 'listitem-i1'});
      expect(changes.changed.single.values, {'name': 'Curd'});
      expect(changes.removed.map((r) => r.key['id']), [
        'list-l2',
        'listitem-i3',
      ]);
    });

    test('rows of a deleted list go with it', () async {
      final shared = await rows(
        TogetherListsSnapshot(lists: [list('l1')], items: [item('i1')]),
      );
      final changes = togetherChanges(
        shared,
        await rows(const TogetherListsSnapshot()),
      );
      expect(changes.removed.map((r) => r.table), ['lists']);
    });

    test('a change that failed is sent with the next one', () async {
      final app = _book()..openTogetherSpace('w');
      app.replaceTogetherLists(TogetherListsSnapshot(lists: [list('l1')]));
      final sent = <(int, int)>[];
      var offline = true;
      app.onSyncTogetherLists = (now, shared) async {
        if (offline) throw StateError('offline');
        sent.add((shared.items.length, now.items.length));
      };
      app.addShoppingItem(listId: 'l1', name: 'Milk');
      await pumpEventQueue();
      offline = false;
      app.addShoppingItem(listId: 'l1', name: 'Curd');
      await pumpEventQueue();
      expect(sent, [(0, 2)]);
      await app.sendTogetherLists();
      expect(sent, hasLength(1));
    });

    test('changes are sent one after another', () async {
      final app = _book()..openTogetherSpace('w');
      app.replaceTogetherLists(TogetherListsSnapshot(lists: [list('l1')]));
      final gate = Completer<void>();
      final sent = <(int, int)>[];
      app.onSyncTogetherLists = (now, shared) async {
        sent.add((shared.items.length, now.items.length));
        await gate.future;
      };
      app.addShoppingItem(listId: 'l1', name: 'Milk');
      app.addShoppingItem(listId: 'l1', name: 'Curd');
      gate.complete();
      await pumpEventQueue();
      expect(sent, [(0, 1), (1, 2)]);
    });

    test('a list the partner deleted does not hold back the others', () async {
      ListItem under(String id, String listId) => ListItem(
        id: id,
        listId: listId,
        name: 'Milk',
        sortOrder: 0,
        updatedAt: _day,
      );
      final lists = [list('l1'), list('l2')];
      final changes = togetherChanges(
        await rows(TogetherListsSnapshot(lists: lists)),
        await rows(
          TogetherListsSnapshot(
            lists: [...lists, list('l3')],
            items: [under('a', 'l1'), under('b', 'l2'), under('c', 'l3')],
          ),
        ),
      );
      expect(changes.parentsNeeded('lists'), ['list-l1', 'list-l2']);
      changes.keepOnlyUnder('lists', {'list-l2'});
      expect(changes.added['list_items']!.map((r) => r['local_id']), [
        'b',
        'c',
      ]);
    });

    test('changes for one partner never go to another', () async {
      final app = _book()..openTogetherSpace('w');
      app.replaceTogetherLists(TogetherListsSnapshot(lists: [list('l1')]));
      app.addShoppingItem(listId: 'l1', name: 'Milk');
      expect(app.hasUnsentTogetherLists, isTrue);
      var sent = 0;
      app.onSyncTogetherLists = (now, shared) async => sent++;
      app.openTogetherSpace('other');
      await app.sendTogetherLists();
      expect(sent, 0);
      expect(app.hasUnsentTogetherLists, isFalse);
    });

    test('fetched lists keep the link to this phone\'s record', () {
      final app = _book()
        ..openTogetherSpace('w')
        ..addTransaction(_spend('hotel', 40000));
      final created = app.createSplitList(
        name: 'Trip',
        visibility: ListVisibility.together,
      );
      final me = app.membersForList(created.id).firstWhere((m) => m.isMe);
      app.addSplitEntry(
        listId: created.id,
        title: 'Hotel',
        date: _day,
        payerMemberId: me.id,
        originalMinor: 40000,
        participants: [me],
        linkedTransactionId: 'hotel',
      );
      final local = app.togetherListsSnapshot;
      app.replaceTogetherLists(
        TogetherListsSnapshot(
          lists: local.lists,
          members: local.members,
          entries: [
            for (final e in local.entries)
              e.copyWith(clearLinkedTransactionId: true),
          ],
          entryShares: local.entryShares,
        ),
      );
      expect(
        app.entriesForList(created.id).single.linkedTransactionId,
        'hotel',
      );
    });
  });
}
