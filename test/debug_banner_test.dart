import 'package:finance_app/main.dart';
import 'package:finance_app/data/device_book_store.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'offline loading, lock screen, and app root hide the DEBUG ribbon',
    (tester) async {
      kUseGoogleFonts = false;
      final book = decodeBook(null, 'Synthetic');
      book.setLock(true);
      FlutterSecureStorage.setMockInitialValues({
        'kanakupulla.private.v1.offline': encodeBook(book),
      });
      book.dispose();
      bool shown(Widget w) => w is MaterialApp && w.debugShowCheckedModeBanner;
      await tester.pumpWidget(
        DeviceSession(
          services: const PlatformDeviceServices(),
          openBook: () =>
              const DeviceBookStore().open(owner: 'offline', name: 'Synthetic'),
          builder: (controller) => FinanceApp(controller: controller),
        ),
      );
      expect(find.byWidgetPredicate(shown, skipOffstage: false), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Unlock Kanakupulla'), findsOneWidget);
      expect(find.byType(MaterialApp, skipOffstage: false), findsNWidgets(2));
      expect(find.byWidgetPredicate(shown, skipOffstage: false), findsNothing);
    },
  );
}
