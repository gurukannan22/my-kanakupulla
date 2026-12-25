import 'dart:convert';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/list_pdf.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_pdf_model.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/lists.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/home/spending_card.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Split;
import 'package:flutter_test/flutter_test.dart';

AppController _book() {
  final repo = InMemoryLedger()
    ..addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'HDFC Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
        openingPaise: 1000000,
      ),
    )
    ..addAccount(
      const LedgerAccount(
        id: 'expense',
        name: 'Expense',
        kind: AccountKind.expense,
        ownerId: 'me',
      ),
    )
    ..addAccount(
      const LedgerAccount(
        id: 'income',
        name: 'Income',
        kind: AccountKind.income,
        ownerId: 'me',
      ),
    );
  return AppController(repo: repo, profileName: 'Leo', local: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => kUseGoogleFonts = false);
  tearDownAll(() => kUseGoogleFonts = true);

  group('Repayment type & exact mySharePaise totals', () {
    test('Repayment adds 0 to summarize, budgets, and reports while updating balances & netWorth', () {
      final app = _book();
      addTearDown(app.dispose);
      final day = DateTime(2026, 12, 10);

      app.addTransaction(
        LedgerTransaction(
          id: 'inc-1',
          workspaceId: 'me',
          title: 'Salary',
          date: day,
          kind: TransactionKind.income,
          category: 'Salary',
          accountLabel: 'HDFC Bank',
          status: RecordStatus.verified,
          postings: const [Posting('bank', 500000), Posting('income', -500000)],
        ),
      );
      app.addTransaction(
        LedgerTransaction(
          id: 'rep-1',
          workspaceId: 'me',
          title: 'Repaid by Arun',
          date: day,
          kind: TransactionKind.repayment,
          category: 'Repayment',
          accountLabel: 'HDFC Bank',
          status: RecordStatus.verified,
          postings: const [Posting('bank', 200000), Posting('equity', -200000)],
        ),
      );
      // Personal expense of ₹4,000 where Leo's exact share is ₹1,234.56 (123456 paise).
      final sharedExp = LedgerTransaction(
        id: 'exp-split',
        workspaceId: 'me',
        title: 'Group dinner',
        date: day,
        kind: TransactionKind.expense,
        category: 'Dining out',
        accountLabel: 'HDFC Bank',
        status: RecordStatus.verified,
        split: const Split(
          paidByMe: true,
          myShareBps: 3086,
          mySharePaise: 123456,
        ),
        postings: const [Posting('bank', -400000), Posting('expense', 400000)],
      );
      app.addTransaction(sharedExp);

      final summary = summarize(app.transactions, day);
      expect(summary.incomePaise, 500000); // Repayment excluded!
      expect(
        summary.expensePaise,
        123456,
      ); // Exact mySharePaise, not 400000 or bps!

      final bank = app.accounts.firstWhere((a) => a.id == 'bank');
      // 10,000 + 5,000 + 2,000 - 4,000 = 13,000 (1,300,000 paise)
      expect(accountBalance(bank, app.transactions), 1300000);
      expect(netWorth(app.ledger.accountsFor('me'), app.transactions), 1300000);

      const budget = Budget(
        id: 'b-food',
        workspaceId: 'me',
        title: 'Dining',
        limitPaise: 200000,
        category: 'Dining out',
      );
      expect(budgetSpent(budget, app.transactions, day), 123456);

      // Refund of ₹1,000 on the ₹4,000 split scales proportionally against mySharePaise (123456/4 = 30864).
      app.refund(sharedExp, 100000);
      expect(summarize(app.transactions, day).expensePaise, 123456 - 30864);
    });

    testWidgets(
      'SpendingCard and ReportsScreen count exact share and exclude Repayment',
      (tester) async {
        final app = _book();
        addTearDown(app.dispose);
        final day = DateTime.now();

        app.addTransaction(
          LedgerTransaction(
            id: 'rep-ui',
            workspaceId: 'me',
            title: 'Repaid by Maya',
            date: day,
            kind: TransactionKind.repayment,
            category: 'Repayment',
            accountLabel: 'HDFC Bank',
            status: RecordStatus.verified,
            postings: const [
              Posting('bank', 300000),
              Posting('equity', -300000),
            ],
          ),
        );
        app.addTransaction(
          LedgerTransaction(
            id: 'exp-ui',
            workspaceId: 'me',
            title: 'Cab',
            date: day,
            kind: TransactionKind.expense,
            category: 'Travel',
            accountLabel: 'HDFC Bank',
            status: RecordStatus.verified,
            split: const Split(paidByMe: true, mySharePaise: 15000),
            postings: const [
              Posting('bank', -45000),
              Posting('expense', 45000),
            ],
          ),
        );

        await tester.pumpWidget(
          BookScope(
            controller: app,
            child: MaterialApp(
              theme: buildTheme(),
              home: const Scaffold(
                body: Column(
                  children: [
                    SpendingCard(),
                    Expanded(child: ReportsScreen()),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('₹150'), findsWidgets);
        expect(find.text('₹3,000'), findsNothing);
      },
    );
  });

  group('Debts Migration 3, Import & KANA-19 capture suggestions', () {
    test('DebtWorkflow uses Repayment for lent, Transfer for borrowed, and Migration 3 is idempotent', () {
      final app = _book();
      addTearDown(app.dispose);
      final day = DateTime(2026, 12, 5);

      final lent = Debt(
        id: 'd-lent',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Arun',
        amountPaise: 100000,
        date: day,
      );
      final borrowed = Debt(
        id: 'd-bor',
        workspaceId: 'me',
        kind: DebtKind.borrowed,
        person: 'Bank Friend',
        amountPaise: 50000,
        date: day,
      );
      app.addDebt(lent);
      app.addDebt(borrowed);

      app.repayDebt(lent, 40000, accountId: 'bank');
      app.repayDebt(borrowed, 20000, accountId: 'bank');

      final lentTx = app.transactions.firstWhere(
        (t) => t.settlesDebtId == 'd-lent',
      );
      expect(lentTx.kind, TransactionKind.repayment);
      final borTx = app.transactions.firstWhere(
        (t) => t.id.startsWith('debt-repay-d-bor-'),
      );
      expect(borTx.kind, TransactionKind.transfer);

      // Legacy migration fixtures:
      // 1) deterministic lent transfer -> auto-converted to Repayment
      // 2) ambiguous legacy debt-repay-<ts> -> flagged needsReview
      // 3) matching unlinked Income -> flagged needsReview
      // 4) borrowed transfer -> untouched
      app.debtRepaymentsMigratedV1 = false;
      final legApp = _book();
      addTearDown(legApp.dispose);
      legApp.addDebt(lent);
      legApp.addDebt(borrowed);
      legApp.addTransaction(
        LedgerTransaction(
          id: 'debt-repay-d-lent-123456',
          workspaceId: 'me',
          title: 'Repaid by Arun',
          date: day,
          kind: TransactionKind.transfer,
          category: 'Debt repayment',
          accountLabel: 'HDFC Bank',
          status: RecordStatus.verified,
          postings: const [Posting('bank', 25000), Posting('equity', -25000)],
        ),
      );
      legApp.addTransaction(
        LedgerTransaction(
          id: 'debt-repay-999999',
          workspaceId: 'me',
          title: 'Old repayment',
          date: day,
          kind: TransactionKind.transfer,
          category: 'Debt repayment',
          accountLabel: 'HDFC Bank',
          status: RecordStatus.verified,
          postings: const [Posting('bank', 10000), Posting('equity', -10000)],
        ),
      );
      legApp.addTransaction(
        LedgerTransaction(
          id: 'inc-arun',
          workspaceId: 'me',
          title: 'UPI from Arun',
          date: day,
          kind: TransactionKind.income,
          category: 'Income',
          accountLabel: 'HDFC Bank',
          status: RecordStatus.verified,
          postings: const [Posting('bank', 15000), Posting('income', -15000)],
        ),
      );

      expect(legApp.migrateLegacyDebtRepayments(), isTrue);
      // Second run is a no-op (idempotent).
      expect(legApp.migrateLegacyDebtRepayments(), isFalse);

      final converted = legApp.transactions.firstWhere(
        (t) => t.id == 'debt-repay-d-lent-123456',
      );
      expect(converted.kind, TransactionKind.repayment);
      expect(converted.settlesDebtId, 'd-lent');

      final ambiguous = legApp.transactions.firstWhere(
        (t) => t.id == 'debt-repay-999999',
      );
      expect(ambiguous.status, RecordStatus.needsReview);

      final flaggedInc = legApp.transactions.firstWhere(
        (t) => t.id == 'inc-arun',
      );
      expect(flaggedInc.status, RecordStatus.needsReview);
      expect(legApp.debtRepaymentMigrationNotice?.converted, 1);
      expect(legApp.debtRepaymentMigrationNotice?.needsReview, 2);

      // Resolving flagged income as Repayment updates kind & debt progress.
      expect(
        legApp.resolveTransactionAsDebtRepayment(flaggedInc, lent),
        isTrue,
      );
      final resolved = legApp.transactions.firstWhere(
        (t) => t.id == 'inc-arun',
      );
      expect(resolved.kind, TransactionKind.repayment);
      expect(resolved.settlesDebtId, 'd-lent');
      expect(
        legApp.debts.firstWhere((d) => d.id == 'd-lent').repaidPaise,
        15000,
      );
    });

    test('statement import and KANA-19 capture suggest Repayment for open Split/Debt inflows', () {
      final app = _book();
      addTearDown(app.dispose);
      final day = DateTime(2026, 12, 12);

      final list = app.createSplitList(
        name: 'Goa',
        myName: 'Leo',
        initialMembers: const [(name: 'Divya', upiId: null)],
      );
      final members = app.membersForList(list.id);
      final me = members.firstWhere((m) => m.isMe);
      final divya = members.firstWhere((m) => !m.isMe);
      app.addSplitEntry(
        listId: list.id,
        title: 'Hotel',
        date: day,
        payerMemberId: me.id,
        originalMinor: 100000,
        participants: members,
      );

      // KANA-19 inflow capture matching Divya's owed ₹500 suggests Repayment!
      app.ingestCapturedMessages([
        (
          key: 'k1',
          source: CaptureSource.sms,
          sender: 'HDFCBK',
          text: 'Rs.500.00 credited to HDFC Bank a/c XX1234 from Divya UPI Ref 123456789012',
          receivedAt: day,
          possibleDuplicate: false,
        ),
      ]);
      final captureId = app.captureQueue.captures.single.id;
      final draft = app.captureDraft(captureId);
      expect(draft?.kind, TransactionKind.repayment);
      expect(draft?.category, 'Repayment');

      // Statement import matches Split payment as Repayment without duplicate income.
      final bank = app.accounts.firstWhere((a) => a.id == 'bank');
      final line = StatementLine('stmt-1', day, 'UPI/DIVYA', 50000);
      expect(
        app.addStatementLineAsSplitRepayment(
          line,
          bank,
          'csv',
          list: list,
          fromMember: divya,
          toMe: me,
        ),
        isTrue,
      );
      expect(app.splitSummary(list.id)!.isSettled, isTrue);
      expect(summarize(app.transactions, day).incomePaise, 0);

      // ledgerCsv exports Repayment kind cleanly.
      expect(ledgerCsv(app.transactions), contains('repayment'));
    });
  });

  group('Branded A4 PDF Export & Tamil Script', () {
    test('builds valid PDF bytes with Tamil names, UPI deep links, and zero web links', () async {
      final now = DateTime(2026, 12, 16, 10, 0);
      final list = AppList(
        id: 'pdf-1',
        workspaceId: 'me',
        name: 'பொங்கல் பயணம் · Pongal Trip',
        type: ListType.split,
        visibility: ListVisibility.private,
        createdAt: now,
        updatedAt: now,
      );
      final me = ListMember(
        id: 'm1',
        listId: list.id,
        name: 'லியோ (Leo)',
        upiId: 'leo@okicici',
        isMe: true,
        joinedAt: now,
        sortOrder: 0,
      );
      final friend = ListMember(
        id: 'm2',
        listId: list.id,
        name: 'அருண் (Arun)',
        joinedAt: now,
        sortOrder: 1,
      );
      final entry = ListEntry(
        id: 'e1',
        listId: list.id,
        title: 'மதுரை உணவு · Dinner',
        date: now,
        category: 'Dining out',
        payerMemberId: me.id,
        originalMinor: 100000,
        amountPaise: 100000,
        updatedAt: now,
      );
      final shares = computeEntryShares(
        entryId: entry.id,
        totalPaise: 100000,
        mode: SplitMode.equal,
        participants: [me, friend],
        payerMemberId: me.id,
      );

      final report = buildSplitListPdfReport(
        list: list,
        members: [me, friend],
        entries: [entry],
        entryItems: const [],
        shares: shares,
        payments: const [],
        generatedAt: now,
      );

      expect(report.isFinal, isFalse);
      expect(report.statusLabel, 'Not final');
      expect(report.transfers.single.upiUri, startsWith('upi://pay?'));
      expect(report.transfers.single.upiUri, contains('leo%40okicici'));
      expect(
        buildSplitPdfFileName('Trekking to Kumaraparvadha', date: now),
        'kanakupulla-trekking-to-kumaraparvadha-2026-12-16.pdf',
      );
      expect(
        buildSplitPdfFileName('தமிழ் மட்டும்', date: now),
        'kanakupulla-split-list-2026-12-16.pdf',
      );
      final textSummary = buildSplitSummaryText(report);
      expect(textSummary, contains('UPI: leo@okicici'));
      expect(textSummary, contains('Shared from Kanakupulla'));

      final bytes = await buildSplitListPdfBytes(report);
      expect(bytes.length, greaterThan(2000));
      final header = ascii.decode(bytes.take(5).toList(), allowInvalid: true);
      expect(header, startsWith('%PDF-'));

      // Verify every /URI link annotation is a upi:// deep link and zero web links exist.
      final rawLatin1 = latin1.decode(bytes);
      final uris = [
        for (final m in RegExp(r'/URI\s*\(([^)]+)\)').allMatches(rawLatin1))
          m.group(1)!,
      ];
      expect(uris, isNotEmpty);
      expect(uris.every((u) => u.startsWith('upi://pay?')), isTrue);
      expect(
        uris.any((u) => u.startsWith('http://') || u.startsWith('https://')),
        isFalse,
      );

      // Verify locked final status, item breakdown formatting, payments section,
      // and unassigned payer warning.
      final lockedReport = buildSplitListPdfReport(
        list: list.copyWith(lockedAt: now),
        members: [me, friend],
        entries: [
          entry,
          ListEntry(
            id: 'e2',
            listId: list.id,
            title: 'Pending payer',
            date: now,
            payerMemberId: null,
            originalMinor: 10000,
            amountPaise: 10000,
            updatedAt: now,
          ),
        ],
        entryItems: [
          ListEntryItem(
            id: 'i1',
            entryId: entry.id,
            name: 'Pad Thai',
            amountPaise: 50000,
            participantMemberIds: [me.id, friend.id],
          ),
        ],
        shares: shares,
        payments: [
          ListPayment(
            id: 'p1',
            listId: list.id,
            fromMemberId: friend.id,
            toMemberId: me.id,
            amountPaise: 25000,
            date: now,
            note: 'UPI advance',
            updatedAt: now,
          ),
        ],
        generatedAt: now,
      );
      expect(lockedReport.isFinal, isTrue);
      expect(lockedReport.statusLabel, 'Locked · Final');
      expect(lockedReport.unassignedPayerCount, 1);
      expect(
        lockedReport.entries.first.itemDetails.first,
        contains('Pad Thai · ₹500'),
      );
      expect(lockedReport.payments, hasLength(1));
      final lockedBytes = await buildSplitListPdfBytes(lockedReport);
      expect(lockedBytes.length, greaterThan(2000));
    });
  });
}
