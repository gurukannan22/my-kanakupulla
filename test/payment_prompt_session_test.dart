import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/book_session.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// One widget test per file: BookSession's static save queue would carry
// this test's fake clock into the next widget test.
void main() {
  setUp(() => kUseGoogleFonts = false);

  testWidgets('a category picked on the pop-up is saved when the app opens, and '
      'its statement row is not offered again', (tester) async {
    const channel = MethodChannel('kanakupulla/capture');
    final hints = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      switch (call.method) {
        case 'drain':
          return [
            {
              'key': 'prompt-1',
              'source': 'sms',
              'sender': 'VM-HDFCBK',
              'text':
                  'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
                  'On 05/12/26 Ref 434512345678',
              'receivedAt': DateTime(2026, 12, 5, 10).millisecondsSinceEpoch,
            },
          ];
        case 'takeChoices':
          return {'prompt-1': 'Snacks'};
        case 'setHints':
          hints.add(call.arguments as Map<Object?, Object?>);
      }
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final book = AppController(repo: DemoRepository());
    final bank = book.activeAccountsFor('me').firstWhere((a) => a.id == 'bank');
    final before = book.transactions.length;
    book.loadCaptures(
      rules: const [],
      appLinkedAccounts: {'HDFCBK': bank.id, 'VM-HDFCBK': bank.id},
    );
    await tester.pumpWidget(
      DeviceSession(
        services: const PlatformDeviceServices(),
        openBook: () async =>
            OpenBook(controller: book, save: (_) async {}, close: () async {}),
        builder: (controller) => MaterialApp(
          theme: buildTheme(),
          home: BookScope(
            controller: controller,
            child: ImportReview(
              loadStatement: () async => PickedStatement(
                lines: [
                  StatementLine(
                    'statement-v2:file:a:1:b',
                    DateTime(2026, 12, 5),
                    'UPI-SARAVANA BHAVAN-434512345678',
                    -25000,
                  ),
                ],
                source: 'a.csv',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(book.transactions, hasLength(before + 1));
    final saved = book.transactions.firstWhere((t) => t.category == 'Snacks');
    expect(saved.postings.first.accountId, bank.id);
    expect(book.capturesToReview, isEmpty);
    final payees = hints.last['payees']! as List;
    expect(payees.any((p) => (p as List).last == 'Snacks'), isTrue);

    await tester.tap(find.text('Choose an account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(bank.name).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose statement'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Already saved from a payment alert'),
      findsOneWidget,
    );
    expect(find.text('Add as expense'), findsNothing);

    // Signing out leaves no payee names for the pop-up.
    await tester.pumpWidget(const SizedBox());
    expect(hints.last['payees'], isEmpty);
  });
}
