import 'dart:io';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/payment_capture_channel.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:flutter_test/flutter_test.dart';

const _kotlin =
    'android/app/src/main/kotlin/dev/local/finance_app/CaptureAllowList.kt';

Set<String> _kotlinSet(String name) {
  final source = File(_kotlin).readAsStringSync();
  final block = RegExp(
    'val $name = setOf\\(([^)]*)\\)',
    dotAll: true,
  ).firstMatch(source)!;
  return {
    for (final m in RegExp(r'"([^"]+)"').allMatches(block.group(1)!))
      m.group(1)!,
  };
}

CapturedMessage _sms(
  String text, {
  String sender = 'VM-HDFCBK',
  String key = '',
}) => (
  key: key,
  source: CaptureSource.sms,
  sender: sender,
  text: text,
  receivedAt: DateTime(2026, 12, 5, 10, 22),
  possibleDuplicate: false,
);

void main() {
  group('native allow-list', () {
    test('Kotlin bank senders match the Dart list', () {
      expect(_kotlinSet('bankSmsSenders'), bankSmsSenders.keys.toSet());
    });

    test('Kotlin payment apps match the Dart list', () {
      expect(_kotlinSet('paymentAppPackages'), paymentAppPackages.keys.toSet());
    });

    test('Kotlin mail apps and bank names match the Dart lists', () {
      expect(_kotlinSet('mailAppPackages'), mailAppPackages);
      expect(_kotlinSet('mailBankSenders'), mailBankSenders.keys.toSet());
      expect(_kotlinSet('mailBankAddresses'), mailBankAddresses.keys.toSet());
    });

    test('the manifest declares both capture sources', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android.permission.RECEIVE_SMS'));
      expect(manifest, contains('.PaymentSmsReceiver'));
      expect(manifest, contains('android.permission.BROADCAST_SMS'));
      expect(manifest, contains('.PaymentNotificationListener'));
      expect(
        manifest,
        contains('android.permission.BIND_NOTIFICATION_LISTENER_SERVICE'),
      );
      expect(manifest, isNot(contains('USE_FULL_SCREEN_INTENT')));
      expect(manifest, contains('android.permission.SYSTEM_ALERT_WINDOW'));
      expect(
        RegExp(
          r'android:name="\.PaymentPromptActionReceiver"\s+'
          r'android:exported="false"',
        ).hasMatch(manifest),
        isTrue,
        reason: 'only the prompt itself may answer for the owner',
      );
    });
  });

  group('decodeCapturedMessages', () {
    test('keeps well-formed allow-listed rows', () {
      final rows = decodeCapturedMessages([
        {
          'key': 'prompt-1',
          'source': 'notification',
          'sender': 'com.phonepe.app',
          'text': '₹90 paid to Tea Stall',
          'receivedAt': 1765000000000,
        },
      ]);
      expect(rows.single.key, 'prompt-1');
      expect(rows.single.possibleDuplicate, isFalse);
      expect(rows.single.source, CaptureSource.notification);
      expect(rows.single.sender, 'com.phonepe.app');
      expect(
        rows.single.receivedAt,
        DateTime.fromMillisecondsSinceEpoch(1765000000000),
      );
    });

    test('drops malformed and non-allow-listed rows', () {
      final rows = decodeCapturedMessages([
        null,
        'text',
        {'source': 'email', 'sender': 'x', 'text': 'y', 'receivedAt': 1},
        {
          'source': 'sms',
          'sender': 'VM-SWIGGY',
          'text': 'Rs 90',
          'receivedAt': 1,
        },
        {
          'source': 'notification',
          'sender': 'com.whatsapp',
          'text': '₹90 paid',
          'receivedAt': 1,
        },
        {'source': 'sms', 'sender': 'HDFCBK', 'text': ' ', 'receivedAt': 1},
        {'source': 'sms', 'sender': 'HDFCBK', 'text': 'Rs 9', 'receivedAt': 0},
        {'source': 'sms', 'sender': 'HDFCBK', 'text': 'Rs 9'},
      ]);
      expect(rows, isEmpty);
    });
  });

  group('AppController.ingestCapturedMessages', () {
    AppController book() => AppController(
      repo: InMemoryLedger(),
      profileName: 'Balli',
      local: true,
    );

    test('queues parsed payments and holds their text for local storage', () {
      final app = book();
      addTearDown(app.dispose);
      var notified = 0;
      app.addListener(() => notified++);
      final revision = app.durableRevision;

      final changed = app.ingestCapturedMessages([
        _sms(
          'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
          'On 05/12/26 Ref 434512345678',
        ),
        _sms('Your OTP is 123456. Do not share it with anyone.'),
        _sms('Sent Rs.99', sender: 'VM-AMAZON'),
      ]);

      expect(changed, 1);
      expect(notified, 1);
      expect(app.durableRevision, revision + 1);
      final capture = app.captureQueue.captures.single;
      expect(app.pendingCaptureTexts.single.captureId, capture.id);
      app.clearCaptureTexts(1);
      expect(app.pendingCaptureTexts, isEmpty);
    });

    test('merges the bank SMS and app notification for one payment', () {
      final app = book();
      addTearDown(app.dispose);
      app.ingestCapturedMessages([
        (
          key: 'gpay-1',
          source: CaptureSource.notification,
          sender: 'com.google.android.apps.nbu.paisa.user',
          text: '₹250 paid to Saravana Bhavan',
          receivedAt: DateTime(2026, 12, 5, 10, 22),
          possibleDuplicate: false,
        ),
        _sms(
          'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
          'On 05/12/26 Ref 434512345678',
        ),
      ]);
      expect(app.captureQueue.captures, hasLength(1));
      expect(app.pendingCaptureTexts, hasLength(2));
    });

    test('a prompt opens the capture its message fed', () {
      final app = book();
      addTearDown(app.dispose);
      const hdfc =
          'Sent Rs.250.00 From HDFC Bank A/C *1234 To SARAVANA BHAVAN '
          'On 05/12/26 Ref 434512345678';
      app.ingestCapturedMessages([
        (
          key: 'gpay-1',
          source: CaptureSource.notification,
          sender: 'com.google.android.apps.nbu.paisa.user',
          text: '₹250 paid to Saravana Bhavan',
          receivedAt: DateTime(2026, 12, 5, 10, 22),
          possibleDuplicate: false,
        ),
        _sms(hdfc, key: 'sms-1'),
      ]);
      final id = app.captureQueue.captures.single.id;
      var notified = 0;
      app.addListener(() => notified++);
      final revision = app.durableRevision;

      // Both prompts of one merged payment open the same capture.
      expect(app.requestCaptureFromPrompt('sms-1'), isTrue);
      expect(app.captureRequest, id);
      expect(app.requestCaptureFromPrompt('gpay-1'), isTrue);
      expect(app.takeCaptureRequest(), id);
      expect(app.captureRequest, isNull);
      expect(notified, 2);
      expect(app.durableRevision, revision, reason: 'not saved to the book');

      expect(app.requestCaptureFromPrompt('unknown'), isFalse);
      app.captureQueue.record(id, 'tx-1', accountId: 'cash');
      expect(
        app.requestCaptureFromPrompt('sms-1'),
        isFalse,
        reason: 'a recorded payment has nothing left to add',
      );
    });

    test('nothing parsed leaves the book untouched', () {
      final app = book();
      addTearDown(app.dispose);
      final revision = app.durableRevision;
      expect(app.ingestCapturedMessages([_sms('Hello from your bank')]), 0);
      expect(app.durableRevision, revision);
      expect(app.pendingCaptureTexts, isEmpty);
    });
  });
}
