import 'package:finance_app/application/capture_queue.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/domain/payment_capture.dart';
import 'package:finance_app/domain/payment_capture_rules.dart';
import 'package:flutter_test/flutter_test.dart';

const _gpay = 'com.google.android.apps.nbu.paisa.user';
const _phonepe = 'com.phonepe.app';
final _t0 = DateTime(2026, 12, 5, 10, 22);

ParsedMoneyMessage _sms(String text, {DateTime? at, String sender = 'HDFCBK'}) =>
    parseMoneyMessage(
      source: CaptureSource.sms,
      sender: sender,
      text: text,
      receivedAt: at ?? _t0,
    )!;

ParsedMoneyMessage _app(String text, {DateTime? at, String app = _gpay}) =>
    parseMoneyMessage(
      source: CaptureSource.notification,
      sender: app,
      text: text,
      receivedAt: at ?? _t0,
    )!;

ParsedMoneyMessage _hdfcDebit({DateTime? at, String ref = ''}) => _sms(
  'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN On 05/12/26'
  '${ref.isEmpty ? '' : ' Ref $ref'}',
  at: at,
);

LedgerAccount _account(
  String id,
  String name, {
  BankDetails? bank,
  CardDetails? card,
  AccountKind kind = AccountKind.asset,
  Visibility visibility = Visibility.private,
}) => LedgerAccount(
  id: id,
  name: name,
  kind: kind,
  ownerId: 'me',
  bankDetails: bank,
  cardDetails: card,
  visibility: visibility,
);

LedgerTransaction _expense(String title, String category, DateTime date) =>
    LedgerTransaction(
      id: '$title-$date',
      workspaceId: 'me',
      title: title,
      date: date,
      kind: TransactionKind.expense,
      category: category,
      postings: const [Posting('hdfc', -100), Posting('exp', 100)],
    );

void main() {
  group('dedup and merge', () {
    test('SMS and app notification for one payment merge into one', () {
      final queue = CaptureQueue();
      final first = queue.ingest(_hdfcDebit());
      final second = queue.ingest(
        _app(
          '₹250 paid to Saravana Bhavan',
          at: _t0.add(const Duration(seconds: 3)),
        ),
      );
      expect(first.result, IngestResult.added);
      expect(second.result, IngestResult.merged);
      expect(queue.captures, hasLength(1));
      final merged = queue.captures.single;
      expect(merged.mergedFrom, containsAll(['sms', 'notification']));
      expect(merged.payeeName, 'Saravana Bhavan', reason: 'app name wins');
      expect(merged.accountSuffix, '1234', reason: 'SMS knows the account');
      expect(merged.txnTime, _t0);
    });

    test('a matching UPI reference merges regardless of timing', () {
      final queue = CaptureQueue()
        ..ingest(_hdfcDebit(ref: '434512345678'))
        ..ingest(
          _app(
            'Rs.250 sent to Saravana Bhavan. UPI Ref No: 434512345678',
            app: 'net.one97.paytm',
            at: _t0.add(const Duration(minutes: 20)),
          ),
        );
      expect(queue.captures, hasLength(1));
    });

    test('different UPI references never merge', () {
      final queue = CaptureQueue()
        ..ingest(_hdfcDebit(ref: '434512345678'))
        ..ingest(
          _app(
            'Rs.250 sent to Saravana Bhavan. UPI Ref No: 434512345699',
            app: 'net.one97.paytm',
          ),
        );
      expect(queue.captures, hasLength(2));
    });

    test('same amount outside five minutes stays separate', () {
      final queue = CaptureQueue()
        ..ingest(_hdfcDebit())
        ..ingest(
          _app(
            '₹250 paid to Saravana Bhavan',
            at: _t0.add(const Duration(minutes: 6)),
          ),
        );
      expect(queue.captures, hasLength(2));
    });

    test('two SMS for the same amount are flagged, not merged', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit());
      final second = queue.ingest(
        _hdfcDebit(at: _t0.add(const Duration(minutes: 1))),
      );
      expect(second.result, IngestResult.possibleDuplicate);
      expect(queue.captures, hasLength(2));
      expect(second.capture!.possibleDuplicateOf, isNotNull);
      expect(
        queue.dueForPrompt(_t0.add(const Duration(minutes: 2))),
        hasLength(1),
        reason: 'a possible duplicate does not prompt',
      );
    });

    test('a refund does not merge with the payment it repays', () {
      final queue = CaptureQueue()
        ..ingest(_hdfcDebit())
        ..ingest(
          _sms(
            'Refund of Rs.250.00 from SARAVANA BHAVAN has been credited to '
            'your HDFC Bank A/c XX1234',
            at: _t0.add(const Duration(minutes: 1)),
          ),
        );
      expect(queue.captures, hasLength(2));
    });

    test('a pending payment is hidden until a success merges into it', () {
      final queue = CaptureQueue();
      final pending = queue.ingest(
        _sms(
          'Your payment of Rs.250.00 to SARAVANA BHAVAN is pending. '
          'UPI Ref 434512345694',
        ),
      );
      expect(pending.capture!.status, CaptureStatus.hiddenFailed);
      expect(queue.inbox, isEmpty);
      queue.ingest(
        _app(
          'Payment of Rs. 250.00 to saravana@upi successful. '
          'UPI Ref 434512345694',
          app: 'in.org.npci.upiapp',
        ),
      );
      expect(queue.captures, hasLength(1));
      expect(queue.captures.single.direction, CaptureDirection.debit);
      expect(queue.inbox, hasLength(1));
    });

    test('capture JSON round-trips without raw text or balance', () {
      final capture = PaymentCapture.fromMessage('c1', _hdfcDebit());
      final json = capture.toJson();
      expect(json.containsKey('text'), isFalse);
      expect(json.containsKey('balancePaise'), isFalse);
      final back = PaymentCapture.fromJson(json)!;
      expect(back.amountPaise, 25000);
      expect(back.accountSuffix, '1234');
      expect(back.payeeName, 'SARAVANA BHAVAN');
    });
  });

  group('refund link', () {
    test('a refund links to the original by payee and amount', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit());
      final original = queue.captures.single;
      final refund = queue.ingest(
        _sms(
          'Refund of Rs.250.00 from SARAVANA BHAVAN has been credited to '
          'your HDFC Bank A/c XX1234',
          at: _t0.add(const Duration(days: 2)),
        ),
      );
      expect(refund.capture!.linkedCaptureId, original.id);
      queue.record(original.id, 'tx-1');
      expect(queue.refundTargetFor(refund.capture!.id), 'tx-1');
    });

    test('a reversal links by UPI reference', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit(ref: '434512345678'));
      final reversal = queue.ingest(
        _sms(
          'Rs.250.00 reversed to your A/c XX1234 for failed UPI txn '
          'Ref 434512345678',
          at: _t0.add(const Duration(days: 10)),
        ),
      );
      expect(reversal.capture!.linkedCaptureId, isNotNull);
    });

    test('a refund after seven days without a reference stays unlinked', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit());
      final refund = queue.ingest(
        _sms(
          'Refund of Rs.250.00 from SARAVANA BHAVAN has been credited to '
          'your HDFC Bank A/c XX1234',
          at: _t0.add(const Duration(days: 8)),
        ),
      );
      expect(refund.capture!.linkedCaptureId, isNull);
    });
  });

  group('queue', () {
    test('waits eight seconds for a second source', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit());
      expect(queue.dueForPrompt(_t0.add(const Duration(seconds: 3))), isEmpty);
      expect(
        queue.dueForPrompt(_t0.add(const Duration(seconds: 8))),
        hasLength(1),
      );
    });

    test('prompts at once when both sources have arrived', () {
      final queue = CaptureQueue()
        ..ingest(_hdfcDebit())
        ..ingest(_app('₹250 paid to Saravana Bhavan'));
      expect(
        queue.dueForPrompt(_t0.add(const Duration(seconds: 1))),
        hasLength(1),
      );
    });

    test('messages older than a day go to the inbox without a prompt', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit());
      expect(queue.dueForPrompt(_t0.add(const Duration(hours: 25))), isEmpty);
      expect(queue.inbox, hasLength(1));
    });

    test('prompts once, then counts reminders', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit());
      final id = queue.captures.single.id;
      queue.markPrompted(id, _t0.add(const Duration(seconds: 9)));
      expect(queue.dueForPrompt(_t0.add(const Duration(minutes: 1))), isEmpty);
      queue.markPrompted(id, _t0.add(const Duration(hours: 3)));
      expect(queue[id]!.remindedCount, 1);
    });

    test('UPI Lite top-ups never prompt and wait as transfers', () {
      final queue = CaptureQueue()
        ..ingest(
          _sms(
            'Rs.500.00 debited from A/c XX1234 to add money to UPI Lite on '
            '05-12-26. Ref 434512345691',
          ),
        );
      expect(queue.dueForPrompt(_t0.add(const Duration(minutes: 1))), isEmpty);
      expect(queue.inbox, isEmpty);
      expect(queue.pendingTopups, hasLength(1));
    });

    test('skip, not a payment, record and delete move between states', () {
      final queue = CaptureQueue()
        ..ingest(_app('₹250 paid to Saravana Bhavan'));
      final id = queue.captures.single.id;
      queue.skip(id);
      expect(queue.inbox, isEmpty);
      queue.reopen(id);
      expect(queue.inbox, hasLength(1));
      queue.record(id, 'tx-9', accountId: 'hdfc');
      expect(queue[id]!.status, CaptureStatus.recorded);
      expect(queue.forTransaction('tx-9')!.id, id);
      expect(queue.appLinkedAccounts[_gpay], 'hdfc');
      queue.onTransactionDeleted('tx-9');
      expect(queue[id]!.status, CaptureStatus.pending);
      expect(queue[id]!.transactionId, isNull);
      queue.notPayment(id);
      expect(queue.inbox, isEmpty);
    });

    test('knows UPI references for statement import dedup', () {
      final queue = CaptureQueue()..ingest(_hdfcDebit(ref: '434512345678'));
      expect(queue.hasUpiRef('434512345678'), isTrue);
      expect(queue.hasUpiRef('434512345600'), isFalse);
    });
  });

  group('account matching', () {
    final hdfc = _account(
      'hdfc',
      'HDFC Savings',
      bank: const BankDetails(
        bankName: 'HDFC Bank',
        accountNumber: '50100001231234',
        upiId: 'me@okhdfcbank',
      ),
    );
    final sbi = _account('sbi', 'SBI 1234');
    final icici = _account(
      'icici',
      'Amazon Pay card',
      kind: AccountKind.liability,
      card: const CardDetails(providerBank: 'ICICI Bank'),
    );
    final lite = _account('lite', 'GPay UPI Lite');
    final food = _account('food', 'Dining out', kind: AccountKind.expense);
    final accounts = [hdfc, sbi, icici, lite, food];

    PaymentCapture capture(ParsedMoneyMessage m) =>
        PaymentCapture.fromMessage('c', m);

    test('reads bank and last digits from account details or name', () {
      expect(accountIdentity(hdfc), (bank: 'HDFC', suffix: '1234'));
      expect(accountIdentity(sbi), (bank: 'SBI', suffix: '1234'));
      expect(accountIdentity(icici), (bank: 'ICICI', suffix: null));
    });

    test('bank and last digits give an exact match', () {
      final match = matchAccount(capture(_hdfcDebit()), accounts);
      expect(match.accountId, 'hdfc');
      expect(match.confidence, AccountMatchConfidence.exact);
    });

    test('last digits alone are likely when only one account fits', () {
      final match = matchAccount(
        capture(_sms('Rs.250.00 debited from A/c XX4321', sender: 'AXISBK')),
        [hdfc, _account('axis2', 'Salary 4321')],
      );
      expect(match.accountId, 'axis2');
      expect(match.confidence, AccountMatchConfidence.likely);
    });

    test('same last digits at two banks fall back to the bank', () {
      final match = matchAccount(
        capture(
          _sms(
            'Dear UPI user A/C X1234 debited by 250.0 trf to SARAVANA BHAVAN',
            sender: 'SBIUPI',
          ),
        ),
        accounts,
      );
      expect(match.accountId, 'sbi');
      expect(match.confidence, AccountMatchConfidence.exact);
    });

    test('an app notification uses the account linked to that app', () {
      final match = matchAccount(
        capture(_app('₹250 paid to Saravana Bhavan')),
        accounts,
        appLinkedAccounts: {_gpay: 'sbi'},
      );
      expect(match.accountId, 'sbi');
      expect(match.confidence, AccountMatchConfidence.likely);
    });

    test('then the payee rule, then the most used account', () {
      final c = capture(_app('₹250 paid to Saravana Bhavan', app: _phonepe));
      final byRule = matchAccount(
        c,
        accounts,
        rules: {
          'saravana bhavan': PayeeRule(
            payeeKey: 'saravana bhavan',
            category: 'Dining out',
            accountId: 'hdfc',
            updatedAt: _t0,
          ),
        },
      );
      expect(byRule.accountId, 'hdfc');
      final byUse = matchAccount(
        c,
        accounts,
        appAccountUsage: {
          _phonepe: {'sbi': 2, 'hdfc': 7},
        },
      );
      expect(byUse.accountId, 'hdfc');
    });

    test('no match lists the bank accounts first', () {
      final match = matchAccount(
        capture(_sms('Rs.250.00 debited from A/c XX9999 to SHOP')),
        accounts,
      );
      expect(match.accountId, isNull);
      expect(match.confidence, AccountMatchConfidence.none);
      expect(match.shortlist, ['hdfc']);
    });

    test('UPI Lite payments use the UPI Lite account', () {
      final match = matchAccount(
        capture(_app('₹50 paid to Tea Stall via UPI Lite')),
        accounts,
      );
      expect(match.accountId, 'lite');
    });

    test('paying your own UPI ID is a transfer', () {
      final match = matchAccount(
        capture(_app('₹5,000 paid to me@okhdfcbank', app: _phonepe)),
        accounts,
        appLinkedAccounts: {_phonepe: 'sbi'},
      );
      expect(match.transferToAccountId, 'hdfc');
    });
  });

  group('category suggestion and payee rules', () {
    final c = PaymentCapture.fromMessage(
      'c',
      _app('₹250 paid to Saravana Bhavan'),
    );
    final history = [
      _expense('Saravana Bhavan', 'Family food', DateTime(2026, 12, 1)),
      _expense('Saravana Bhavan', 'Other', DateTime(2026, 12, 3)),
      _expense('Rent', 'Home', DateTime(2026, 11, 1)),
      _expense('Big Bazaar', 'Groceries', DateTime(2026, 11, 2)),
      _expense('Big Bazaar', 'Groceries', DateTime(2026, 11, 9)),
    ];
    PayeeRule rule({bool pinned = false}) => PayeeRule(
      payeeKey: 'saravana bhavan',
      category: 'Treats',
      updatedAt: _t0,
      pinned: pinned,
    );

    test('a pinned rule wins', () {
      final s = suggestCategory(
        c,
        history,
        rules: {'saravana bhavan': rule(pinned: true)},
      );
      expect(s.category, 'Treats');
      expect(s.reason, SuggestionReason.payeeRule);
    });

    test('then the last category used for the payee, skipping Other', () {
      final s = suggestCategory(
        c,
        history,
        rules: {'saravana bhavan': rule()},
      );
      expect(s.category, 'Family food');
      expect(s.reason, SuggestionReason.lastUsed);
    });

    test('then the rule, then merchant words, then nothing', () {
      expect(
        suggestCategory(
          c,
          const [],
          rules: {'saravana bhavan': rule()},
        ).category,
        'Treats',
      );
      final byMerchant = suggestCategory(c, const []);
      expect(byMerchant.category, 'Dining out');
      expect(byMerchant.reason, SuggestionReason.merchant);
      final none = suggestCategory(
        PaymentCapture.fromMessage('n', _app('₹250 paid to Ravi Kumar')),
        history,
      );
      expect(none.category, isNull);
      expect(none.mostUsed.first, 'Groceries');
      expect(none.mostUsed.length, lessThanOrEqualTo(5));
    });

    test('rules learn from repeated choices', () {
      const choice = CaptureChoice(category: 'Dining out', accountId: 'hdfc');
      var r = learnPayeeRule(
        null,
        key: 'saravana bhavan',
        choice: choice,
        always: false,
        now: _t0,
      )!;
      expect(r.timesConfirmed, 1);
      expect(r.preselectAlways, isFalse);
      r = learnPayeeRule(
        r,
        key: r.payeeKey,
        choice: choice,
        always: false,
        now: _t0,
      )!;
      expect(r.preselectAlways, isTrue);
      r = learnPayeeRule(
        r,
        key: r.payeeKey,
        choice: choice,
        always: false,
        now: _t0,
      )!;
      expect(r.offerAutoRecord, isTrue);
      final changed = learnPayeeRule(
        r,
        key: r.payeeKey,
        choice: const CaptureChoice(category: 'Treats'),
        always: false,
        now: _t0,
      )!;
      expect(changed.category, 'Treats');
      expect(changed.timesConfirmed, 1);
    });

    test('a one-off choice does not undo a pinned rule', () {
      final pinned = rule(pinned: true);
      final kept = learnPayeeRule(
        pinned,
        key: pinned.payeeKey,
        choice: const CaptureChoice(category: 'Gifts'),
        always: false,
        now: _t0,
      );
      expect(kept!.category, 'Treats');
      final replaced = learnPayeeRule(
        pinned,
        key: pinned.payeeKey,
        choice: const CaptureChoice(category: 'Gifts'),
        always: true,
        now: _t0,
      );
      expect(replaced!.category, 'Gifts');
      expect(replaced.pinned, isTrue);
    });

    test('rules round-trip through JSON', () {
      final r = PayeeRule(
        payeeKey: 'shop@okicici',
        category: 'Groceries',
        accountId: 'hdfc',
        displayName: 'Corner shop',
        shared: true,
        myShareBps: 6000,
        timesConfirmed: 3,
        pinned: true,
        updatedAt: _t0,
      );
      final back = PayeeRule.fromJson(r.toJson())!;
      expect(back.toJson(), r.toJson());
    });

    test('shared default comes from the rule, else the account', () {
      final shared = _account('joint', 'Joint', visibility: Visibility.shared);
      expect(suggestShared(c, shared), isTrue);
      expect(
        suggestShared(
          c,
          shared,
          rules: {
            'saravana bhavan': PayeeRule(
              payeeKey: 'saravana bhavan',
              category: 'Dining out',
              updatedAt: _t0,
            ),
          },
        ),
        isFalse,
      );
    });
  });
}
