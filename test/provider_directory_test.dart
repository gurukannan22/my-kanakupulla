import 'dart:io';

import 'package:finance_app/application/provider_directory.dart';
import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/bank_logo_sources.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/finance_providers.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/bank_fields.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_logo_test.dart' show MemoryStore;

const migration = 'supabase/migrations/20261216120000_provider_directory.sql';

class FakeDirectory implements ProviderDirectory {
  FakeDirectory(this.rows, {this.signedIn = true});
  final List<SharedProvider> rows;
  final bool signedIn;
  final sent = <SharedProvider>[];

  @override
  bool get canSuggest => signedIn;

  @override
  Future<List<SharedProvider>> load() async => [...rows, ...sent];

  @override
  Future<void> suggest(SharedProvider provider) async => sent.add(provider);
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Widget host(BankDetailsDraft draft, String product, ProviderDirectory? dir) =>
    ProviderScope(
      overrides: [
        bankLogoSourceProvider.overrideWithValue(
          BankLogoCache.test(MemoryStore(), (_) async => null),
        ),
        providerDirectoryProvider.overrideWithValue(dir),
      ],
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => BankFields(
                draft: draft,
                bankOnly: true,
                product: product,
                onChanged: () => setState(() {}),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  test('websites become bare domains', () {
    expect(websiteDomain('https://www.Example.in/loans?x=1'), 'example.in');
    expect(websiteDomain('lender.co.in'), 'lender.co.in');
    expect(websiteDomain('not a site'), isNull);
    expect(websiteDomain('localhost'), isNull);
  });

  test('suggestions need a name, https logos and a card issuer', () {
    String? check(
      String name, {
      ProviderKind kind = ProviderKind.lender,
      String logo = '',
      String site = '',
      String parent = '',
    }) => checkProviderSuggestion(
      kind: kind,
      name: name,
      logoUrl: logo,
      website: site,
      parent: parent,
    );
    expect(check(' A '), isNotNull);
    expect(check('Kanaka Finance'), isNull);
    expect(check('Kanaka Finance', logo: 'http://x.in/a.png'), isNotNull);
    expect(check('Kanaka Finance', logo: 'https://x.in/a.png'), isNull);
    expect(check('Kanaka Finance', site: 'nope'), isNotNull);
    expect(check('Gold Card', kind: ProviderKind.card), isNotNull);
    expect(
      check('Gold Card', kind: ProviderKind.card, parent: 'HDFC Bank'),
      isNull,
    );
  });

  test('shared lists skip names already built in and other kinds', () {
    final shared = newSharedProviders(
      const [
        SharedProvider(kind: ProviderKind.lender, name: 'Muthoot Finance'),
        SharedProvider(kind: ProviderKind.lender, name: 'Kanaka Finance'),
        SharedProvider(kind: ProviderKind.lender, name: 'kanaka  finance'),
        SharedProvider(kind: ProviderKind.digitalGold, name: 'Gold Box'),
      ],
      {ProviderKind.lender},
      {...loanLenders},
    );
    expect([for (final p in shared) p.name], ['Kanaka Finance']);
  });

  test('shared logos use the given https link, else the site icon', () {
    rememberSharedProviderLogo(
      const SharedProvider(
        kind: ProviderKind.lender,
        name: 'Kanaka Finance',
        website: 'kanaka.example',
      ),
    );
    expect(
      BankLogoCache.urlFor(providerKey('Kanaka Finance')),
      siteIconUrl('kanaka.example'),
    );
  });

  test('the table only lets people add pending rows', () {
    final sql = File(migration).readAsStringSync();
    expect(sql, contains('enable row level security'));
    expect(sql, contains("status = 'approved'"));
    expect(sql, contains('submitted_by = (select auth.uid())'));
    expect(sql, contains("and status = 'pending'"));
    expect(sql, contains("logo_url like 'https://%'"));
    expect(sql, isNot(contains('for update')));
    expect(sql, isNot(contains('for delete')));
    expect(sql, isNot(contains('user_metadata')));
    expect(
      RegExp(r'grant insert \(([^)]*)\)').firstMatch(sql)!.group(1),
      isNot(contains('status')),
    );
  });

  testWidgets('lender list filters by category and shows shared lenders', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final directory = FakeDirectory(const [
      SharedProvider(
        kind: ProviderKind.lender,
        name: 'Kanaka Credit',
        category: 'Digital lenders',
      ),
      SharedProvider(
        kind: ProviderKind.lender,
        name: 'Village Fund',
        pending: true,
      ),
    ]);
    await tester.pumpWidget(host(BankDetailsDraft(), 'loan', directory));
    await tap(tester, find.byKey(const ValueKey('bank-picker')));

    final chips = find.byKey(const ValueKey('provider-sections'));
    expect(find.descendant(of: chips, matching: find.text('Banks')), findsOne);
    Future<void> selectChip(String label) async {
      final chip = find.descendant(of: chips, matching: find.text(label));
      await tester.scrollUntilVisible(
        chip,
        120,
        scrollable: find.descendant(
          of: chips,
          matching: find.byType(Scrollable),
        ),
      );
      await tap(tester, chip);
    }

    await selectChip('Digital lenders');
    expect(find.text('HDFC Bank'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'kanaka');
    await tester.pumpAndSettle();
    expect(find.text('Kanaka Credit'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    await selectChip('Added by people');
    expect(find.text('Village Fund'), findsOneWidget);
    expect(find.text('Waiting for review · only you see it'), findsOneWidget);
    expect(find.text('Kanaka Credit'), findsNothing);
  });

  testWidgets('a typed lender can be added for everyone', (tester) async {
    kUseGoogleFonts = false;
    final directory = FakeDirectory(const []);
    final draft = BankDetailsDraft();
    await tester.pumpWidget(host(draft, 'loan', directory));
    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    await tester.enterText(find.byType(TextField).first, 'Kanaka Finance');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Other lender'));
    expect(draft.bankName, 'Kanaka Finance');

    await tap(tester, find.byKey(const ValueKey('suggest-provider')));
    expect(find.text('Add a lender for everyone'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('suggest-logo')),
      'http://kanaka.example/logo.png',
    );
    await tap(tester, find.byKey(const ValueKey('suggest-send')));
    expect(find.text('Logo link must start with https://'), findsOneWidget);
    expect(directory.sent, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('suggest-logo')), '');
    await tester.enterText(
      find.byKey(const ValueKey('suggest-website')),
      'https://www.kanaka.example/',
    );
    await tap(tester, find.byKey(const ValueKey('suggest-send')));
    expect(directory.sent.single.name, 'Kanaka Finance');
    expect(directory.sent.single.kind, ProviderKind.lender);
    expect(find.text('Sent for review. Only you see it now.'), findsOneWidget);
  });

  testWidgets('signed out, nothing is offered for sharing', (tester) async {
    kUseGoogleFonts = false;
    final draft = BankDetailsDraft(const BankDetails(bankName: 'Own Bank'));
    await tester.pumpWidget(
      host(draft, 'bank', FakeDirectory(const [], signedIn: false)),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('custom-bank-name')), findsOneWidget);
    expect(find.byKey(const ValueKey('suggest-provider')), findsNothing);
  });
}
