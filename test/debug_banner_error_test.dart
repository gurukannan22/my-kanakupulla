import 'package:finance_app/main.dart';
import 'package:finance_app/data/device_book_store.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('an unavailable device book hides the DEBUG ribbon on Retry', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({
      'kanakupulla.private.v1.offline': 'invalid synthetic fixture',
    });
    await tester.pumpWidget(
      DeviceSession(
        services: const PlatformDeviceServices(),
        openBook: () =>
            const DeviceBookStore().open(owner: 'offline', name: 'Synthetic'),
        builder: (controller) => FinanceApp(controller: controller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    expect(
      tester
          .widget<MaterialApp>(find.byType(MaterialApp))
          .debugShowCheckedModeBanner,
      isFalse,
    );
  });
}
