import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/restricted_settings_help.dart';
import 'package:finance_app/ui/screens/payment_popup/payment_popup_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('kanakupulla/capture');

/// A phone whose permissions start off, as on a fresh install.
class _Phone {
  bool mail = false;
  bool enabled = false, sms = false, alerts = false, prompts = false;
  bool battery = false, grantSms = true;
  bool overApps = false, overAppsAllowed = false;

  /// The phone's Autostart switch: absent (null), on, off or unknown.
  String? autostart;
  final calls = <String>[];

  Future<Object?> handle(MethodCall call) async {
    calls.add(call.method);
    switch (call.method) {
      case 'status':
        return {
          'enabled': enabled,
          'sms': sms,
          'notifications': alerts,
          'prompts': prompts,
          'battery': battery,
          'autostart': ?autostart,
          'mail': mail,
          'overApps': overApps,
          'overAppsAllowed': overAppsAllowed,
        };
      case 'setEnabled':
        enabled = call.arguments == true;
        return null;
      case 'setMailEnabled':
        mail = call.arguments == true;
        return null;
      case 'setOverApps':
        overApps = call.arguments == true;
        return null;
      case 'sendTest':
        return prompts;
      case 'openOverlayAccess':
        return true;
      case 'requestSms':
        return sms = grantSms;
      case 'requestPrompts':
        return prompts = true;
      case 'openNotificationAccess':
      case 'openBatterySettings':
      case 'openAppSettings':
        return true;
      case 'openAutostartSettings':
        autostart = 'on';
        return true;
    }
    return null;
  }
}

Future<_Phone> _open(WidgetTester tester, [_Phone? start]) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(430, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final phone = start ?? _Phone();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_channel, phone.handle);
  addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  final app = AppController(repo: DemoRepository());
  addTearDown(app.dispose);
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
          home: const PaymentPopupScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return phone;
}

Future<void> _openAppInfoFromHelp(WidgetTester tester, _Phone phone) async {
  final help = find.widgetWithText(SnackBarAction, 'Help');
  expect(help, findsOneWidget);
  await tester.tap(help);
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
  expect(phone.calls, isNot(contains('openAppSettings')));
  await tester.tap(find.widgetWithText(FilledButton, 'Open App info'));
  await tester.pumpAndSettle();
  expect(phone.calls, contains('openAppSettings'));
  expect(find.byType(BottomSheet), findsNothing);
}

void main() {
  testWidgets('turns capture on only after the disclosure', (tester) async {
    final phone = await _open(tester);
    expect(find.text('Turn on to get a prompt after each payment.'), findsOne);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Log payments as they happen'), findsOneWidget);
    expect(phone.calls, isNot(contains('requestSms')));

    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(phone.enabled, isFalse);
    expect(phone.calls, isNot(contains('requestSms')));

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn on'));
    await tester.pumpAndSettle();
    expect(phone.calls, containsAllInOrder(['requestSms', 'requestPrompts']));
    expect(phone.enabled, isTrue);
    expect(find.text('Ready. A prompt appears after each payment.'), findsOne);
  });

  testWidgets('refusing SMS while enabling capture still turns it on', (
    tester,
  ) async {
    final phone = await _open(tester, _Phone()..grantSms = false);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Turn on'));
    await tester.pumpAndSettle();
    expect(
      phone.calls,
      containsAllInOrder(['requestSms', 'requestPrompts', 'setEnabled']),
    );
    expect(phone.enabled, isTrue);
    expect(find.text('SMS access is off.'), findsOneWidget);
    await _openAppInfoFromHelp(tester, phone);
  });

  testWidgets('turning off stops capture without asking', (tester) async {
    final phone = await _open(
      tester,
      _Phone()
        ..enabled = true
        ..sms = true
        ..prompts = true,
    );
    expect(find.text('Ready. A prompt appears after each payment.'), findsOne);
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(phone.enabled, isFalse);
    expect(find.text('Log payments as they happen'), findsNothing);
  });

  testWidgets('bank mail and automatic saving explain themselves first', (
    tester,
  ) async {
    final phone = await _open(
      tester,
      _Phone()
        ..enabled = true
        ..sms = true
        ..prompts = true,
    );
    await tester.tap(find.text('Bank mail alerts'));
    await tester.pumpAndSettle();
    expect(phone.mail, isFalse);
    await tester.tap(find.text('Turn on').last);
    await tester.pumpAndSettle();
    expect(phone.mail, isTrue);
    await tester.tap(find.text('No bank mail read yet'));
    await tester.pumpAndSettle();
    expect(find.text('If bank mail does not show here'), findsOne);
    await tester.tap(find.text('Got it'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save small payments for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Turn on').last);
    await tester.pumpAndSettle();
    expect(find.text('Up to ₹500'), findsOne);
  });

  testWidgets('the card over other apps is explained, then allowed', (
    tester,
  ) async {
    final phone = await _open(
      tester,
      _Phone()
        ..enabled = true
        ..sms = true
        ..prompts = true,
    );
    expect(find.text('Display over other apps'), findsNothing);
    await tester.tap(find.text('Show over other apps'));
    await tester.pumpAndSettle();
    expect(phone.overApps, isFalse);
    await tester.tap(find.text('Turn on').last);
    await tester.pumpAndSettle();
    expect(phone.overApps, isTrue);
    expect(phone.calls, contains('openOverlayAccess'));
    expect(find.text('Display over other apps'), findsOne);
    expect(find.text('Allow it in the check below to use this'), findsOne);

    phone.overAppsAllowed = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('A small card on top of the payment app'), findsOne);
  });

  testWidgets('a test pop-up says when it comes', (tester) async {
    final phone = await _open(
      tester,
      _Phone()
        ..enabled = true
        ..sms = true
        ..prompts = true,
    );
    await tester.scrollUntilVisible(find.text('Send a test pop-up'), 100);
    await tester.tap(find.text('Send a test pop-up'));
    await tester.pumpAndSettle();
    expect(phone.calls, contains('sendTest'));
    expect(
      find.text('Coming in 5 seconds. Open another app to see it there.'),
      findsOne,
    );
  });

  testWidgets('says what is missing and asks before each permission', (
    tester,
  ) async {
    final phone = await _open(
      tester,
      _Phone()
        ..enabled = true
        ..prompts = true
        ..grantSms = false,
    );
    expect(
      find.text('Not ready: allow bank SMS or payment-app alerts.'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(TextButton, 'Turn on'));
    await tester.pumpAndSettle();
    expect(find.text('Allow payment-app alerts'), findsOneWidget);
    await tester.tap(find.text('Open settings'));
    await tester.pumpAndSettle();
    expect(phone.calls, contains('openNotificationAccess'));

    // Coming back from Android settings reads the access again.
    phone.alerts = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Ready. A prompt appears after each payment.'), findsOne);

    await tester.tap(find.widgetWithText(TextButton, 'Allow'));
    await tester.pumpAndSettle();
    expect(phone.calls, isNot(contains('requestSms')));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(phone.calls, contains('requestSms'));
    expect(find.text('SMS access is off.'), findsOneWidget);
    await _openAppInfoFromHelp(tester, phone);
  });

  testWidgets('Android access help shows until both accesses are on', (
    tester,
  ) async {
    final phone = await _open(tester, _Phone()..alerts = true);
    final row = find.widgetWithText(MenuRow, 'Android denied access?');
    await tester.scrollUntilVisible(row, 100);
    expect(row, findsOneWidget);

    Future<void> resume() async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    }

    phone.sms = true;
    await resume();
    expect(row, findsNothing);

    phone.alerts = false;
    await resume();
    await tester.scrollUntilVisible(row, 100);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Open App info'), findsOneWidget);
  });

  for (final brightness in Brightness.values) {
    testWidgets('access help fits at 200% text in ${brightness.name} mode', (
      tester,
    ) async {
      kUseGoogleFonts = false;
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showRestrictedSettingsHelp(
                  context,
                  const PlatformDeviceServices(),
                ),
                child: const Text('Help'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Help'));
      await tester.pumpAndSettle();
      expect(
        find.text('Open App info for Kanakupulla.').hitTestable(),
        findsOneWidget,
      );

      final dismiss = find.widgetWithText(TextButton, 'Not now');
      await tester.ensureVisible(dismiss);
      await tester.pumpAndSettle();
      expect(find.text('Open App info').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(dismiss);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
    });
  }

  testWidgets('Autostart shows only on phones that have it', (tester) async {
    await _open(
      tester,
      _Phone()
        ..enabled = true
        ..sms = true
        ..prompts = true,
    );
    expect(find.text('Autostart'), findsNothing);
    expect(find.text('Ready. A prompt appears after each payment.'), findsOne);
  });

  testWidgets('Autostart off on a Xiaomi phone blocks Ready', (tester) async {
    final phone = await _open(
      tester,
      _Phone()
        ..enabled = true
        ..sms = true
        ..prompts = true
        ..autostart = 'off',
    );
    expect(find.text('Not ready: allow Autostart.'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Autostart'), 100);
    final row = find.ancestor(
      of: find.text('Autostart'),
      matching: find.byType(MenuRow),
    );
    await tester.tap(find.descendant(of: row, matching: find.text('Turn on')));
    await tester.pumpAndSettle();
    expect(phone.calls, contains('openAutostartSettings'));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Ready. A prompt appears after each payment.'), findsOne);
  });
}
