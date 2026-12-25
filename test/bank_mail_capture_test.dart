import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/capture_queue.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/payment_capture_channel.dart';
import 'package:finance_app/domain/payment_capture.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/capture_inbox/capture_inbox_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.now();

ParsedMoneyMessage? _mail(
  String text, {
  String from = 'HDFC Bank InstaAlerts',
  String app = 'com.google.android.gm',
  DateTime? at,
}) => parseMoneyMessage(
  source: CaptureSource.mail,
  sender: app,
  text: '$from\n$text',
  receivedAt: at ?? _now,
);

const _tea =
    'You have done a UPI txn. Rs.40.00 has been debited from account 1234 '
    'to VPA tea@okaxis KUMAR TEA STALL';

ParsedMoneyMessage _sms(int rupees, String payee, DateTime at) =>
    parseMoneyMessage(
      source: CaptureSource.sms,
      sender: 'HDFCBK',
      text: 'Sent Rs.$rupees.00 From HDFC Bank A/C *1234 To $payee',
      receivedAt: at,
    )!;

AppController _book() {
  final app = AppController(
    repo: InMemoryLedger(),
    profileName: 'Mail',
    local: true,
  );
  addTearDown(app.dispose);
  app.addAccount(
    LedgerAccount(
      id: 'hdfc',
      name: 'HDFC Savings',
      kind: AccountKind.asset,
      ownerId: 'me',
      bankDetails: const BankDetails(
        bankName: 'HDFC Bank',
        accountNumber: '1234',
      ),
    ),
  );
  return app;
}

/// Saves three payments to the tea stall, which makes the payee familiar.
void _teach(AppController app) {
  for (var i = 1; i <= 3; i++) {
    final id = app.captureQueue
        .ingest(_sms(40, 'KUMAR TEA STALL', _now.subtract(Duration(days: i))))
        .capture!
        .id;
    expect(app.saveCapture(id, category: 'Tea and snacks'), isNotNull);
  }
}

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('a small UPI payment is read from bank mail', () {
    final m = _mail(_tea)!;
    expect(m.amountPaise, 4000);
    expect(m.accountSuffix, '1234');
    expect(m.payeeVpa, 'tea@okaxis');
    expect(m.payeeName?.toUpperCase(), 'KUMAR TEA STALL');
  });

  test('mail from anyone but a listed bank and app is ignored', () {
    expect(_mail(_tea, from: 'Offers from HDFC Bank'), isNull);
    expect(_mail(_tea, from: 'Kumar'), isNull);
    expect(_mail(_tea, app: 'com.example.mail'), isNull);
  });

  test('bills, statements and offers are not payments', () {
    expect(
      _mail('Your credit card statement: total due Rs.4,000 on card 1234'),
      isNull,
    );
    expect(
      _mail('Rs.500.00 will be debited from account 1234 on 28 Dec'),
      isNull,
    );
    expect(_mail('Get Rs.500 cashback on your next purchase'), isNull);
  });

  // Made-up payments in the wording each bank uses.
  group('real bank wording', () {
    test('HDFC UPI mail hides part of the UPI ID', () {
      final m = _mail(
        '❗  You have done a UPI txn. Check details!\n'
        'Dear Customer, Greetings from HDFC Bank! Rs.41.50 is debited from '
        'your account ending 1234 towards VPA *****shop@okaxis (KUMAR TEA '
        'STALL) on 24-12-26. UPI transaction reference no.: 612345678901. If '
        'you did not authorize this transaction, please report it.',
      )!;
      expect(m.direction, CaptureDirection.debit);
      expect(m.amountPaise, 4150);
      expect(m.accountSuffix, '1234');
      expect(m.payeeVpa, isNull);
      expect(m.payeeName, 'KUMAR TEA STALL');
      expect(m.upiRef, '612345678901');
    });

    test('HDFC mail for money received', () {
      final m = _mail(
        "View: Account update for your HDFC Bank A/c\nDear Customer, "
        "Greetings from HDFC Bank! We're writing to inform you that Rs.75.00 "
        'has been successfully credited to your HDFC Bank account ending in '
        '1234. Transaction Details: a. Date: 13-12-26 b. Sender: RAVI KUMAR '
        '(VPA: *******avi@okaxis) c. UPI Reference No.: 612345678902',
      )!;
      expect(m.direction, CaptureDirection.credit);
      expect(m.amountPaise, 7500);
      expect(m.accountSuffix, '1234');
      expect(m.payeeName, 'RAVI KUMAR');
      expect(m.payeeVpa, isNull);
      expect(m.upiRef, '612345678902');
    });

    test('HDFC and SBI credit cards', () {
      final hdfc = _mail(
        'A payment was made using your Credit Card\nDear Customer, Greetings '
        'from HDFC Bank. We would like to inform you that Rs. 248.50 has been '
        'debited from your HDFC Bank Credit Card ending 5678 towards TEA '
        'HOUSE LIMITED on 14 Oct, 2026 at 23:08:28. To check',
      )!;
      expect(hdfc.amountPaise, 24850);
      expect((hdfc.viaCard, hdfc.accountSuffix), (true, '5678'));
      expect(hdfc.payeeName, 'TEA HOUSE LIMITED');
      final sbi = _mail(
        'Transaction Alert from SBI Card\nDear Cardholder, This is to inform '
        'you that, Rs.180.00 spent on your SBI Credit Card ending with 4321 '
        'at Tea House on 24-12-26 via UPI (Ref No. 612345678903). Trxn. not '
        'done by you?',
        from: 'SBI Card Transaction Alert',
      )!;
      expect((sbi.bankCode, sbi.amountPaise), ('SBI', 18000));
      expect((sbi.viaCard, sbi.accountSuffix), (true, '4321'));
      expect((sbi.payeeName, sbi.upiRef), ('Tea House', '612345678903'));
    });

    test('ICICI card mail comes from an address without a name', () {
      ParsedMoneyMessage? icici(String info, [String end = '']) => _mail(
        'Transaction alert for your ICICI Bank Credit Card\nDear Customer, '
        'Your ICICI Bank Credit Card XX9876 has been used for a transaction '
        'of INR 20.00 on Dec 22, 2026 at 05:04:47. Info: $info. The Available '
        'Credit Limit on your card is INR 1,19,571.00 and Total Credit Limit '
        'is INR 1,20,000.00.$end',
        from: 'credit_cards',
      );
      final upi = icici('UPI-612345678904-Tea cup')!;
      expect((upi.bankCode, upi.amountPaise), ('ICICI', 2000));
      expect((upi.viaCard, upi.accountSuffix), (true, '9876'));
      expect((upi.payeeName, upi.upiRef), ('Tea cup', '612345678904'));
      // The closing advice names an OTP but carries none.
      final shop = icici(
        'AMAZON PAY IN GROCERY',
        ' Never share your OTP, URN, CVV or passwords with anyone.',
      )!;
      expect(shop.payeeName, 'AMAZON PAY IN GROCERY');
      expect(shop.upiRef, isNull);
    });

    test('Axis card mail', () {
      final m = _mail(
        "INR 464.72 spent on credit card no. XX5555\nCLICK HERE 02-10-2026 "
        "Dear Ravi, Here's the summary of your Axis Bank Credit Card "
        'Transaction: Transaction Amount: INR 464.72 Merchant Name: PTM*TEA '
        'HOUSE Axis Bank Credit Card No. XX5555 Date & Time: 02-10-2026',
        from: 'Axis Bank Alerts',
      )!;
      expect((m.amountPaise, m.accountSuffix), (46472, '5555'));
      expect((m.viaCard, m.payeeName), (true, 'TEA HOUSE'));
    });

    test('SBI account mail shows six digits', () {
      const start = 'CBSSBI ALERT\nGreetings from SBI ! Your ';
      final m = _mail(
        '${start}A/C XXXXX654321 Debited INR 250.00 on 04/10/26 -Transferred '
        'to Mr. Ravi. Avl Balance INR 40.06-SBI',
        from: 'cbsalerts.sbi',
      )!;
      expect((m.amountPaise, m.accountSuffix), (25000, '4321'));
      expect((m.payeeName, m.balancePaise), ('Mr Ravi', 4006));
      expect(
        _mail(
          '${start}loan A/C XXXXX654321 Credited INR 250.00 on 04/10/26',
          from: 'cbsalerts.sbi',
        ),
        isNull,
      );
    });

    test('Kotak standing instruction', () {
      final m = _mail(
        'Standing Instruction – Success\nDear RAVI, We wish to inform you '
        'that your Standing Instruction has been processed successfully. '
        'Please find the Standing Instruction Details as below: Debit Account '
        'Number: XXXX2468 Standing Instruction Amount: INR 400.00 Beneficiary '
        'Account Number: 1111122222 Beneficiary Name: RAVI K Transaction '
        'Date: 12-DEC-2026 Available Balance: 8.09',
        from: 'bankalerts@kotak.bank.in',
      )!;
      expect(m.direction, CaptureDirection.mandateDebit);
      expect((m.bankCode, m.accountSuffix), ('KOTAK', '2468'));
      expect((m.amountPaise, m.payeeName), (40000, 'RAVI K'));
    });

    test('a short name that two banks use needs the bank in the text', () {
      const paid = 'Rs.90.00 has been debited from account 1234 to a@okaxis';
      expect(_mail(paid, from: 'alerts'), isNull);
      expect(_mail('HDFC Bank: $paid', from: 'alerts')?.bankCode, 'HDFC');
      expect(_mail(paid, from: 'credit_cards@icici.example.com'), isNull);
    });
  });

  test('a mail with a hidden UPI ID joins the SMS that shows it', () {
    final queue = CaptureQueue()
      ..ingest(
        parseMoneyMessage(
          source: CaptureSource.sms,
          sender: 'HDFCBK',
          text: 'Sent Rs.40.00 From HDFC Bank A/C *1234 To teashop@okaxis',
          receivedAt: _now,
        )!,
      )
      ..ingest(
        _mail(
          'Rs.40.00 is debited from your account ending 1234 towards VPA '
          '***shop@okaxis (KUMAR TEA STALL) on 24-12-26. UPI transaction '
          'reference no.: 612345678905.',
          at: _now.add(const Duration(minutes: 10)),
        )!,
      );
    final one = queue.captures.single;
    expect(one.payeeVpa, 'teashop@okaxis');
    expect(one.upiRef, '612345678905');
  });

  test('SMS, mail and statement of one payment are saved once', () {
    final app = _book();
    const ref = '612345678906';
    app.ingestCapturedMessages([
      for (final (source, sender, text) in [
        (
          CaptureSource.mail,
          'com.google.android.gm',
          'HDFC Bank InstaAlerts\nRs.40.00 is debited from your account ending '
              '1234 towards VPA ***shop@okaxis (KUMAR TEA STALL) on 24-12-26. '
              'UPI transaction reference no.: $ref.',
        ),
        (
          CaptureSource.sms,
          'VM-HDFCBK',
          'Sent Rs.40.00 From HDFC Bank A/C *1234 To KUMAR TEA STALL Ref $ref',
        ),
      ])
        (
          key: source.name,
          source: source,
          sender: sender,
          text: text,
          receivedAt: _now,
          possibleDuplicate: false,
        ),
    ]);
    final waiting = app.capturesToReview.single;
    final record = app.saveCapture(waiting.id, category: 'Tea and snacks');
    final row = StatementLine(
      'statement-v2:file:abc:1:row',
      _now,
      'UPI-KUMAR TEA STALL-TEASHOP@OKAXIS-$ref-UPI',
      -4000,
    );
    final bank = app.activeAccountsFor('me').firstWhere((a) => a.id == 'hdfc');
    expect(app.recordedFromAlert(row, bank)?.id, record);
    expect(app.addStatementLine(row, bank, 'hdfc.csv'), isFalse);
    expect(app.transactions, hasLength(1));
  });

  test('the last mail read from each bank is known', () {
    final app = _book();
    expect(app.lastBankMail, isEmpty);
    app.captureQueue
      ..ingest(_mail(_tea, at: _now.subtract(const Duration(days: 2)))!)
      ..ingest(_mail(_tea.replaceAll('40', '50'))!)
      ..ingest(_sms(70, 'NEW SHOP', _now));
    expect(app.lastBankMail, {'HDFC': _now});
  });

  test('a mail that follows the SMS for one payment joins it', () {
    final at = _now.subtract(const Duration(hours: 2));
    final queue = CaptureQueue()
      ..ingest(_sms(40, 'KUMAR TEA STALL', at))
      ..ingest(_mail(_tea, at: at.add(const Duration(minutes: 20)))!);
    expect(queue.captures, hasLength(1));
  });

  test('one tap records a balanced expense and Undo brings it back', () {
    final app = _book();
    final id = app.captureQueue.ingest(_mail(_tea)!).capture!.id;
    final record = app.saveCapture(id, category: 'Tea and snacks')!;
    expect(app.capturesToReview, isEmpty);
    final t = app.transactions.singleWhere((t) => t.id == record);
    expect(t.category, 'Tea and snacks');
    expect(t.postings.fold(0, (sum, p) => sum + p.amountPaise), 0);
    app.undoSavedCaptures([record]);
    expect(app.transactions.where((t) => t.id == record), isEmpty);
    expect(app.capturesToReview.single.id, id);
  });

  test('automatic saving is off until a limit is set', () {
    final app = _book();
    _teach(app);
    app.captureQueue.ingest(_mail(_tea)!);
    expect(app.autoSaveCaptures(), 0);
    app.setCaptureAutoSaveLimit(50000);
    expect(app.autoSaveCaptures(), 1);
    final saved = app.autoSavedCaptures(DateTime.now()).single;
    // Undo puts it back for review, and it is not saved by itself again.
    app.undoSavedCaptures([saved.transactionId!]);
    expect(app.autoSaveCaptures(), 0);
    expect(app.capturesToReview, hasLength(1));
  });

  test('an Android repost an hour later waits for explicit review', () {
    final app = _book();
    _teach(app);
    app.setCaptureAutoSaveLimit(50000);
    final first = _now.subtract(const Duration(hours: 1));

    Map<String, Object> alert(String key, DateTime at, {bool repost = false}) =>
        {
          'key': key,
          'source': 'notification',
          'sender': 'com.google.android.apps.nbu.paisa.user',
          'text': 'Sent Rs.20.00 From HDFC Bank A/C *1234 To KUMAR TEA STALL',
          'receivedAt': at.millisecondsSinceEpoch,
          'possibleDuplicate': repost,
        };

    app.ingestCapturedMessages(decodeCapturedMessages([alert('first', first)]));
    expect(app.autoSaveCaptures(), 1);

    app.ingestCapturedMessages(
      decodeCapturedMessages([alert('refresh', _now, repost: true)]),
    );
    final waiting = app.capturesToReview.single;
    expect(waiting.needsDuplicateReview, isTrue);
    expect(
      PaymentCapture.fromJson(waiting.toJson())!.needsDuplicateReview,
      isTrue,
    );
    expect(app.canSaveCapture(waiting.id), isTrue);
    expect(
      app.captureQueue.dueForPrompt(_now.add(const Duration(minutes: 1))),
      isEmpty,
    );
    expect(app.applyCaptureChoices({'refresh': 'Tea and snacks'}), isEmpty);
    expect(app.autoSaveCaptures(), 0);
    expect(app.capturesToReview.single.id, waiting.id);
    expect(app.saveCapture(waiting.id), isNotNull);
  });

  test('new payees and larger payments always wait', () {
    final app = _book();
    _teach(app);
    app.setCaptureAutoSaveLimit(50000);
    app.captureQueue
      ..ingest(_sms(600, 'KUMAR TEA STALL', _now))
      ..ingest(_sms(30, 'NEW SHOP', _now));
    expect(app.autoSaveCaptures(), 0);
    expect(app.capturesToReview, hasLength(2));
  });

  testWidgets('Payments to save records a chosen category', (tester) async {
    final app = _book();
    _teach(app);
    app.captureQueue.ingest(_mail(_tea)!);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const CaptureInboxScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('₹40'), findsOneWidget);
    expect(find.text('HDFC Savings'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('All caught up'), findsOneWidget);
    expect(find.text('Payment saved'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
