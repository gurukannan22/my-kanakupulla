import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/book_session.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _hdfc = {
  'source': 'sms',
  'sender': 'VM-HDFCBK',
  'text':
      'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
      'On 05/12/26 Ref 434512345678',
};

// One widget test per file: BookSession's static save queue would carry
// this test's fake clock into the next widget test.
void main() {
  setUp(() => kUseGoogleFonts = false);

  Future<(AppController, List<String>)> start(WidgetTester tester) async {
    const channel = MethodChannel('kanakupulla/capture');
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'takeOpened') {
        // Add details on the prompt opened the app, reported once.
        return calls.where((c) => c == 'takeOpened').length == 1
            ? 'prompt-1'
            : null;
      }
      if (call.method != 'drain') return null;
      // The native store clears its file once drained.
      return calls.where((c) => c == 'drain').length > 1
          ? const []
          : [
              {
                ..._hdfc,
                'key': 'prompt-1',
                'receivedAt': DateTime(
                  2026,
                  12,
                  5,
                  10,
                  22,
                ).millisecondsSinceEpoch,
              },
            ];
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final book = AppController(
      repo: InMemoryLedger(),
      profileName: 'Capture',
      local: true,
    );
    await tester.pumpWidget(
      DeviceSession(
        services: const PlatformDeviceServices(),
        openBook: () async =>
            OpenBook(controller: book, save: (_) async {}, close: () async {}),
        builder: (controller) =>
            MaterialApp(home: Scaffold(body: Text(controller.profileName))),
      ),
    );
    await tester.pumpAndSettle();
    return (book, calls);
  }

  testWidgets(
    'an unlocked session drains payments and opens the prompted one',
    (tester) async {
      final (book, calls) = await start(tester);
      expect(calls.where((c) => c == 'drain'), hasLength(1));
      expect(book.captureQueue.captures.single.amountPaise, 25000);
      expect(book.pendingCaptureTexts, hasLength(1));
      expect(book.captureRequest, book.captureQueue.captures.single.id);

      // Resuming drains again; the cleared native file adds nothing.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(calls.where((c) => c == 'drain'), hasLength(2));
      expect(book.captureQueue.captures, hasLength(1));
    },
  );
}
