import 'dart:convert';

import '../app_state.dart';
import '../domain/ledger.dart';
import 'backup.dart';

const _amountLimit = 99999999999;

String _text(Object? value, int limit) {
  if (value is! String ||
      value.trim().isEmpty ||
      value.length > limit ||
      value.codeUnits.any((code) => code < 32 || code == 127)) {
    throw const FormatException('Invalid AI change details.');
  }
  return value;
}

int _amount(Object? value) {
  if (value is! int || value <= 0 || value > _amountLimit) {
    throw const FormatException('Invalid AI change amount.');
  }
  return value;
}

DateTime _date(Object? value) {
  final text = _text(value, 10);
  final result = DateTime.tryParse(text);
  if (result == null ||
      result.year < 1 ||
      result.toIso8601String().substring(0, 10) != text) {
    throw const FormatException('Invalid AI change date.');
  }
  return result;
}

/// An inert, owner-reviewed action from the local MCP companion.
class McpAction {
  const McpAction._({
    required this.id,
    required this.accountId,
    required this.accountName,
    required this.date,
    required this.amountPaise,
    required this.kind,
    this.title,
    this.category,
    this.transactionId,
    this.expectedPaise,
  });

  final String id, accountId, accountName;
  final DateTime date;
  final int amountPaise;
  final TransactionKind kind;
  final String? title, category, transactionId;
  final int? expectedPaise;
  bool get correction => transactionId != null;

  factory McpAction.decode(String text) {
    final data = jsonDecode(text);
    if (data is! Map || data['format'] != 'kanakupulla-mcp-action-1') {
      throw const FormatException('This file is not a Kanakupulla AI change.');
    }
    final id = _text(data['id'], 64);
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(id)) {
      throw const FormatException('Invalid AI change identifier.');
    }
    final type = data['type'];
    final core = {
      'format',
      'id',
      'type',
      'accountId',
      'accountName',
      'date',
      'amountPaise',
    };
    if (type == 'add') {
      if (data.keys.any(
        (key) =>
            !{...core, 'kind', 'title', 'category', 'requestRef'}.contains(key),
      )) {
        throw const FormatException('Unknown AI change field.');
      }
      final kind = switch (data['kind']) {
        'expense' => TransactionKind.expense,
        'income' => TransactionKind.income,
        _ => throw const FormatException(
          'Only income and expenses can be added.',
        ),
      };
      return McpAction._(
        id: id,
        accountId: _text(data['accountId'], 300),
        accountName: _text(data['accountName'], 200),
        date: _date(data['date']),
        amountPaise: _amount(data['amountPaise']),
        kind: kind,
        title: _text(data['title'], 100),
        category: _text(data['category'], 100),
      );
    }
    if (type != 'correct' ||
        data.keys.any(
          (key) => !{...core, 'transactionId', 'expectedPaise'}.contains(key),
        )) {
      throw const FormatException('Unsupported AI change.');
    }
    final amount = _amount(data['amountPaise']);
    final expected = _amount(data['expectedPaise']);
    if (amount == expected) {
      throw const FormatException('The new amount is unchanged.');
    }
    return McpAction._(
      id: id,
      accountId: _text(data['accountId'], 300),
      accountName: _text(data['accountName'], 200),
      date: _date(data['date']),
      amountPaise: amount,
      kind: TransactionKind.expense,
      transactionId: _text(data['transactionId'], 2048),
      expectedPaise: expected,
    );
  }
}

Future<McpAction> openMcpAction((String, String) input) async {
  if (input.$1.length > 64000 || input.$2.length < 12) {
    throw const FormatException('Invalid AI change file or passphrase.');
  }
  final envelope = jsonDecode(input.$1);
  if (envelope is! Map ||
      envelope['format'] != 'kanakupulla-1' ||
      envelope['kdf'] != 'pbkdf2-sha256' ||
      envelope['iterations'] != 210000) {
    throw const FormatException('Unsupported AI change encryption.');
  }
  return McpAction.decode(await openBackup(input));
}

/// Throw before showing or reusing a preview if the private ledger changed.
({LedgerAccount account, LedgerTransaction? original}) reviewMcpAction(
  AppController app,
  McpAction action,
) {
  if (!app.local || app.workspace != 'me') {
    throw const FormatException(
      'Open your personal book to review AI changes.',
    );
  }
  if (app.matchedImports.containsKey('mcp-applied-${action.id}')) {
    throw const FormatException('This AI change was already applied.');
  }
  final account = app.repo
      .accountsFor('me')
      .where(
        (a) =>
            a.id == action.accountId &&
            a.name == action.accountName &&
            a.visibility == Visibility.private &&
            (a.kind == AccountKind.asset || a.kind == AccountKind.liability),
      )
      .firstOrNull;
  if (account == null) {
    throw const FormatException(
      'This personal account does not match the backup.',
    );
  }
  if (!action.correction) return (account: account, original: null);
  final record = app.repo
      .transactionsFor('me')
      .where((t) => t.id == action.transactionId)
      .firstOrNull;
  if (record == null ||
      record.kind != TransactionKind.expense ||
      record.visibility != Visibility.private ||
      record.split != null ||
      record.refundOf != null ||
      record.amountPaise != action.expectedPaise ||
      record.date.toLocal().toIso8601String().substring(0, 10) !=
          action.date.toIso8601String().substring(0, 10) ||
      !record.id.startsWith('import-${account.id}-sms-') ||
      record.postings.length != 2 ||
      record.postings.first.accountId != account.id ||
      record.postings.first.amountPaise != -record.amountPaise ||
      record.postings.last.accountId != 'expense' ||
      app.matchedImports.containsValue(record.id) ||
      app.refundable(record) != record.amountPaise) {
    throw const FormatException(
      'The SMS expense changed or has been reconciled. Make a fresh backup.',
    );
  }
  return (account: account, original: record);
}

/// Called only after explicit confirmation in the personal book.
void applyMcpAction(AppController app, McpAction action) {
  final target = reviewMcpAction(app, action);
  final original = target.original;
  final tx =
      original?.revised(
        amount: action.amountPaise,
        status: RecordStatus.needsReview,
      ) ??
      LedgerTransaction(
        id: 'mcp-entry-${action.id}',
        workspaceId: 'me',
        title: action.title!,
        date: action.date,
        kind: action.kind,
        category: action.category!,
        accountLabel: target.account.name,
        status: RecordStatus.provisional,
        postings: [
          Posting(
            target.account.id,
            action.kind == TransactionKind.expense
                ? -action.amountPaise
                : action.amountPaise,
          ),
          Posting(
            action.kind.name,
            action.kind == TransactionKind.expense
                ? action.amountPaise
                : -action.amountPaise,
          ),
        ],
      );

  // This namespace uses the existing durable import receipt storage. The
  // marker is not a statement-to-transaction link and must not block later
  // reconciliation of the original SMS entry.
  final key = 'mcp-applied-${action.id}';
  app.matchedImports[key] = key;
  if (original != null) {
    app.audit('me', 'AI correction approved', tx);
    app.revise(original, tx);
  } else {
    // Explicitly approved category takes precedence over a convenience rule.
    app.addTransaction(
      tx,
      applyCategoryRules: false,
      auditAction: 'AI transaction approved',
    );
  }
}
