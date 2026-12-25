import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/domain/payment_capture.dart';
import 'package:finance_app/domain/payment_capture_rules.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:flutter_test/flutter_test.dart';

const _ref = '434512345678';
const _hdfc =
    'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
    'On 05/12/26 Ref $_ref';
final _at = DateTime(2026, 12, 5, 10, 22);

const _bank = LedgerAccount(
  id: 'hdfc',
  name: 'HDFC 1234',
  kind: AccountKind.asset,
  openingPaise: 0,
  ownerId: 'me',
  visibility: Visibility.private,
  icon: 'bank',
);
const _lite = LedgerAccount(
  id: 'lite',
  name: 'UPI Lite',
  kind: AccountKind.asset,
  openingPaise: 0,
  ownerId: 'me',
  visibility: Visibility.private,
  icon: 'wallet',
);

AppController _book({List<LedgerAccount> accounts = const [_bank]}) {
  final app = AppController(
    repo: InMemoryLedger(),
    profileName: 'Balli',
    local: true,
  );
  addTearDown(app.dispose);
  for (final a in accounts) {
    expect(app.addAccount(a), isTrue);
  }
  return app;
}

String _receive(AppController app, String text, {String key = 'sms-1'}) {
  app.ingestCapturedMessages([
    (
      key: key,
      source: CaptureSource.sms,
      sender: 'VM-HDFCBK',
      text: text,
      receivedAt: _at,
      possibleDuplicate: false,
    ),
  ]);
  return app.captureQueue.captures.first.id;
}

StatementLine _row(int signed, {String ref = _ref}) => StatementLine(
  'statement-v2:file:abc:1:row$signed$ref',
  DateTime(2026, 12, 5),
  'UPI-SARAVANA BHAVAN-SARAVANA@OKAXIS-$ref-UPI',
  signed,
);

void main() {
  group('a category picked on the pop-up', () {
    test('saves the payment once, with the matched account', () {
      final app = _book();
      final id = _receive(app, _hdfc);
      final saved = app.applyCaptureChoices({'sms-1': 'Snacks'});
      final record = app.transactions.singleWhere((t) => t.id == saved.single);
      expect(record.category, 'Snacks');
      expect(record.kind, TransactionKind.expense);
      expect(record.postings.first.accountId, 'hdfc');
      expect(record.postings.first.amountPaise, -25000);
      expect(app.captureQueue[id]!.status, CaptureStatus.recorded);
      expect(app.payeeRules.values.single.category, 'Snacks');

      expect(app.applyCaptureChoices({'sms-1': 'Fuel'}), isEmpty);
      expect(app.transactions, hasLength(1));
    });

    test('waits with the category when no account matches', () {
      final app = _book(accounts: const [_bank]);
      app.ingestCapturedMessages([
        (
          key: 'gpay-1',
          source: CaptureSource.notification,
          sender: 'com.google.android.apps.nbu.paisa.user',
          text: '₹90 paid to Tea Stall',
          receivedAt: _at,
          possibleDuplicate: false,
        ),
      ]);
      final id = app.captureQueue.captures.single.id;
      expect(app.applyCaptureChoices({'gpay-1': 'Snacks'}), isEmpty);
      expect(app.transactions, isEmpty);
      final draft = app.captureDraft(id)!;
      expect(draft.category, 'Snacks');
      expect(draft.categories.first, 'Snacks');
      expect(app.saveCapture(id, accountId: 'hdfc'), isNotNull);
      expect(app.transactions.single.category, 'Snacks');
    });

    test('an unknown prompt or empty category changes nothing', () {
      final app = _book();
      _receive(app, _hdfc);
      expect(app.applyCaptureChoices({'gone': 'Food', 'sms-1': ' '}), isEmpty);
      expect(app.capturesToReview, hasLength(1));
    });

    test('a shop guess gives way to a rule, a pop-up pick survives it', () {
      final guessApp = _book()
        ..saveItem(
          const PlannerItem(
            id: 'rule-bhavan',
            workspace: 'me',
            type: PlanType.rule,
            title: 'saravana',
            note: 'Office lunch',
          ),
        );
      final guessId = _receive(guessApp, _hdfc);
      final guessDraft = guessApp.captureDraft(guessId)!;
      expect(guessDraft.category, 'Dining out');
      expect(guessDraft.categoryPicked, isFalse);
      expect(guessApp.saveCapture(guessId), isNotNull);
      expect(guessApp.transactions.single.category, 'Office lunch');

      final pickedApp = _book(accounts: const [_bank])
        ..saveItem(
          const PlannerItem(
            id: 'rule-tea',
            workspace: 'me',
            type: PlanType.rule,
            title: 'tea stall',
            note: 'Dining out',
          ),
        );
      pickedApp.ingestCapturedMessages([
        (
          key: 'gpay-2',
          source: CaptureSource.notification,
          sender: 'com.google.android.apps.nbu.paisa.user',
          text: '₹90 paid to Tea Stall',
          receivedAt: _at,
          possibleDuplicate: false,
        ),
      ]);
      final pickedId = pickedApp.captureQueue.captures.single.id;
      expect(pickedApp.applyCaptureChoices({'gpay-2': 'Snacks'}), isEmpty);
      final pickedDraft = pickedApp.captureDraft(pickedId)!;
      expect(pickedDraft.category, 'Snacks');
      expect(pickedDraft.categoryPicked, isTrue);
      expect(pickedApp.saveCapture(pickedId, accountId: 'hdfc'), isNotNull);
      expect(pickedApp.transactions.single.category, 'Snacks');
    });
  });

  group('hints for the pop-up', () {
    LedgerTransaction spent(String title, String category, int day) =>
        LedgerTransaction(
          id: '$title$day',
          workspaceId: 'me',
          title: title,
          date: DateTime(2026, 12, day),
          kind: TransactionKind.expense,
          category: category,
          postings: const [Posting('hdfc', -100), Posting('expense', 100)],
        );

    test('follow the order the app itself suggests in', () {
      final hints = buildCaptureHints(
        [
          spent('Tea Stall', 'Food', 1),
          spent('Tea Stall', 'Snacks', 2),
          spent('Ravi', 'Gifts', 3),
          spent('Mystery', 'Other', 4),
        ],
        [
          PayeeRule(
            payeeKey: 'ravi',
            category: 'Rent',
            updatedAt: _at,
            pinned: true,
          ),
          PayeeRule(payeeKey: 'tea stall', category: 'Food', updatedAt: _at),
          PayeeRule(
            payeeKey: 'milk@upi',
            category: 'Groceries',
            updatedAt: _at,
          ),
        ],
      );
      expect(hints.payees, [
        (payee: 'ravi', category: 'Rent'),
        (payee: 'tea stall', category: 'Snacks'),
        (payee: 'milk@upi', category: 'Groceries'),
      ]);
      expect(hints.top, hasLength(3));
      expect(hints.top, isNot(contains('Other')));
      expect(hints.words['swiggy'], 'Food delivery');
      expect(hints.words['zomato'], 'Food delivery');
      expect(hints.words['swiggy instamart'], 'Groceries');
      final wordOrder = hints.words.keys.toList();
      expect(
        wordOrder.indexOf('swiggy instamart'),
        lessThan(wordOrder.indexOf('swiggy')),
      );
    });
  });

  group('statement rows and payment alerts', () {
    test('a row the pop-up saved is not imported again', () {
      final app = _book();
      final id = _receive(app, _hdfc);
      final recordId = app.saveCapture(id, category: 'Food');
      final row = _row(-25000);
      expect(app.recordedFromAlert(row, _bank)?.id, recordId);
      expect(app.addStatementLine(row, _bank, 'hdfc.csv'), isFalse);
      expect(app.transactions, hasLength(1));

      // A refund repeats the reference with the opposite sign.
      expect(app.recordedFromAlert(_row(25000), _bank), isNull);
      expect(app.recordedFromAlert(_row(-9000), _bank), isNull);
      expect(app.recordedFromAlert(_row(-25000), _lite), isNull);
      expect(
        app.recordedFromAlert(_row(-25000, ref: '1$_ref'), _bank),
        isNull,
        reason: 'a longer number is not the reference',
      );
    });

    test('deleting the saved payment offers the row again', () {
      final app = _book();
      final recordId = app.saveCapture(_receive(app, _hdfc), category: 'Food')!;
      app.undoSavedCaptures([recordId]);
      expect(app.recordedFromAlert(_row(-25000), _bank), isNull);
    });

    test('adding a row closes the payment still waiting', () {
      final app = _book();
      final id = _receive(app, _hdfc);
      expect(app.addStatementLine(_row(-9000), _bank, 'hdfc.csv'), isTrue);
      expect(app.capturesToReview, hasLength(1), reason: 'another amount');
      expect(app.addStatementLine(_row(-25000), _bank, 'hdfc.csv'), isTrue);
      expect(app.capturesToReview, isEmpty);
      final record = app.transactions.singleWhere(
        (t) => t.id == app.captureQueue[id]!.transactionId,
      );
      expect(record.amountPaise, 25000);
      app.undoSavedCaptures([record.id]);
      expect(app.capturesToReview, hasLength(1));
    });
  });

  group('UPI Lite top-ups', () {
    const topUp =
        'Rs.500.00 debited from A/c XX1234 to add money to UPI Lite on '
        '05-12-26. Ref 434512345691';

    test('save in one tap as a transfer from the bank to the wallet', () {
      final app = _book(accounts: const [_bank, _lite]);
      final id = _receive(app, topUp);
      expect(app.capturesToReview.single.id, id);
      expect(app.canSaveCapture(id), isTrue);
      app.saveCapture(id);
      final record = app.transactions.single;
      expect(record.kind, TransactionKind.transfer);
      expect(record.postings.first.accountId, 'hdfc');
      expect(record.postings.last.accountId, 'lite');
      expect(record.postings.last.amountPaise, 50000);
      expect(app.capturesToReview, isEmpty);
    });

    test('wait for details without a wallet, and never become spending', () {
      final app = _book();
      final id = _receive(app, topUp);
      expect(app.canSaveCapture(id), isFalse);
      expect(app.captureDraft(id)!.kind, TransactionKind.transfer);
      expect(app.applyCaptureChoices({'sms-1': 'Food'}), isEmpty);
      expect(app.transactions, isEmpty);
    });
  });
}
