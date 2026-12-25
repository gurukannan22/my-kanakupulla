import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/domain/payment_capture.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/shell/capture_request_opener.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter_test/flutter_test.dart';

const _hdfc =
    'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
    'On 05/12/26 Ref 434512345678';

String _ingest(AppController app) {
  app.ingestCapturedMessages([
    (
      key: 'sms-1',
      source: CaptureSource.sms,
      sender: 'VM-HDFCBK',
      text: _hdfc,
      receivedAt: DateTime(2026, 12, 5, 10, 22),
      possibleDuplicate: false,
    ),
  ]);
  return app.captureQueue.captures.single.id;
}

LedgerTransaction _expense(String category, {String account = 'bank'}) =>
    LedgerTransaction(
      id: 'u-quick-log',
      workspaceId: 'me',
      title: 'Saravana Bhavan',
      date: DateTime(2026, 12, 5, 10, 22),
      kind: TransactionKind.expense,
      category: category,
      status: RecordStatus.verified,
      postings: [Posting(account, -25000), Posting('expense', 25000)],
    );

void main() {
  group('AppController quick log', () {
    test('drafts a waiting capture from its payment', () {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      final id = _ingest(app);
      final draft = app.captureDraft(id)!;
      expect(draft.amountPaise, 25000);
      expect(draft.kind, TransactionKind.expense);
      expect(draft.payee, isNotEmpty);
      expect(draft.date, app.captureQueue[id]!.txnTime);
      expect(app.captureDraft('missing'), isNull);
    });

    test('records, links and learns, and only once', () {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      final id = _ingest(app);
      app.requestCaptureFromPrompt('sms-1');
      final revision = app.durableRevision;

      expect(app.recordCapture(id, _expense('Food'), always: true), isTrue);
      expect(app.durableRevision, greaterThan(revision));
      expect(app.transactions.any((t) => t.id == 'u-quick-log'), isTrue);
      final capture = app.captureQueue[id]!;
      expect(capture.status, CaptureStatus.recorded);
      expect(capture.transactionId, 'u-quick-log');
      expect(app.matchedImports['capture:$id'], 'u-quick-log');
      expect(app.matchedImports['upi-ref:434512345678'], 'u-quick-log');
      expect(app.captureRequest, isNull);
      final rule = app.payeeRules.values.single;
      expect(rule.category, 'Food');
      expect(rule.accountId, 'bank');
      expect(rule.pinned, isTrue);
      expect(app.captureDraft(id), isNull, reason: 'nothing left to add');

      expect(app.recordCapture(id, _expense('Food')), isFalse);
      expect(
        app.transactions.where((t) => t.id == 'u-quick-log'),
        hasLength(1),
      );
    });

    test('the next payment to that payee starts from the learned choice', () {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      app.recordCapture(_ingest(app), _expense('Food', account: 'card'));
      app.ingestCapturedMessages([
        (
          key: 'sms-2',
          source: CaptureSource.sms,
          sender: 'VM-HDFCBK',
          text: _hdfc.replaceFirst('434512345678', '434599999999'),
          receivedAt: DateTime(2026, 12, 6, 9),
          possibleDuplicate: false,
        ),
      ]);
      final next = app.captureQueue.captures.firstWhere(
        (c) => c.status == CaptureStatus.pending,
      );
      final draft = app.captureDraft(next.id)!;
      expect(draft.category, 'Food');
      expect(draft.accountId, 'card');
    });

    test('Together records are not taken as captures', () {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      final id = _ingest(app);
      final shared = LedgerTransaction(
        id: 'u-shared',
        workspaceId: 'together',
        title: 'Dinner',
        date: DateTime(2026, 12, 5),
        kind: TransactionKind.expense,
        postings: const [Posting('shared', -25000), Posting('expense', 25000)],
      );
      expect(app.recordCapture(id, shared), isFalse);
      expect(app.captureQueue[id]!.status, CaptureStatus.pending);
    });
  });

  testWidgets('the entry form opens a capture as Quick log and records it', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final app = AppController(repo: DemoRepository());
    addTearDown(app.dispose);
    final id = _ingest(app);
    final payee = app.captureDraft(id)!.payee;

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: EntryFormScreen(entry: EntryKind.expense, captureId: id),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Payment to $payee'), findsOneWidget);
    expect(find.text('Quick log'), findsOneWidget);
    expect(find.text('Always use for this payee'), findsOneWidget);

    await tester.tap(find.byTooltip('Save record'));
    await tester.pumpAndSettle();

    final capture = app.captureQueue[id]!;
    expect(capture.status, CaptureStatus.recorded);
    final record = app.transactions.firstWhere(
      (t) => t.id == capture.transactionId,
    );
    expect(record.amountPaise, 25000);
    expect(record.workspaceId, 'me');
    expect(record.title, payee);
  });

  testWidgets('a prompt request opens Quick log once', (tester) async {
    kUseGoogleFonts = false;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    final app = AppController(repo: DemoRepository());
    addTearDown(app.dispose);
    final id = _ingest(app);
    final payee = app.captureDraft(id)!.payee;

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const CaptureRequestOpener(child: Scaffold(body: Text('Home'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Payment to $payee'), findsNothing);

    expect(app.requestCaptureFromPrompt('sms-1'), isTrue);
    await tester.pumpAndSettle();
    expect(find.text('Payment to $payee'), findsOneWidget);
    expect(app.captureRequest, isNull, reason: 'taken by the opener');

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(app.captureQueue[id]!.status, CaptureStatus.pending);
  });
}
