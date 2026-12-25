import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/sms_review.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('kanakupulla/sms');
const _bank = LedgerAccount(
  id: 'bank-one',
  name: 'Test bank one',
  kind: AccountKind.asset,
  ownerId: 'me',
);
const _bank2 = LedgerAccount(
  id: 'bank-two',
  name: 'Test bank two',
  kind: AccountKind.asset,
  ownerId: 'me',
);

AppController _book() {
  final result = decodeBook(null, 'Synthetic')
    ..addAccount(_bank)
    ..addAccount(_bank2);
  addTearDown(result.dispose);
  return result;
}

Map<String, Object> _row(
  String id, {
  bool credit = false,
  String lastFour = '1234',
  String? day,
}) => {
  'id': id,
  'date': DateTime(2026, 11, 26, 0, 2).millisecondsSinceEpoch,
  'amount': '125.50',
  'income': credit,
  'hdfcLastFour': lastFour,
  'hdfcRef': '111122223333',
  'hdfcDate': day ?? (credit ? '25-11-26' : '25/11/26'),
};

void _mock(List<dynamic> rows, {String method = 'scanIfAllowed'}) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, (call) async {
    expect(call.method, method);
    return rows;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Android bridge uses bank date and keeps delivery key scoped by amount, direction and account', () async {
    _mock([
      _row('one'),
      _row('two'),
      _row('three', credit: true),
      _row('four', lastFour: '5678'),
      _row('invalid-date', day: '31/11/26'),
      _row('changed')..['amount'] = '126.50',
      {'id': 'legacy', 'date': 1, 'amount': '25', 'income': true},
      42,
    ]);
    final rows = await readSmsCandidates(askPermission: false);
    expect(rows.map((r) => r.signed), [
      -12550,
      -12550,
      12550,
      -12550,
      -12550,
      -12650,
      2500,
    ]);
    expect(rows[0].date, DateTime(2026, 11, 25));
    expect(rows[0].smsReceivedAt, DateTime(2026, 11, 26, 0, 2));
    expect(rows[0].key, endsWith('-one'));
    expect(rows[0].smsDeliveryKey, rows[1].smsDeliveryKey);
    for (final i in [2, 3, 5]) {
      expect(rows[0].smsDeliveryKey, isNot(rows[i].smsDeliveryKey));
    }
    expect(rows[4].date, rows[4].smsReceivedAt);
    expect(rows[4].smsDeliveryKey, isNull);
    expect(rows[6].key, 'sms-1-legacy');
  });

  test('legacy approved and matched SMS survive upgrade, new duplicates link to one record', () async {
    _mock([
      _row('credit-copy', credit: true),
      _row('debit-copy'),
      _row('credit-old', credit: true),
      _row('debit-old'),
    ]);
    final rows = await readSmsCandidates(askPermission: false);
    final old = _book();
    final day = rows.last.smsReceivedAt!;
    final manual = LedgerTransaction(
      id: 'manual',
      workspaceId: 'me',
      title: 'Manual',
      date: day,
      kind: TransactionKind.expense,
      postings: const [Posting('bank-one', -12550), Posting('expense', 12550)],
    );
    old.addTransaction(manual);
    old.addTransaction(rows[2].entry('me', _bank, 'SMS'));
    expect(
      old.matchImport('import-bank-one-${rows[3].key}', manual, 'SMS'),
      isTrue,
    );
    final app = decodeBook(encodeBook(old), 'Synthetic');
    addTearDown(app.dispose);
    expect(app.smsRecorded(rows[0]), isFalse);
    app.setSmsReview(false, rows);
    expect(app.smsCandidates, hasLength(2));
    expect(app.smsCandidates.every(app.smsRecorded), isTrue);
    final restored = decodeBook(encodeBook(app), 'Synthetic');
    addTearDown(restored.dispose);
    expect(restored.smsRecorded(rows[0]), isTrue);
    final bank = restored.accounts.singleWhere((a) => a.id == _bank.id);
    expect(restored.addSmsLine(rows[0], bank), isFalse);
    expect(restored.transactions, hasLength(2));
  });

  test('one transfer accepts debit and credit as separate evidence without extra ledger entries', () async {
    _mock([_row('payment'), _row('receipt', credit: true, lastFour: '5678')]);
    final rows = await readSmsCandidates(askPermission: false);
    final app = _book();
    final transfer = LedgerTransaction(
      id: 'transfer',
      workspaceId: 'me',
      title: 'Move',
      date: rows.first.date,
      kind: TransactionKind.transfer,
      postings: const [Posting('bank-one', -12550), Posting('bank-two', 12550)],
    );
    app.addTransaction(transfer);
    app.chooseHdfcSmsAccount('1234', _bank.id);
    app.chooseHdfcSmsAccount('5678', _bank2.id);
    expect(
      app.matchImportLine(rows.first, _bank, transfer, 'SMS', sms: true),
      isTrue,
    );
    expect(
      app.matchImportLine(
        rows.last,
        _bank2,
        app.transactions.single,
        'SMS',
        sms: true,
      ),
      isTrue,
    );
    expect(app.transactions, hasLength(1));
  });

  testWidgets(
    'real review UI explicitly maps the masked bank, then posts expense and income once',
    (tester) async {
      _mock([
        _row('payment'),
        _row('copy'),
        _row('receipt', credit: true, lastFour: '5678'),
      ], method: 'review');
      kUseGoogleFonts = false;
      tester.view.physicalSize = const Size(520, 1250);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = _book();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            deviceServicesProvider.overrideWithValue(
              const PlatformDeviceServices(),
            ),
          ],
          child: BookScope(
            controller: app,
            child: MaterialApp(
              theme: buildTheme(),
              home: const ImportReview(sms: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Allow and scan messages'));
      expect(find.text('HDFC payment'), findsOneWidget);
      expect(find.text('Add as expense'), findsNothing);
      expect(find.text('Add as income'), findsNothing);

      await _tap(tester, find.text('HDFC •1234'));
      await _tap(tester, find.text('Test bank one').last);
      await _tap(tester, find.text('Add as expense'));
      await _tap(tester, find.text('HDFC •5678'));
      await _tap(tester, find.text('Test bank two').last);
      await _tap(tester, find.text('Add as income'));
      expect(app.transactions, hasLength(2));
      expect(accountBalance(_bank, app.transactions), -12550);
      expect(accountBalance(_bank2, app.transactions), 12550);
      await _tap(tester, find.text('Show'));
      expect(find.textContaining('Already imported'), findsNWidgets(2));
      await _tap(tester, find.text('Allow and scan messages'));
      expect(app.transactions, hasLength(2));
      expect(find.textContaining('Already imported'), findsNWidgets(2));
    },
  );
}
