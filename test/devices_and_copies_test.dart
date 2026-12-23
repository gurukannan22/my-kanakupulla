import 'package:finance_app/application/earlier_copies.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/earlier_copies/earlier_copies_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

class _Copies implements EarlierCopies {
  _Copies(this.all);
  final List<EarlierCopy> all;
  int? broughtBack;

  @override
  Future<List<EarlierCopy>> list() async => all;
  @override
  Future<bool> bringBack(int id) async {
    broughtBack = id;
    return true;
  }
}

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;

  Future<_Copies> show(WidgetTester tester, List<EarlierCopy> all) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final copies = _Copies(all);
    app.earlierCopies = copies;
    await tester.pumpWidget(
      ProviderScope(
        child: BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const EarlierCopiesScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return copies;
  }

  testWidgets('going back to an earlier copy asks first', (tester) async {
    final copies = await show(tester, [
      EarlierCopy(
        id: 7,
        at: DateTime(2026, 1, 2, 9),
        reason: CopyReason.daily,
        accounts: 3,
        records: 12,
      ),
    ]);
    await tester.tap(find.textContaining('12 records'));
    await tester.pumpAndSettle();
    expect(find.text('Go back to this copy?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(copies.broughtBack, isNull);

    await tester.tap(find.textContaining('12 records'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go back'));
    await tester.pumpAndSettle();
    expect(copies.broughtBack, 7);
  });

  testWidgets('without copies the screen says when they start', (tester) async {
    await show(tester, const []);
    expect(tester.takeException(), isNull);
    expect(find.byType(ListTile), findsNothing);
  });
}
