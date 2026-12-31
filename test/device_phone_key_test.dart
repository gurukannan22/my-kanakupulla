import 'dart:convert';

import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/data/cloud_wire.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/data/supabase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('kanakupulla/app');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test(
    'the same Android ID generates separate keys for separate owners',
    () async {
      const raw = '00000123456789ab';
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'phoneId' ? raw : null,
      );
      final first = (await readDeviceDetails('owner-a')).phone;
      final second = (await readDeviceDetails('owner-b')).phone;
      expect(first, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(first, isNot(raw));
      expect(second, isNot(first));
      expect((await readDeviceDetails('owner-a')).phone, first);
    },
  );

  test('blank, broken or unavailable Android IDs yield no key', () async {
    for (final id in [null, '   ', '9774d56d682e549c']) {
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'phoneId' ? id : null,
      );
      expect((await readDeviceDetails('owner')).phone, isNull);
    }
  });

  test('cloud rows round-trip the optional phone key', () {
    final seen = DateTime.utc(2026, 12, 25);
    final payload = withState(
      {
        'meta': withExactCopy({'savings_planning': <String, dynamic>{}}, '{}'),
      },
      CloudState(
        devices: [
          SignedInDevice(
            id: 'first',
            name: 'Phone',
            seen: seen,
            phone: 'fake-key',
          ),
          SignedInDevice(id: 'legacy', name: 'Tablet', seen: seen),
        ],
      ),
    );
    expect(stateIn(payload).devices.map((d) => (d.id, d.phone)), [
      ('first', 'fake-key'),
      ('legacy', null),
    ]);
    expect(exactVersion, 6);
  });

  test('session start uses the authentication time rather than a refreshed token time', () {
    final claims = base64Url.encode(
      utf8.encode(
        jsonEncode({
          'session_id': 'session',
          'iat': 1760000100,
          'amr': [
            {'method': 'oauth', 'timestamp': 1760000000},
            {'method': 'totp', 'timestamp': 1760000001},
          ],
        }),
      ),
    );
    final session = Session(
      accessToken: 'header.$claims.signature',
      tokenType: 'bearer',
      user: const User(
        id: 'owner',
        appMetadata: {},
        userMetadata: {},
        aud: 'authenticated',
        createdAt: '',
      ),
    );
    expect(sessionIdIn(session), 'session');
    expect(
      sessionStartIn(session),
      DateTime.fromMillisecondsSinceEpoch(1760000000000, isUtc: true),
    );
  });
}
