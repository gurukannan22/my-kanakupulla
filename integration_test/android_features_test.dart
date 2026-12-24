import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/device_book_store.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:finance_app/data/statement_pdf.dart';
import 'package:finance_app/data/statements.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';

/// A single-page synthetic statement with a valid PDF cross-reference table.
Uint8List fixturePdf([String row = '2026-11-03 Bus -12.50']) {
  final content = 'BT /F1 12 Tf 30 700 Td ($row) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${content.length} >>\nstream\n$content\nendstream',
  ];
  final text = StringBuffer('%PDF-1.4\n'), offsets = <int>[];
  for (final (i, obj) in objects.indexed) {
    offsets.add(text.length);
    text.write('${i + 1} 0 obj\n$obj\nendobj\n');
  }
  final start = text.length;
  text.write('xref\n0 6\n0000000000 65535 f \n');
  for (final offset in offsets) {
    text.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  text.write('trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n$start\n%%EOF\n');
  return ascii.encode(text.toString());
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('manual expense survives reopening the Android app session', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final owner = 'test-${DateTime.now().microsecondsSinceEpoch}';
    const storage = FlutterSecureStorage();
    Widget app() => DeviceSession(
      services: const PlatformDeviceServices(),
      openBook: () =>
          const DeviceBookStore().open(owner: owner, name: 'Fixture'),
      builder: (book) => FinanceApp(controller: book),
    );
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 80 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsWidgets);
    }

    try {
      await tester.pumpWidget(app());
      await waitFor(find.bySemanticsLabel('Add transaction'));
      await tester.tap(find.bySemanticsLabel('Add transaction'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Integration tea',
      );
      await tester.enterText(find.byType(TextFormField).at(1), '42.50');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save transaction'));
      await tester.tap(find.text('Save transaction'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(app());
      await waitFor(find.text('Activity'));
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(find.text('Integration tea'), findsOneWidget);
      expect(find.text('−₹42.50'), findsOneWidget);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      await storage.delete(key: 'kanakupulla.private.v1.$owner');
      await storage.delete(key: 'kanakupulla.private.v1.$owner.autoSms');
    }
  });
  Future<ReadStatement> readPdf([String? row]) async => readStatementPages(
    (await readStatementPdf(
      row == null ? fixturePdf() : fixturePdf(row),
      askPassword: ({required wrong}) async => null,
    ))!,
  );
  testWidgets('Android extracts a synthetic PDF on device', (tester) async {
    // Short on digits, so this also draws the page and recognises its text.
    expect((await readPdf()).lines.single.signed, -1250);
  });
  testWidgets('Android rejects a PDF whose columns have no names', (
    tester,
  ) async {
    await expectLater(
      readPdf('2026-11-30 Coffee -499.00 9501.00'),
      throwsFormatException,
    );
  });
  testWidgets('keystore saves and reloads a personal book', (tester) async {
    const storage = FlutterSecureStorage();
    final key = 'feature-test.${DateTime.now().microsecondsSinceEpoch}';
    try {
      await storage.write(
        key: key,
        value: encodeBook(decodeBook(null, 'Fixture')),
      );
      expect(
        decodeBook(await storage.read(key: key), 'Fixture').accounts.single.id,
        'cash',
      );
    } finally {
      await storage.delete(key: key);
    }
  });
  testWidgets('on-device OCR reads a generated receipt', (tester) async {
    final directory = await Directory.systemTemp.createTemp(
      'kanakupulla-fixture',
    );
    final recognizer = TextRecognizer();
    try {
      final recorder = ui.PictureRecorder(), canvas = ui.Canvas(recorder);
      canvas.drawColor(Colors.white, ui.BlendMode.src);
      final text = TextPainter(
        text: const TextSpan(
          text: 'RECEIPT 1250',
          style: TextStyle(
            fontFamily: 'sans-serif',
            fontSize: 52,
            color: Colors.black,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, const Offset(24, 24));
      final image = await recorder.endRecording().toImage(500, 120);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = await File('${directory.path}/sample.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
      final result = await recognizer.processImage(
        InputImage.fromFilePath(file.path),
      );
      expect(result.text, contains('1250'));
    } finally {
      await recognizer.close();
      await directory.delete(recursive: true);
    }
  });
}
