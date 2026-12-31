import 'ledger.dart';
import 'money_message.dart';
import 'payment_capture.dart';

/// Remembered choices for one payee, learned from confirmed captures.
class PayeeRule {
  const PayeeRule({
    required this.payeeKey,
    required this.category,
    required this.updatedAt,
    this.accountId,
    this.displayName,
    this.shared = false,
    this.myShareBps = 5000,
    this.timesConfirmed = 1,
    this.pinned = false,
  });

  final String payeeKey, category;
  final String? accountId;

  /// The owner's own name for this payee, e.g. after renaming a bare VPA.
  final String? displayName;
  final bool shared;
  final int myShareBps;

  /// How many times in a row the current choice was confirmed.
  final int timesConfirmed;

  /// The owner ticked "Always use this category and account".
  final bool pinned;
  final DateTime updatedAt;

  /// Tick "Always use" automatically after the same choice twice.
  bool get preselectAlways => pinned || timesConfirmed >= 2;

  /// Offer to record without asking after the same choice three times.
  bool get offerAutoRecord => timesConfirmed >= 3;

  Map<String, Object?> toJson() => {
    'payee': payeeKey,
    'category': category,
    if (accountId != null) 'account': accountId,
    if (displayName != null) 'name': displayName,
    if (shared) 'shared': true,
    if (myShareBps != 5000) 'myShareBps': myShareBps,
    'times': timesConfirmed,
    if (pinned) 'pinned': true,
    'updatedAt': updatedAt.toIso8601String(),
  };

  static PayeeRule? fromJson(Object? json) {
    if (json is! Map) return null;
    final key = json['payee'], category = json['category'];
    final updated = json['updatedAt'] is String
        ? DateTime.tryParse(json['updatedAt'] as String)
        : null;
    if (key is! String || category is! String || updated == null) return null;
    final share = json['myShareBps'];
    final times = json['times'];
    return PayeeRule(
      payeeKey: key,
      category: category,
      accountId: json['account'] is String ? json['account'] as String : null,
      displayName: json['name'] is String ? json['name'] as String : null,
      shared: json['shared'] == true,
      myShareBps: share is int && share >= 0 && share <= 10000 ? share : 5000,
      timesConfirmed: times is int && times > 0 ? times : 1,
      pinned: json['pinned'] == true,
      updatedAt: updated,
    );
  }
}

/// The choice the owner saved for a capture.
class CaptureChoice {
  const CaptureChoice({
    required this.category,
    this.accountId,
    this.shared = false,
    this.myShareBps = 5000,
    this.displayName,
  });
  final String category;
  final String? accountId, displayName;
  final bool shared;
  final int myShareBps;
}

/// Updates the payee rule after the owner saves [choice].
///
/// The same choice again raises [PayeeRule.timesConfirmed]. A different
/// choice replaces an unpinned rule; a pinned rule only changes when the
/// owner ticks "Always" again, so a one-off exception does not undo it.
PayeeRule? learnPayeeRule(
  PayeeRule? rule, {
  required String? key,
  required CaptureChoice choice,
  required bool always,
  required DateTime now,
}) {
  if (key == null) return rule;
  final same =
      rule != null &&
      rule.category == choice.category &&
      rule.accountId == choice.accountId &&
      rule.shared == choice.shared;
  if (rule != null && same) {
    return PayeeRule(
      payeeKey: key,
      category: rule.category,
      accountId: rule.accountId,
      displayName: choice.displayName ?? rule.displayName,
      shared: rule.shared,
      myShareBps: choice.myShareBps,
      timesConfirmed: rule.timesConfirmed + 1,
      pinned: rule.pinned || always,
      updatedAt: now,
    );
  }
  if (rule != null && rule.pinned && !always) return rule;
  return PayeeRule(
    payeeKey: key,
    category: choice.category,
    accountId: choice.accountId,
    displayName: choice.displayName ?? rule?.displayName,
    shared: choice.shared,
    myShareBps: choice.myShareBps,
    pinned: always,
    updatedAt: now,
  );
}

/// The rule for a capture's payee: by VPA first, then by cleaned name.
PayeeRule? ruleFor(PaymentCapture capture, Map<String, PayeeRule> rules) {
  final byVpa = payeeKey(vpa: capture.payeeVpa);
  final rule = byVpa == null ? null : rules[byVpa];
  if (rule != null) return rule;
  final byName = payeeKey(name: capture.payeeName);
  return byName == null ? null : rules[byName];
}

/// Bank code and trailing account digits recorded for an account.
({String? bank, String? suffix}) accountIdentity(LedgerAccount account) {
  final bankName =
      account.bankDetails?.bankName ?? account.cardDetails?.providerBank;
  final bank =
      (bankName == null ? null : bankCodeForName(bankName)) ??
      bankCodeForName(account.name);
  final number = account.bankDetails?.accountNumber?.replaceAll(
    RegExp(r'\D'),
    '',
  );
  String? suffix;
  if (number != null && number.length >= 4) {
    suffix = number.substring(number.length - 4);
  } else {
    suffix = RegExp(r'(?:^|[^\d])(\d{4})\s*$')
        .firstMatch(account.name)
        ?.group(1);
  }
  return (bank: bank, suffix: suffix);
}

class AccountMatch {
  const AccountMatch(
    this.accountId,
    this.confidence, {
    this.shortlist = const [],
    this.transferToAccountId,
  });
  final String? accountId;
  final AccountMatchConfidence confidence;

  /// Accounts to list first in the picker when there is no match.
  final List<String> shortlist;

  /// Set when the payee is one of the owner's own accounts.
  final String? transferToAccountId;
}

/// Matches a capture to an account, in the issue's order: exact bank and
/// last digits; the UPI app's remembered account; the payee rule; the
/// account most used with that app; otherwise no match.
AccountMatch matchAccount(
  PaymentCapture capture,
  List<LedgerAccount> accounts, {
  Map<String, PayeeRule> rules = const {},
  Map<String, String> appLinkedAccounts = const {},
  Map<String, Map<String, int>> appAccountUsage = const {},
}) {
  final usable = accounts
      .where((a) => a.isFinancialAccount && !a.archived)
      .toList();
  bool exists(String? id) => id != null && usable.any((a) => a.id == id);
  final transferTo = _ownAccountFor(capture.payeeVpa, usable);

  AccountMatch found(String id, AccountMatchConfidence confidence) =>
      AccountMatch(id, confidence, transferToAccountId: transferTo);

  // A top-up leaves the bank account, so only a payment comes from UPI Lite.
  if (capture.viaUpiLite && capture.direction != CaptureDirection.liteTopup) {
    final lite = upiLiteAccount(capture, usable);
    if (lite != null) return found(lite.id, AccountMatchConfidence.likely);
  }

  final suffix = capture.accountSuffix;
  if (suffix != null) {
    final bySuffix = usable.where((a) {
      final own = accountIdentity(a).suffix;
      return own != null && own.endsWith(suffix);
    }).toList();
    final exact = bySuffix
        .where(
          (a) =>
              capture.bankCode != null &&
              accountIdentity(a).bank == capture.bankCode,
        )
        .toList();
    if (exact.length == 1) {
      return found(exact.single.id, AccountMatchConfidence.exact);
    }
    if (bySuffix.length == 1) {
      return found(bySuffix.single.id, AccountMatchConfidence.likely);
    }
  }

  final linked = appLinkedAccounts[capture.sourceApp];
  if (exists(linked)) return found(linked!, AccountMatchConfidence.likely);

  final ruleAccount = ruleFor(capture, rules)?.accountId;
  if (exists(ruleAccount)) {
    return found(ruleAccount!, AccountMatchConfidence.likely);
  }

  final usage = appAccountUsage[capture.sourceApp];
  if (usage != null && usage.isNotEmpty) {
    final ranked = usage.entries.where((e) => exists(e.key)).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (ranked.isNotEmpty) {
      return found(ranked.first.key, AccountMatchConfidence.likely);
    }
  }

  final sameBank = capture.bankCode == null
      ? const <String>[]
      : [
          for (final a in usable)
            if (accountIdentity(a).bank == capture.bankCode) a.id,
        ];
  return AccountMatch(
    null,
    AccountMatchConfidence.none,
    shortlist: sameBank,
    transferToAccountId: transferTo,
  );
}

/// The owner's UPI Lite wallet, the one at the capture's bank first.
LedgerAccount? upiLiteAccount(
  PaymentCapture capture,
  Iterable<LedgerAccount> accounts,
) {
  final lite = accounts.where((a) => a.name.toLowerCase().contains('upi lite'));
  return lite
          .where(
            (a) =>
                capture.bankCode != null &&
                accountIdentity(a).bank == capture.bankCode,
          )
          .firstOrNull ??
      lite.firstOrNull;
}

String? _ownAccountFor(String? vpa, List<LedgerAccount> accounts) {
  if (vpa == null) return null;
  for (final account in accounts) {
    if (account.bankDetails?.upiId?.toLowerCase() == vpa.toLowerCase()) {
      return account.id;
    }
  }
  return null;
}

enum SuggestionReason { payeeRule, lastUsed, merchant, none }

class CategorySuggestion {
  const CategorySuggestion(this.category, this.reason, this.mostUsed);
  final String? category;
  final SuggestionReason reason;

  /// Up to five most used expense categories, without [category].
  final List<String> mostUsed;
}

/// Suggests a category, in the issue's order: a pinned payee rule; the last
/// category used for this payee; the payee rule; merchant words; otherwise
/// none, with the most used categories offered instead.
CategorySuggestion suggestCategory(
  PaymentCapture capture,
  Iterable<LedgerTransaction> history, {
  Map<String, PayeeRule> rules = const {},
}) {
  final expenses =
      history
          .where(
            (t) =>
                t.kind == TransactionKind.expense &&
                t.category.isNotEmpty &&
                t.refundOf == null,
          )
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  final counts = <String, int>{};
  for (final t in expenses) {
    counts[t.category] = (counts[t.category] ?? 0) + 1;
  }
  final ranked = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

  CategorySuggestion result(String? category, SuggestionReason reason) =>
      CategorySuggestion(
        category,
        reason,
        [
          for (final c in ranked)
            if (c != category) c,
        ].take(5).toList(),
      );

  final rule = ruleFor(capture, rules);
  if (rule != null && rule.pinned) {
    return result(rule.category, SuggestionReason.payeeRule);
  }
  final names = {
    payeeKey(name: capture.payeeName),
    payeeKey(name: rule?.displayName),
  }.whereType<String>().toSet();
  if (names.isNotEmpty) {
    for (final t in expenses) {
      if (t.category == 'Other') continue;
      if (names.contains(payeeKey(name: t.matchName))) {
        return result(t.category, SuggestionReason.lastUsed);
      }
    }
  }
  if (rule != null) return result(rule.category, SuggestionReason.payeeRule);
  if (capture.merchantHint case final hint?) {
    return result(hint, SuggestionReason.merchant);
  }
  return result(null, SuggestionReason.none);
}

/// Shared by default from the payee rule, else from the account.
bool suggestShared(
  PaymentCapture capture,
  LedgerAccount? account, {
  Map<String, PayeeRule> rules = const {},
}) =>
    ruleFor(capture, rules)?.shared ?? account?.visibility == Visibility.shared;

/// Known payees with their category, best guess first, merchant words with
/// theirs, and the categories used most. Android keeps these to name a category on a pop-up
/// without starting the app.
typedef CaptureHints = ({
  List<({String payee, String category})> payees,
  Map<String, String> words,
  List<String> top,
});

const _hintPayees = 300;

/// The same order as [suggestCategory]: pinned rules, the last category used
/// for a payee, other rules, then merchant words.
CaptureHints buildCaptureHints(
  Iterable<LedgerTransaction> history,
  Iterable<PayeeRule> rules,
) {
  final expenses =
      history
          .where(
            (t) =>
                t.kind == TransactionKind.expense &&
                t.category.trim().isNotEmpty &&
                t.refundOf == null,
          )
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  final counts = <String, int>{};
  for (final t in expenses) {
    if (t.category == 'Other') continue;
    counts[t.category] = (counts[t.category] ?? 0) + 1;
  }
  final top = counts.keys.toList()
    ..sort((a, b) => counts[b]!.compareTo(counts[a]!));

  final byPayee = <String, String>{};
  void add(String? key, String category) {
    if (key == null || key.length < 3 || category.trim().isEmpty) return;
    if (byPayee.length < _hintPayees) byPayee.putIfAbsent(key, () => category);
  }

  final recent = rules.toList()
    ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  for (final r in recent.where((r) => r.pinned)) {
    add(r.payeeKey, r.category);
  }
  for (final t in expenses) {
    if (t.category != 'Other' && t.matchName != t.category) {
      add(payeeKey(name: t.matchName), t.category);
    }
  }
  for (final r in recent) {
    add(r.payeeKey, r.category);
  }
  return (
    payees: [
      for (final e in byPayee.entries) (payee: e.key, category: e.value),
    ],
    words: merchantCategories,
    top: top.take(3).toList(),
  );
}
