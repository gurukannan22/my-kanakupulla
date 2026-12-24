import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/book_merge.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/quick_fill.dart';
import 'package:finance_app/domain/record_tags.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/category_picker.dart';
import 'package:finance_app/ui/common/ledger_icons.dart';
import 'package:finance_app/ui/common/record_label_chip.dart';
import 'package:finance_app/ui/common/tag_looks.dart';
import 'package:finance_app/ui/screens/tag_settings/tag_settings_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const _petrol = RecordTag(
  kind: TagKind.expense,
  name: 'Petrol',
  icon: 'bike',
  color: 'teal',
);

LedgerTransaction _spent(
  String id,
  String category, {
  List<String> labels = const [],
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: 'Record $id',
  category: category,
  labels: labels,
  date: DateTime(2026, 12, 20),
  kind: TransactionKind.expense,
  postings: const [Posting('cash', -10000), Posting('expense', 10000)],
);

void main() {
  GoogleFonts.config.allowRuntimeFetching = false;
  late AppController app;
  setUp(() => app = decodeBook(null, 'Fixture'));
  tearDown(() => app.dispose());

  String categoryOf(String id) =>
      app.transactions.firstWhere((t) => t.id == id).category;

  group('names', () {
    test('ready-made, app and used names cannot be taken', () {
      app.addTransaction(_spent('a', 'Bike wash', labels: ['Goa']));
      String? problem(String name, [TagKind kind = TagKind.income]) =>
          app.tagProblem(RecordTag(kind: kind, name: name));
      expect(problem(' '), 'Enter a name');
      expect(problem('groceries'), 'You already have this category');
      expect(problem('bike WASH'), 'You already have this category');
      expect(problem('Transfer'), 'The app uses this name');
      expect(problem('x' * 41), contains('40'));
      expect(problem('goa', TagKind.label), 'You already have this label');
      // A label may share its name with a category.
      expect(problem('Groceries', TagKind.label), isNull);
    });

    test('a rename reaches records, budgets and plans', () {
      app
        ..saveTag(_petrol)
        ..addTransaction(_spent('a', 'petrol'))
        ..addTransaction(_spent('b', 'Rent'))
        ..saveBudget(
          const Budget(
            id: 'b',
            workspaceId: 'me',
            title: 'Petrol',
            limitPaise: 500000,
            category: 'Petrol',
          ),
        )
        ..saveItem(
          const PlannerItem(
            id: 'p',
            workspace: 'me',
            type: PlanType.template,
            title: 'Bunk',
            amount: 10000,
            note: 'Petrol',
          ),
        );
      final before = app.transactions.length;
      app.saveTag(_petrol.copyWith(name: 'Bike fuel'), old: _petrol);
      expect(categoryOf('a'), 'Bike fuel');
      expect(categoryOf('b'), 'Rent');
      expect(app.transactions.length, before);
      expect(app.budgetsFor('me').single.category, 'Bike fuel');
      expect(app.budgetsFor('me').single.title, 'Bike fuel');
      expect(app.itemsFor('me').single.note, 'Bike fuel');
      expect(app.tags.category('Petrol'), isNull);
      expect(app.tags.category('Bike fuel')?.icon, 'bike');
    });

    test('a ready-made name stays, and its look can go back', () {
      const rent = RecordTag(kind: TagKind.expense, name: 'Rent');
      expect(
        () => app.saveTag(rent.copyWith(name: 'House'), old: rent),
        throwsStateError,
      );
      app.saveTag(rent.copyWith(color: 'pink'), old: rent);
      expect(app.tags.category('rent')?.color, 'pink');
      app.saveTag(rent, old: app.tags.category('Rent'));
      expect(app.tags.isEmpty, isTrue);
    });
  });

  group('deleting', () {
    test('a used category needs somewhere for its records', () {
      app
        ..saveTag(_petrol)
        ..addTransaction(_spent('a', 'Petrol'));
      expect(() => app.deleteTag(_petrol), throwsStateError);
      expect(categoryOf('a'), 'Petrol');
      app.deleteTag(_petrol, moveTo: 'Fuel');
      expect(categoryOf('a'), 'Fuel');
      expect(app.tags.isEmpty, isTrue);
    });

    test('a label leaves its records, and a rename never repeats one', () {
      const trip = RecordTag(kind: TagKind.label, name: 'Trip');
      app
        ..saveTag(trip)
        ..addTransaction(_spent('a', 'Rent', labels: ['trip', 'Goa']));
      app.deleteTag(trip, moveTo: 'Goa');
      expect(app.transactions.single.labels, ['Goa']);
      app.deleteTag(const RecordTag(kind: TagKind.label, name: 'Goa'));
      expect(app.transactions.single.labels, isEmpty);
    });
  });

  test('suggestions offer unused labels last and leave out hidden ones', () {
    app
      ..addTransaction(_spent('a', 'Rent', labels: ['Goa', 'Old']))
      ..saveTag(const RecordTag(kind: TagKind.label, name: 'New'))
      ..setTagHidden(const RecordTag(kind: TagKind.label, name: 'Old'), true);
    expect(labelSuggestions(app.transactions, tags: app.tags), ['Goa', 'New']);
  });

  test('a saved book keeps them and an unknown row is skipped', () {
    app.saveTag(_petrol);
    final json = jsonDecode(encodeBook(app)) as Map<String, dynamic>;
    (json['tags'] as List).addAll([
      {'kind': 'later', 'name': 'x'},
      7,
    ]);
    final back = decodeBook(jsonEncode(json), 'Fixture');
    expect(back.tags.all.single.toJson(), _petrol.toJson());
    back.dispose();
  });

  test('two devices keep both of their categories', () {
    BookJson book(List<RecordTag> tags) => {
      'tags': [for (final t in tags) t.toJson()],
    };
    const gym = RecordTag(kind: TagKind.expense, name: 'Badminton');
    List<Object?> names(BookJson b) => [
      for (final t in b['tags'] as List) (t as Map)['name'],
    ];
    final merged = mergeBooks(
      base: book([]),
      mine: book([_petrol]),
      theirs: book([gym]),
    );
    expect(names(merged.book), unorderedEquals(['Petrol', 'Badminton']));
    expect(merged.clashed, isFalse);
    // Deleting on one device deletes on the other.
    final deleted = mergeBooks(
      base: book([_petrol, gym]),
      mine: book([gym]),
      theirs: book([_petrol, gym]),
    );
    expect(names(deleted.book), ['Badminton']);
  });

  test('every colour is readable as an icon and on a chip', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    addTearDown(() => K.light = false);
    for (final light in [true, false]) {
      K.light = light;
      for (final c in tagColors.values) {
        expect(contrast(c.tone.bg, c.tone.fg), greaterThan(4.5));
        expect(contrast(c.base, const Color(0xff2b2b2b)), greaterThan(4.5));
      }
    }
  });

  Future<void> show(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(400, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(Brightness.light), home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('adding a category with an icon and colour', (tester) async {
    await show(tester, const TagSettingsScreen());
    await tester.tap(find.byTooltip('Add category'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Groceries');
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    expect(find.text('You already have this category'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Badminton');
    await tester.tap(find.bySemanticsLabel('Teal'));
    await tester.ensureVisible(find.text('Fun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fun'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cricket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();

    expect(find.text('Your categories'), findsOneWidget);
    expect(find.text('Badminton'), findsOneWidget);
    expect(categoryIcon('badminton'), Icons.sports_cricket_outlined);
    expect(categoryTone('Badminton').fg, tagColors['teal']!.tone.fg);
  });

  testWidgets('deleting a used category moves its records first', (
    tester,
  ) async {
    app
      ..saveTag(_petrol)
      ..addTransaction(_spent('a', 'Petrol'));
    await show(tester, const TagSettingsScreen());
    await tester.tap(find.text('Petrol'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete category'));
    await tester.pumpAndSettle();
    expect(find.text('Move 1 record to'), findsOneWidget);
    await tester.tap(find.text('Fuel'));
    await tester.pumpAndSettle();
    expect(find.textContaining('will move to Fuel'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(categoryOf('a'), 'Fuel');
    expect(find.text('Petrol'), findsNothing);
  });

  testWidgets('hiding and showing a ready-made category', (tester) async {
    await show(tester, const TagSettingsScreen());
    await tester.tap(find.text('Pets'));
    await tester.pumpAndSettle();
    expect(find.text('Delete category'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('Hidden from pickers'), findsOneWidget);
    expect(app.tags.hidesCategory('Pets'), isTrue);
    await tester.tap(find.text('Show'));
    await tester.pumpAndSettle();
    expect(find.text('Hidden from pickers'), findsNothing);
  });

  testWidgets('the picker offers own categories and opens their settings', (
    tester,
  ) async {
    app
      ..saveTag(_petrol)
      ..setTagHidden(
        const RecordTag(kind: TagKind.expense, name: 'Rent'),
        true,
      );
    String? picked;
    await show(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await pickCategory(
              context,
              kind: TransactionKind.expense,
              history: app.transactions,
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Rent'), findsNothing);
    await tester.tap(find.text('Petrol'));
    await tester.pumpAndSettle();
    expect(picked, 'Petrol');

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Badminton');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Icon and colour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    expect(picked, 'Badminton');
    expect(app.tags.category('Badminton'), isNotNull);

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    expect(find.byType(TagSettingsScreen), findsOneWidget);
  });

  testWidgets('a label chip shows the chosen icon and colour', (tester) async {
    app.saveTag(
      const RecordTag(
        kind: TagKind.label,
        name: 'Goa',
        icon: 'beach',
        color: 'sky',
      ),
    );
    await show(tester, const Scaffold(body: RecordLabelChip('Goa')));
    expect(find.byIcon(Icons.beach_access_outlined), findsOneWidget);
    expect(recordLabelColor('goa'), tagColors['sky']!.base);
  });

  testWidgets('both screens fit a small phone with large text', (tester) async {
    app.saveTag(_petrol.copyWith(name: 'A long category name for bike fuel'));
    await show(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2),
        ),
        child: const TagSettingsScreen(),
      ),
    );
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
