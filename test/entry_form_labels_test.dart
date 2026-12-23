import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [360.0, 394.0, 411.0]) {
    testWidgets('record type tabs show whole words at $width wide', (
      tester,
    ) async {
      kUseGoogleFonts = false;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 844);
      addTearDown(tester.view.reset);
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: const EntryFormScreen(entry: EntryKind.expense),
          ),
        ),
      );
      await tester.pumpAndSettle();

      for (final label in ['INCOME', 'EXPENSE', 'TRANSFER', 'REPAYMENT']) {
        final text = find.text(label);
        expect(text, findsOneWidget);
        // The test font is wider than the real one, so check that the label
        // is scaled to fit instead of being cut with an ellipsis.
        expect(
          tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
          isFalse,
          reason: '$label is cut off',
        );
      }
      expect(find.text('×'), findsOneWidget);
      expect(find.text('*'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
