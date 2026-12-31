import 'dart:convert';

import '../application/app_controller.dart';
import '../domain/account_credit.dart';
import '../domain/bank_details.dart';
import '../domain/budget.dart';
import '../domain/debt.dart';
import '../domain/ledger.dart';
import '../domain/list_split_engine.dart';
import '../domain/lists.dart';
import '../domain/money.dart';
import '../domain/payment_capture.dart';
import '../domain/payment_capture_rules.dart';
import '../domain/planner.dart';
import '../domain/record_tags.dart';
import '../domain/spent_for.dart';
import 'in_memory_ledger.dart';

Map<String, dynamic> encodeEntry(LedgerTransaction t) => {
  'id': t.id,
  'title': t.title,
  'date': t.date.toIso8601String(),
  'kind': t.kind.name,
  'refund': t.refundOf,
  'labels': t.labels,
  if (t.split case final s?)
    'split': {
      'paidByMe': s.paidByMe,
      'myShareBps': s.myShareBps,
      if (s.mySharePaise != null) 'mySharePaise': s.mySharePaise,
    },
  if (t.settlesListPaymentId != null)
    'settlesListPaymentId': t.settlesListPaymentId,
  if (t.settlesDebtId != null) 'settlesDebtId': t.settlesDebtId,
  if (t.linkedListId != null) 'linkedListId': t.linkedListId,
  if (t.linkedListEntryId != null) 'linkedListEntryId': t.linkedListEntryId,
  if (t.spentFor != null) 'spentFor': t.spentFor,
  if (t.payee != null) 'payee': t.payee,
  if (t.offRecords) 'offRecords': true,
  if (t.foreignAmount case final amount?) ...{
    'foreignCurrency': amount.currency.code,
    'foreignMinor': amount.minorUnits,
  },
  'category': t.category,
  'account': t.accountLabel,
  'status': t.status.name,
  'postings': [
    for (final p in t.postings) [p.accountId, p.amountPaise],
  ],
};

String encodeBook(AppController app) {
  final meLists = app.listsFor('me');
  final meListIds = {for (final l in meLists) l.id};
  final meEntries = [
    for (final e in app.allListEntries)
      if (meListIds.contains(e.listId)) e,
  ];
  final meEntryIds = {for (final e in meEntries) e.id};
  return jsonEncode({
    'version': 1,
    'audit': app.history.where((e) => e['workspace'] == 'me').toList(),
    'visible': app.showBalance,
    'theme': app.appearance,
    'matched': app.matchedImports,
    'lock': app.lockEnabled,
    'hidden': app.hiddenSections.toList(),
    'home_order': app.homeOrder,
    'tags': [for (final t in app.tags.all) t.toJson()],
    if (app.spentForChoices.isNotEmpty) 'spentForChoices': app.spentForChoices,
    if (app.debtRepaymentsMigratedV1) 'debtRepaymentsMigratedV1': true,
    if (app.debtRepaymentMigrationNotice case final n?)
      'debtMigrationNotice': {
        'converted': n.converted,
        'needsReview': n.needsReview,
        'dismissed': n.dismissed,
      },
    'accounts': [
      for (final a in app.ledger.accountsFor('me'))
        {
          'id': a.id,
          'name': a.name,
          'kind': a.kind.name,
          'opening': a.openingPaise,
          'icon': a.icon,
          if (a.archived) 'archived': true,
          if (a.colorValue != null) 'color': a.colorValue,
          if (a.cardDetails != null) 'cardDetails': a.cardDetails!.toJson(),
          if (a.bankDetails != null) 'bankDetails': a.bankDetails!.toJson(),
        },
    ],
    'entries': app.ledger.transactionsFor('me').map(encodeEntry).toList(),
    'goals': [
      for (final g in app.ledger.goalsFor('me'))
        {
          'id': g.id,
          'title': g.title,
          'saved': g.savedPaise,
          'target': g.targetPaise,
          'targetDate': g.targetDate?.toIso8601String(),
          'paused': g.paused,
          'reachedDate': g.reachedDate?.toIso8601String(),
          'detail': g.detail,
          'icon': g.icon,
        },
    ],
    'budgets': [
      for (final b in app.budgetsFor('me'))
        {
          'id': b.id,
          'title': b.title,
          'limit': b.limitPaise,
          'period': b.periodMonths,
          'category': b.category,
          if (b.oneTime) 'start': budgetDay(b.startDate!),
          if (b.oneTime) 'end': budgetDay(b.endDate!),
          if (!b.everyone) 'everyone': false,
        },
    ],
    'items': app.itemsFor('me').map((i) => i.toJson()).toList(),
    'debts': app.debtsFor('me').map((d) => d.toJson()).toList(),
    'lists': meLists.map((l) => l.toJson()).toList(),
    'listItems': [
      for (final l in meLists)
        for (final item in app.itemsForList(l.id)) item.toJson(),
    ],
    'listMembers': [
      for (final m in app.allListMembers)
        if (meListIds.contains(m.listId)) m.toJson(),
    ],
    'listEntries': [for (final e in meEntries) e.toJson()],
    'listEntryItems': [
      for (final ei in app.allListEntryItems)
        if (meEntryIds.contains(ei.entryId)) ei.toJson(),
    ],
    'listEntryShares': [
      for (final es in app.allListEntryShares)
        if (meEntryIds.contains(es.entryId)) es.toJson(),
    ],
    'listPayments': [
      for (final p in app.allListPayments)
        if (meListIds.contains(p.listId)) p.toJson(),
    ],
    'goldLoans': app.personalGoldLoanData,
    'savingsPlanning': app.savingsPlanning,
    'captures': [for (final c in app.captureQueue.captures) c.toJson()],
    'captureApps': app.captureQueue.appLinkedAccounts,
    'payeeRules': [for (final r in app.payeeRules.values) r.toJson()],
  });
}

Split? _decodeSplit(Object? raw) {
  if (raw is! Map) return null;
  final paidByMe = raw['paidByMe'] == true;
  final bps = (raw['myShareBps'] as num?)?.toInt() ?? 5000;
  final paise = (raw['mySharePaise'] as num?)?.toInt();
  return Split(
    paidByMe: paidByMe,
    myShareBps: bps.clamp(0, 10000),
    mySharePaise: paise != null && paise >= 0 ? paise : null,
  );
}

({int converted, int needsReview, bool dismissed})? _decodeDebtNotice(
  Object? raw,
) {
  if (raw is! Map) return null;
  final converted = (raw['converted'] as num?)?.toInt() ?? 0;
  final needsReview = (raw['needsReview'] as num?)?.toInt() ?? 0;
  final dismissed = raw['dismissed'] == true;
  if (converted == 0 && needsReview == 0) return null;
  return (converted: converted, needsReview: needsReview, dismissed: dismissed);
}

AppController decodeBook(String? raw, String name) {
  final repo = InMemoryLedger();
  final app = AppController(repo: repo, profileName: name, local: true);
  if (raw == null) {
    repo.addAccount(
      const LedgerAccount(
        id: 'cash',
        name: 'Cash',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'cash',
      ),
    );
    return app;
  }
  final j = jsonDecode(raw);
  if (j['version'] != 1) {
    throw const FormatException('Unsupported book version');
  }
  app.history.addAll(List<Map<String, dynamic>>.from(j['audit'] ?? []));
  app.matchedImports.addAll(Map<String, String>.from(j['matched'] ?? {}));
  app.showBalance = j['visible'];
  app.appearance = AppController.normalizeAppearance(j['theme']);
  app.lockEnabled = j['lock'] ?? false;
  app.hiddenSections = Set<String>.from(j['hidden'] ?? []);
  app.homeOrder = List<String>.unmodifiable(j['home_order'] ?? const []);
  app.tags = RecordTags([
    for (final t in (j['tags'] as List? ?? const [])) ?RecordTag.fromJson(t),
  ]);
  app.loadSpentForChoices([
    for (final c in (j['spentForChoices'] as List? ?? const []))
      if (c is String) c,
  ]);
  app.debtRepaymentsMigratedV1 = j['debtRepaymentsMigratedV1'] == true;
  app.debtRepaymentMigrationNotice = _decodeDebtNotice(
    j['debtMigrationNotice'],
  );
  for (final a in j['accounts']) {
    repo.addAccount(
      LedgerAccount(
        id: a['id'],
        name: a['name'],
        kind: AccountKind.values.byName(a['kind']),
        ownerId: 'me',
        openingPaise: a['opening'],
        icon: a['icon'],
        colorValue: (a['color'] as num?)?.toInt(),
        cardDetails: CardDetails.fromJson(a['cardDetails']),
        bankDetails: BankDetails.fromJson(a['bankDetails']),
        archived: a['archived'] == true,
      ),
    );
  }
  for (final t in j['entries']) {
    repo.addTransaction(
      LedgerTransaction(
        id: t['id'],
        workspaceId: 'me',
        title: t['title'],
        date: DateTime.parse(t['date']),
        kind: TransactionKind.values.byName(t['kind']),
        refundOf: t['refund'],
        split: _decodeSplit(t['split']),
        settlesListPaymentId: t['settlesListPaymentId'] as String?,
        settlesDebtId: t['settlesDebtId'] as String?,
        linkedListId: t['linkedListId'] as String?,
        linkedListEntryId: t['linkedListEntryId'] as String?,
        spentFor: normalizeSpentFor(t['spentFor'] as String?),
        payee: t['payee'] as String?,
        offRecords: t['offRecords'] == true,
        foreignAmount: ForeignAmount.restore(
          t['foreignCurrency'],
          t['foreignMinor'],
        ),
        labels: List<String>.from(t['labels'] ?? []),
        category: t['category'],
        accountLabel: t['account'],
        status: RecordStatus.values.byName(t['status']),
        postings: [for (final p in t['postings']) Posting(p[0], p[1])],
      ),
    );
  }
  for (final g in j['goals']) {
    repo.addGoal(
      Goal(
        id: g['id'],
        workspaceId: 'me',
        title: g['title'],
        savedPaise: g['saved'],
        targetPaise: g['target'],
        paused: g['paused'] == true,
        reachedDate: DateTime.tryParse((g['reachedDate'] ?? '') as String),
        targetDate: DateTime.tryParse(g['targetDate'] ?? ''),
        detail: g['detail'],
        icon: g['icon'],
      ),
    );
  }
  for (final b in j['budgets']) {
    if (b['limit'] is! int ||
        b['limit'] <= 0 ||
        ![1, 3, 12].contains(b['period'] ?? 1)) {
      throw const FormatException('Invalid budget');
    }
    final (start, end) = parseBudgetRange(b['start'], b['end']);
    app.saveBudget(
      Budget(
        id: b['id'],
        workspaceId: 'me',
        title: b['title'],
        limitPaise: b['limit'],
        periodMonths: b['period'] ?? 1,
        category: b['category'],
        startDate: start,
        endDate: end,
        everyone: b['everyone'] != false,
      ),
    );
  }
  for (final i in j['items']) {
    final item = PlannerItem.fromJson(i);
    if (item.workspace != 'me' ||
        item.amount < 0 ||
        item.basis < 0 ||
        ![0, 1, 3, 12].contains(item.interval) ||
        (item.type == PlanType.bill && item.date == null)) {
      throw const FormatException('Invalid private book');
    }
    app.restorePlanItem(item);
  }
  for (final d in (j['debts'] as List? ?? const [])) {
    if (d is Map<String, dynamic>) {
      final debt = Debt.fromJson(d);
      if (debt.amountPaise > 0 && debt.workspaceId == 'me') {
        app.addDebt(debt);
      }
    }
  }
  app.loadSavingsPlanning(j['savingsPlanning']);
  app.loadGoldLoans(j['goldLoans']);
  app.loadCaptures(
    captures: [
      for (final c in (j['captures'] as List? ?? const []))
        ?PaymentCapture.fromJson(c),
    ],
    appLinkedAccounts: {
      for (final e in ((j['captureApps'] as Map?) ?? const {}).entries)
        if (e.key is String && e.value is String)
          e.key as String: e.value as String,
    },
    rules: [
      for (final r in (j['payeeRules'] as List? ?? const []))
        ?PayeeRule.fromJson(r),
    ],
  );
  final meLists = <String>{};
  for (final rawList in (j['lists'] as List? ?? const [])) {
    if (rawList is Map<String, dynamic>) {
      final list = AppList.fromJson(rawList);
      if (list.id.isNotEmpty && list.workspaceId == 'me') {
        meLists.add(list.id);
        app.saveAppList(list);
      }
    }
  }
  for (final rawItem in (j['listItems'] as List? ?? const [])) {
    if (rawItem is Map<String, dynamic>) {
      final item = ListItem.fromJson(rawItem);
      if (item.id.isNotEmpty && meLists.contains(item.listId)) {
        app.saveListItem(item);
      }
    }
  }
  for (final rawMember in (j['listMembers'] as List? ?? const [])) {
    if (rawMember is Map<String, dynamic>) {
      final member = ListMember.fromJson(rawMember);
      if (member.id.isNotEmpty && meLists.contains(member.listId)) {
        app.saveListMember(member);
      }
    }
  }
  final entryItemsByEntry = <String, List<ListEntryItem>>{};
  for (final rawEi in (j['listEntryItems'] as List? ?? const [])) {
    if (rawEi is Map<String, dynamic>) {
      final ei = ListEntryItem.fromJson(rawEi);
      if (ei.id.isNotEmpty && ei.entryId.isNotEmpty) {
        entryItemsByEntry.putIfAbsent(ei.entryId, () => []).add(ei);
      }
    }
  }
  final sharesByEntry = <String, List<ListEntryShare>>{};
  for (final rawEs in (j['listEntryShares'] as List? ?? const [])) {
    if (rawEs is Map<String, dynamic>) {
      final es = ListEntryShare.fromJson(rawEs);
      if (es.entryId.isNotEmpty && es.memberId.isNotEmpty) {
        sharesByEntry.putIfAbsent(es.entryId, () => []).add(es);
      }
    }
  }
  for (final rawEntry in (j['listEntries'] as List? ?? const [])) {
    if (rawEntry is Map<String, dynamic>) {
      final entry = ListEntry.fromJson(rawEntry);
      if (entry.id.isNotEmpty && meLists.contains(entry.listId)) {
        app.saveListEntryRaw(
          entry,
          items: entryItemsByEntry[entry.id] ?? const [],
          shares: sharesByEntry[entry.id] ?? const [],
        );
      }
    }
  }
  for (final rawPay in (j['listPayments'] as List? ?? const [])) {
    if (rawPay is Map<String, dynamic>) {
      final payment = ListPayment.fromJson(rawPay);
      if (payment.id.isNotEmpty && meLists.contains(payment.listId)) {
        app.saveListPaymentRaw(payment);
      }
    }
  }
  app.migrateLegacyShoppingPlans();
  app.migrateLegacyDebtRepayments();
  return app;
}
