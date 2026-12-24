import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/capture_queue.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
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
