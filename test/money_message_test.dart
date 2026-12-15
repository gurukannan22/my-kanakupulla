import 'package:finance_app/domain/money_message.dart';
import 'package:flutter_test/flutter_test.dart';

// Synthetic messages in the formats banks and UPI apps send. Names, numbers
// and references are made up.
const _gpay = 'com.google.android.apps.nbu.paisa.user';
const _phonepe = 'com.phonepe.app';
const _paytm = 'net.one97.paytm';
const _bhim = 'in.org.npci.upiapp';
const _cred = 'com.dreamplug.androidapp';

final _at = DateTime(2026, 12, 5, 10, 22);

ParsedMoneyMessage? _sms(String sender, String text) => parseMoneyMessage(
  source: CaptureSource.sms,
  sender: sender,
  text: text,
  receivedAt: _at,
);

ParsedMoneyMessage? _app(String package, String text) => parseMoneyMessage(
  source: CaptureSource.notification,
  sender: package,
  text: text,
  receivedAt: _at,
);

class _Case {
  const _Case(
    this.name,
    this.parse, {
    this.direction,
    this.amount,
    this.payee,
    this.vpa,
    this.bank,
    this.suffix,
    this.ref,
    this.balance,
    this.card = false,
    this.lite = false,
    this.hint,
    this.ignored = false,
  });
  final String name;
  final ParsedMoneyMessage? Function() parse;
  final CaptureDirection? direction;
  final int? amount, balance;
  final String? payee, vpa, bank, suffix, ref, hint;
  final bool card, lite, ignored;
}

final _cases = <_Case>[
  _Case(
    'HDFC UPI debit',
    () => _sms(
      'VM-HDFCBK-S',
      'Sent Rs.250.00\nFrom HDFC Bank A/C *1234\nTo SARAVANA BHAVAN\n'
          'On 05/12/26\nRef 434512345678\nNot You?\n'
          'Call 18002586161/SMS BLOCK UPI to 7308080808',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    payee: 'SARAVANA BHAVAN',
    bank: 'HDFC',
    suffix: '1234',
    ref: '434512345678',
    hint: 'Dining out',
  ),
  _Case(
    'HDFC UPI credit from a VPA',
    () => _sms(
      'AX-HDFCBK-T',
      'Received Rs.1500.00 in your HDFC Bank A/C xx1234 from ravi.k@okaxis '
          'on 05-12-26 UPI Ref No 434512345679',
    ),
    direction: CaptureDirection.credit,
    amount: 150000,
    vpa: 'ravi.k@okaxis',
    bank: 'HDFC',
    suffix: '1234',
    ref: '434512345679',
  ),
  _Case(
    'HDFC card spend',
    () => _sms(
      'VM-HDFCBK',
      'Spent Rs.1,249.00 On HDFC Bank Card 5678 At AMAZON On '
          '2026-12-05:10:22:11 Not You? To Block+Reissue Call 18002586161',
    ),
    direction: CaptureDirection.debit,
    amount: 124900,
    payee: 'AMAZON',
    suffix: '5678',
    card: true,
    hint: 'Shopping',
  ),
  _Case(
    'ICICI UPI debit',
    () => _sms(
      'AD-ICICIB',
      'ICICI Bank Acct XX123 debited for Rs 250.00 on 05-Dec-26; '
          'SARAVANA BHAVAN credited. UPI:434512345680. Call 18002662 for '
          'dispute. SMS BLOCK 123 to 9215676766.',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    payee: 'SARAVANA BHAVAN',
    bank: 'ICICI',
    suffix: '123',
    ref: '434512345680',
  ),
  _Case(
    'ICICI UPI credit',
    () => _sms(
      'JM-ICICIB',
      'Dear Customer, Acct XX123 is credited with Rs 5,000.00 on 05-Dec-26 '
          'from RAVI KUMAR. UPI:434512345681-ICICI Bank.',
    ),
    direction: CaptureDirection.credit,
    amount: 500000,
    payee: 'RAVI KUMAR',
    suffix: '123',
    ref: '434512345681',
  ),
  _Case(
    'ICICI credit card spend with available limit',
    () => _sms(
      'VK-ICICIB',
      'INR 1,249.00 spent using ICICI Bank Card XX9001 on 05-Dec-26 on '
          'AMAZON. Avl Limit: INR 48,751.00',
    ),
    direction: CaptureDirection.debit,
    amount: 124900,
    balance: 4875100,
    suffix: '9001',
    card: true,
    hint: 'Shopping',
  ),
  _Case(
    'SBI UPI debit with a bare amount',
    () => _sms(
      'JD-SBIUPI-S',
      'Dear UPI user A/C X4321 debited by 250.0 on date 05Dec26 trf to '
          'SARAVANA BHAVAN Refno 434512345682. If not u? call 1800111109. -SBI',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    payee: 'SARAVANA BHAVAN',
    bank: 'SBI',
    suffix: '4321',
    ref: '434512345682',
  ),
  _Case(
    'SBI UPI credit',
    () => _sms(
      'BZ-SBIUPI',
      'Dear SBI UPI User, ur A/cX4321 credited by Rs500 on 05Dec26 by '
          '(Ref no 434512345683)',
    ),
    direction: CaptureDirection.credit,
    amount: 50000,
    suffix: '4321',
    ref: '434512345683',
  ),
  _Case(
    'SBI salary credit by transfer',
    () => _sms(
      'VM-CBSSBI',
      'Your A/C XXXXX4321 Credited INR 50,000.00 on 01/12/26 -Deposit by '
          'transfer from ACME PVT LTD. Avl Bal INR 60,250.00-SBI',
    ),
    direction: CaptureDirection.credit,
    amount: 5000000,
    balance: 6025000,
    payee: 'ACME PVT LTD',
    suffix: '4321',
  ),
  _Case(
    'Axis UPI debit',
    () => _sms(
      'AX-AXISBK',
      'INR 250.00 debited\nA/c no. XX5678\n05-12-26, 10:22:11\n'
          'UPI/P2M/434512345684/SARAVANA BHAVAN\nNot you? SMS BLOCKUPI '
          'Cust ID to 919951860002\nAxis Bank',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    payee: 'SARAVANA BHAVAN',
    bank: 'AXIS',
    suffix: '5678',
    ref: '434512345684',
  ),
  _Case(
    'Axis UPI credit',
    () => _sms(
      'VM-AXISBK',
      'INR 1500.00 credited\nA/c no. XX5678\n05-12-26, 10:22:11 IST\n'
          'UPI/P2A/434512345685/RAVI KUMAR\n- Axis Bank',
    ),
    direction: CaptureDirection.credit,
    amount: 150000,
    payee: 'RAVI KUMAR',
    suffix: '5678',
    ref: '434512345685',
  ),
  _Case(
    'Kotak UPI debit to a VPA',
    () => _sms(
      'VM-KOTAKB',
      'Sent Rs.250.00 from Kotak Bank AC X9876 to saravana@okhdfcbank on '
          '05-12-26.UPI Ref 434512345686. Not you, '
          'https://kotak.com/KBANKT/Fraud',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    vpa: 'saravana@okhdfcbank',
    bank: 'KOTAK',
    suffix: '9876',
    ref: '434512345686',
  ),
  _Case(
    'Kotak UPI credit',
    () => _sms(
      'AD-KOTAKB',
      'Received Rs.1000.00 in your Kotak Bank AC X9876 from ravi@ybl on '
          '05-12-26.UPI Ref:434512345687.',
    ),
    direction: CaptureDirection.credit,
    amount: 100000,
    vpa: 'ravi@ybl',
    suffix: '9876',
    ref: '434512345687',
  ),
  _Case(
    'IndusInd debit with balance',
    () => _sms(
      'VM-INDUSB',
      'Your A/C 2134XXXXXX5432 has been debited by INR 250.00 towards '
          'UPI/434512345688/SARAVANA BHAVAN on 05/12/26. '
          'Avl Bal: INR 10,250.00',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    balance: 1025000,
    payee: 'SARAVANA BHAVAN',
    bank: 'INDUSIND',
    suffix: '5432',
    ref: '434512345688',
  ),
  _Case(
    'Balance before the amount',
    () => _sms(
      'VM-HDFCBK',
      'Avl Bal Rs.10,000.00. Rs.250.00 debited from A/c XX1234 on 05-12-26 '
          'to SARAVANA BHAVAN. Ref 434512345695',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    balance: 1000000,
    payee: 'SARAVANA BHAVAN',
    suffix: '1234',
  ),
  _Case(
    'GPay payment',
    () => _app(_gpay, '₹250 paid to Saravana Bhavan'),
    direction: CaptureDirection.debit,
    amount: 25000,
    payee: 'Saravana Bhavan',
    hint: 'Dining out',
  ),
  _Case(
    'GPay money received',
    () => _app(_gpay, 'Ravi Kumar paid you ₹500'),
    direction: CaptureDirection.credit,
    amount: 50000,
    payee: 'Ravi Kumar',
  ),
  _Case(
    'PhonePe payment',
    () => _app(_phonepe, 'Paid ₹1,249 to Blinkit'),
    direction: CaptureDirection.debit,
    amount: 124900,
    payee: 'Blinkit',
    hint: 'Groceries',
  ),
  _Case(
    'PhonePe money received',
    () => _app(_phonepe, 'Received ₹500 from Ravi Kumar'),
    direction: CaptureDirection.credit,
    amount: 50000,
    payee: 'Ravi Kumar',
  ),
  _Case(
    'Paytm payment naming the bank account',
    () => _app(
      _paytm,
      'Rs.250 sent to Saravana Bhavan from HDFC Bank a/c xx1234. '
          'UPI Ref No: 434512345689',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    payee: 'Saravana Bhavan',
    bank: 'HDFC',
    suffix: '1234',
    ref: '434512345689',
  ),
  _Case(
    'BHIM payment to a VPA',
    () => _app(
      _bhim,
      'Payment of Rs. 250.00 to saravana@upi successful. UPI Ref 434512345690',
    ),
    direction: CaptureDirection.debit,
    amount: 25000,
    vpa: 'saravana@upi',
    ref: '434512345690',
  ),
  _Case(
    'CRED card bill payment',
    () => _app(_cred, '₹4,999 paid to HDFC Bank Credit Card ending 5678'),
    direction: CaptureDirection.debit,
    amount: 499900,
    suffix: '5678',
    card: true,
  ),
  _Case(
    'UPI Lite payment',
    () => _app(_gpay, '₹50 paid to Tea Stall via UPI Lite'),
    direction: CaptureDirection.debit,
    amount: 5000,
    payee: 'Tea Stall',
    lite: true,
  ),
  _Case(
    'UPI Lite top-up',
    () => _sms(
      'VM-HDFCBK',
      'Rs.500.00 debited from A/c XX1234 to add money to UPI Lite on '
          '05-12-26. Ref 434512345691',
    ),
    direction: CaptureDirection.liteTopup,
    amount: 50000,
    suffix: '1234',
    lite: true,
  ),
  _Case(
    'Autopay mandate debit',
    () => _sms(
      'VM-HDFCBK',
      'Rs.649.00 debited from A/c XX1234 for Netflix autopay (UPI Mandate). '
          'UPI Ref 434512345692',
    ),
    direction: CaptureDirection.mandateDebit,
    amount: 64900,
    suffix: '1234',
    ref: '434512345692',
    hint: 'Subscriptions',
  ),
  _Case(
    'Refund',
    () => _sms(
      'VM-HDFCBK',
      'Refund of Rs.1,249.00 from AMAZON has been credited to your HDFC Bank '
          'A/c XX1234 on 06-12-26. UPI Ref 434512345693',
    ),
    direction: CaptureDirection.refund,
    amount: 124900,
    payee: 'AMAZON',
    suffix: '1234',
  ),
  _Case(
    'Reversal of a failed payment',
    () => _sms(
      'VM-HDFCBK',
      'Rs.250.00 reversed to your A/c XX1234 for failed UPI txn '
          'Ref 434512345678',
    ),
    direction: CaptureDirection.reversal,
    amount: 25000,
    suffix: '1234',
    ref: '434512345678',
  ),
  _Case(
    'Failed payment',
    () => _sms(
      'VM-HDFCBK',
      'UPI txn of Rs.250.00 to SARAVANA BHAVAN failed. Amount if debited '
          'will be reversed in 48 hrs.',
    ),
    direction: CaptureDirection.failed,
    amount: 25000,
  ),
  _Case(
    'Pending payment',
    () => _sms(
      'VM-SBIUPI',
      'Your payment of Rs.250.00 to SARAVANA BHAVAN is pending. '
          'UPI Ref 434512345694',
    ),
    direction: CaptureDirection.pending,
    amount: 25000,
    payee: 'SARAVANA BHAVAN',
    ref: '434512345694',
  ),
  _Case(
    'Collect request is ignored',
    () => _app(
      _gpay,
      'ravi@ybl has requested Rs.500.00 from you on Google Pay. '
          'Approve only if you want to pay',
    ),
    ignored: true,
  ),
  _Case(
    'OTP is ignored',
    () => _sms(
      'VM-HDFCBK',
      '123456 is the OTP for your UPI transaction of Rs.250.00. Do not share',
    ),
    ignored: true,
  ),
  _Case(
    'Promotion is ignored',
    () => _sms(
      'VM-HDFCBK',
      'Win Rs.500! Pay with UPI and get cashback credited instantly. '
          'Claim now',
    ),
    ignored: true,
  ),
  _Case(
    'Balance alert is ignored',
    () => _sms(
      'VM-HDFCBK',
      'Available balance in your A/c XX1234 is Rs.10,250.00 as on 05-12-26',
    ),
    ignored: true,
  ),
  _Case(
    'Mandate set-up is ignored',
    () => _sms(
      'VM-HDFCBK',
      'UPI AutoPay mandate for Netflix of Rs.649.00 has been created '
          'successfully on HDFC Bank A/c XX1234',
    ),
    ignored: true,
  ),
  _Case(
    'Unknown SMS sender is dropped',
    () => _sms('VM-FAKEBK', 'Rs.250.00 debited from A/c XX1234'),
    ignored: true,
  ),
  _Case(
    'Unknown app is dropped',
    () => _app('com.example.wallet', '₹250 paid to Saravana Bhavan'),
    ignored: true,
  ),
];

void main() {
  test('has at least 30 samples', () => expect(_cases.length, greaterThan(30)));

  for (final c in _cases) {
    test(c.name, () {
      final parsed = c.parse();
      if (c.ignored) {
        expect(parsed, isNull);
        return;
      }
      expect(parsed, isNotNull);
      final p = parsed!;
      expect(p.direction, c.direction, reason: 'direction');
      expect(p.amountPaise, c.amount, reason: 'amount');
      if (c.payee != null) expect(p.payeeName, c.payee, reason: 'payee');
      if (c.vpa != null) expect(p.payeeVpa, c.vpa, reason: 'vpa');
      if (c.bank != null) expect(p.bankCode, c.bank, reason: 'bank');
      expect(p.accountSuffix, c.suffix, reason: 'suffix');
      if (c.ref != null) expect(p.upiRef, c.ref, reason: 'ref');
      expect(p.balancePaise, c.balance, reason: 'balance');
      expect(p.viaCard, c.card, reason: 'card');
      expect(p.viaUpiLite, c.lite, reason: 'lite');
      if (c.hint != null) expect(p.merchantHint, c.hint, reason: 'hint');
    });
  }

  test('sender IDs lose operator prefix and type suffix', () {
    expect(normaliseSmsSender('vm-hdfcbk-s'), 'HDFCBK');
    expect(allowedSender(CaptureSource.sms, 'JD-SBIUPI-T'), 'SBIUPI');
    expect(allowedSender(CaptureSource.notification, _gpay), _gpay);
    expect(sourceLabel(CaptureSource.notification, _phonepe), 'PhonePe');
    expect(sourceLabel(CaptureSource.sms, 'HDFCBK'), 'SMS');
  });

  test('a bare VPA is kept as the VPA, not as the payee name', () {
    final p = _app(_gpay, '₹100 paid to shop.owner@okicici')!;
    expect(p.payeeVpa, 'shop.owner@okicici');
    expect(p.payeeName, isNull);
  });
}
