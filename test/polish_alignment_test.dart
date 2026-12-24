import 'package:finance_app/ui/common/adaptive_pair.dart';
import 'package:finance_app/ui/common/header_block.dart';
import 'package:finance_app/ui/common/menu_row.dart';
import 'package:finance_app/ui/common/pop_in.dart';
import 'package:finance_app/ui/common/section_title.dart';
import 'package:finance_app/ui/common/tick_mark.dart';
import 'package:finance_app/ui/common/reveal.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => kUseGoogleFonts = false);

  Widget app(Widget child, {bool reduced = false, double text = 1}) =>
      MaterialApp(
        theme: buildTheme(),
        builder: (context, page) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduced,
            textScaler: TextScaler.linear(text),
          ),
          child: page!,
        ),
        home: Scaffold(
          body: Center(child: SizedBox(width: 360, child: child)),
        ),
      );

  testWidgets('a section button ends where a section note ends', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        Column(
          children: [
            const SectionTitle('One', note: '3 active'),
            SectionTitle('Two', action: 'Add', onAction: () {}),
          ],
        ),
      ),
    );
    expect(
      tester.getRect(find.text('Add')).right,
      closeTo(tester.getRect(find.text('3 active')).right, 1),
    );
  });

  testWidgets('a stacked button starts where its row starts', (tester) async {
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => AdaptivePair(
            primary: const Text('Repaid'),
            secondary: TextButton(
              style: AdaptivePair.buttonStyle(context),
              onPressed: () {},
              child: const Text('Add'),
            ),
          ),
        ),
        text: 2,
      ),
    );
    expect(
      tester.getRect(find.text('Add')).left,
      closeTo(tester.getRect(find.text('Repaid')).left, 1),
    );
  });

  testWidgets('a menu arrow reaches the edge that amounts end on', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(MenuRow(icon: Icons.add, title: 'Row', onTap: () {})),
    );
    final row = tester.getRect(find.byType(MenuRow));
    // The arrow is drawn 8 inside its 24 icon.
    final arrow = tester.getRect(find.byIcon(Icons.chevron_right_rounded));
    expect(arrow.right - 8, closeTo(row.right - K.rowPad, 1.5));
  });

  testWidgets('a debt card keeps its fill under it as it rises in', (
    tester,
  ) async {
    final book = AppController(repo: InMemoryLedger(), local: true);
    book.addDebt(
      Debt(
        id: 'd1',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Asha',
        amountPaise: 5000,
        date: DateTime(2026, 8, 6),
      ),
    );
    await tester.pumpWidget(
      BookScope(
        controller: book,
        child: const MaterialApp(home: DebtsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Reveal), findsWidgets);
    // An Ink here is painted by the page, so it stays where the card began.
    expect(find.textContaining('Asha'), findsWidgets);
    expect(find.byType(Ink), findsNothing);
  });

  for (final reduced in [false, true]) {
    testWidgets('small marks move only when they change, reduced: $reduced', (
      tester,
    ) async {
      Widget marks(bool on) => app(
        Column(
          children: [
            PopIn(shown: on, child: const Text('Mark')),
            TickMark(ticked: on),
            AlertDot(shown: on, color: Colors.red, child: const Text('Bell')),
          ],
        ),
        reduced: reduced,
      );
      double shownOf(Type type) => tester
          .widget<Opacity>(
            find.descendant(
              of: find.byType(type),
              matching: find.byType(Opacity),
            ),
          )
          .opacity;

      // Already on when the page opens: nothing plays.
      await tester.pumpWidget(marks(true));
      expect(shownOf(PopIn), 1);
      expect(tester.widget<Badge>(find.byType(Badge)).smallSize, 9);
      await tester.pumpWidget(const SizedBox());

      await tester.pumpWidget(marks(false));
      expect(shownOf(PopIn), 0);
      expect(tester.widget<Badge>(find.byType(Badge)).isLabelVisible, false);

      await tester.pumpWidget(marks(true));
      await tester.pump(const Duration(milliseconds: 30));
      final middle = reduced ? equals(1) : inExclusiveRange(0, 1);
      expect(shownOf(PopIn), middle);
      expect(shownOf(TickMark), middle);
      await tester.pumpAndSettle();
      expect(shownOf(PopIn), 1);
      expect(
        tester.widget<Badge>(find.byType(Badge)).smallSize,
        closeTo(9, .1),
      );
    });

    testWidgets('header progress runs to its value, reduced: $reduced', (
      tester,
    ) async {
      await tester.pumpWidget(app(const HeaderBar(.6), reduced: reduced));
      double value() => tester
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value!;
      await tester.pump(const Duration(milliseconds: 40));
      expect(value(), reduced ? .6 : lessThan(.6));
      await tester.pumpAndSettle();
      expect(value(), closeTo(.6, .002));
    });
  }
}
