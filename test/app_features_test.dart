import 'dart:io';

import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/add_action.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/screens/explore/app_features.dart';
import 'package:finance_app/ui/screens/explore/find_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('everyday words find the right feature', () {
    Iterable<AppFeature> find(String q) =>
        AppFeature.values.where((f) => f.matches(q));
    expect(find('netflix'), [AppFeature.trackers]);
    expect(find('split'), contains(AppFeature.lists));
    expect(find('EMI'), containsAll([AppFeature.bills, AppFeature.loans]));
    expect(find('gold loan'), contains(AppFeature.goldLoans));
    expect(find('dark'), [AppFeature.appearance]);
    expect(find('label'), contains(AppFeature.tags));
    expect(find(''), AppFeature.values);
    expect(find('zzz'), isEmpty);
  });

  test('no floating add button can hide or cover a row again', () {
    final floating = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            file.readAsStringSync().contains('floatingActionButton:'))
          file.path,
    ];
    expect(floating, isEmpty, reason: 'Use AddAction in a ThumbBar');
  });

  test('a late planned payment is flagged until it is paid', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final today = DateTime(2026, 12, 23);
    expect(AppFeature.bills.needsYou(app, today), isFalse);
    PlannerItem rent({bool done = false}) => PlannerItem(
      id: 'rent',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Rent',
      amount: 1500000,
      date: DateTime(2026, 12, 20),
      done: done,
    );
    app.saveItem(rent());
    expect(AppFeature.bills.needsYou(app, today), isTrue);
    expect(AppFeature.bills.status(app, today), '1 overdue');
    app.saveItem(rent(done: true));
    expect(AppFeature.bills.needsYou(app, today), isFalse);
  });

  testWidgets('every feature opens from Find without an error', (tester) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const FindScreen()),
      ),
    );
    await tester.pumpAndSettle();
    for (final feature in AppFeature.values) {
      if (!feature.available(app, onDevice: false)) continue;
      await tester.enterText(find.byType(TextField), feature.title);
      await tester.pumpAndSettle();
      await tester.tap(
        find
            .descendant(
              of: find.byType(MenuRow),
              matching: find.text(feature.title),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: feature.title);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      for (final add in find.byType(AddAction).hitTestable().evaluate()) {
        final box = add.renderObject! as RenderBox;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        expect(bottom, greaterThan(560), reason: feature.title);
      }
      expect(
        find.text('All features').hitTestable(),
        findsNothing,
        reason: feature.title,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear search'));
    await tester.pumpAndSettle();
    expect(find.text('Accounts'), findsOneWidget);
  });
}
