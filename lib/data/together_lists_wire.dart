import '../application/together_repository.dart';
import 'cloud_wire.dart' show cutText, namedText;

typedef WireRow = Map<String, dynamic>;

/// The rows of every Together list table, by row key. Parents come first.
typedef TogetherRows = Map<String, Map<String, WireRow>>;

/// What has to be written to bring the shared lists up to date.
class TogetherChanges {
  const TogetherChanges({
    required this.added,
    required this.changed,
    required this.removed,
  });

  /// New rows by table, parents first.
  final Map<String, List<WireRow>> added;

  /// Only the columns that changed, so an edit the partner made to another
  /// column stays.
  final List<({String table, WireRow key, WireRow values})> changed;
  final List<({String table, WireRow key})> removed;

  Iterable<(String, String)> _under(String parent) => [
    for (final MapEntry(key: table, value: (of, column)) in _parentOf.entries)
      if (of == parent) (table, column),
  ];

  /// The rows of [parent] that new rows belong to and that are not new.
  List<String> parentsNeeded(String parent) {
    final fresh = {for (final row in added[parent] ?? const []) row['id']};
    return {
      for (final (table, column) in _under(parent))
        for (final row in added[table] ?? const <WireRow>[])
          if (!fresh.contains(row[column])) row[column] as String,
    }.toList();
  }

  /// Leaves out new rows under a [parent] that is neither new nor in [found].
  void keepOnlyUnder(String parent, Set<Object?> found) {
    final kept = {
      ...found,
      for (final row in added[parent] ?? const []) row['id'],
    };
    for (final (table, column) in _under(parent)) {
      final rows = added[table]
        ?..removeWhere((row) => !kept.contains(row[column]));
      if (rows != null && rows.isEmpty) added.remove(table);
    }
  }
}

const _parentOf = {
  'list_items': ('lists', 'list_id'),
  'list_members': ('lists', 'list_id'),
  'list_entries': ('lists', 'list_id'),
  'list_payments': ('lists', 'list_id'),
  'list_entry_items': ('list_entries', 'entry_id'),
  'list_entry_shares': ('list_entries', 'entry_id'),
};

final _uuid = RegExp(
  r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$',
  caseSensitive: false,
);

/// The shared lists as the tables hold them. A value a table would refuse is
/// cut or left out here, because one refused row stops every list.
Future<TogetherRows> togetherRows(
  TogetherListsSnapshot snapshot, {
  required String workspaceId,
  required String owner,
  required Future<String> Function(String kind, String localId) uuidFor,
}) async {
  String at(DateTime time) => time.toUtc().toIso8601String();
  String day(DateTime date) => date.toIso8601String().split('T').first;
  int positive(int value) => value < 0 ? 0 : value;
  String currency(String code) {
    final clean = code.trim();
    return clean.length < 3 || clean.length > 8 ? 'INR' : clean;
  }

  final listIds = {for (final l in snapshot.lists) l.id};
  final memberIds = {
    for (final m in snapshot.members)
      if (listIds.contains(m.listId)) m.id,
  };
  final entryIds = {
    for (final e in snapshot.entries)
      if (listIds.contains(e.listId)) e.id,
  };
  Future<String?> known(Set<String> ids, String kind, String? id) async =>
      id != null && ids.contains(id) ? await uuidFor(kind, id) : null;

  final rows = <String, List<WireRow>>{
    'lists': [
      for (final l in snapshot.lists)
        {
          'id': await uuidFor('list', l.id),
          'workspace_id': workspaceId,
          'local_id': l.id,
          'name': namedText(l.name, 80, 'List'),
          'type': l.type.name,
          'visibility': 'together',
          'currency': currency(l.currency),
          'status': l.status.name,
          'locked_at': l.lockedAt == null ? null : at(l.lockedAt!),
          'bill_total_paise': l.billTotalPaise == null
              ? null
              : positive(l.billTotalPaise!),
          'linked_transaction_ids': l.linkedTransactionIds,
          'migrated_from': l.migratedFrom,
          'created_at': at(l.createdAt),
          'updated_at': at(l.updatedAt),
        },
    ],
    'list_members': [
      for (final m in snapshot.members)
        if (listIds.contains(m.listId))
          {
            'id': await uuidFor('listmember', m.id),
            'list_id': await uuidFor('list', m.listId),
            'local_id': m.id,
            'name': namedText(m.name, 60, 'Member'),
            'upi_id': cutText(m.upiId?.trim(), 120),
            'user_id': m.userId != null && _uuid.hasMatch(m.userId!)
                ? m.userId
                : m.isMe
                ? owner
                : null,
            'is_me': m.isMe,
            'is_kitty': m.isKitty,
            'couple_unit_id': cutText(m.coupleUnitId, 64),
            'joined_at': at(m.joinedAt),
            'left_at': m.leftAt == null
                ? null
                : at(m.leftAt!.isBefore(m.joinedAt) ? m.joinedAt : m.leftAt!),
            'sort_order': m.sortOrder,
            'archived': m.archived,
          },
    ],
    'list_items': [
      for (final i in snapshot.items)
        if (listIds.contains(i.listId))
          {
            'id': await uuidFor('listitem', i.id),
            'list_id': await uuidFor('list', i.listId),
            'local_id': i.id,
            'name': namedText(i.name, 120, 'Item'),
            'quantity_milli': i.quantityMilli <= 0 ? 1000 : i.quantityMilli,
            'unit': cutText(i.unit, 24),
            'estimated_paise': positive(i.estimatedPaise),
            'actual_paise': i.actualPaise == null
                ? null
                : positive(i.actualPaise!),
            'state': i.state.name,
            'carried_from_list_id': await known(
              listIds,
              'list',
              i.carriedFromListId,
            ),
            'sort_order': i.sortOrder,
            'updated_at': at(i.updatedAt),
          },
    ],
    'list_entries': [
      for (final e in snapshot.entries)
        if (listIds.contains(e.listId))
          {
            'id': await uuidFor('listentry', e.id),
            'list_id': await uuidFor('list', e.listId),
            'local_id': e.id,
            'title': namedText(e.title, 120, 'Expense'),
            'occurred_on': day(e.date),
            'category': cutText(e.category, 40),
            'note': cutText(e.note, 240),
            'kind': e.kind.name,
            'refund_of_entry_id': await known(
              entryIds,
              'listentry',
              e.refundOfEntryId,
            ),
            'payer_member_id': await known(
              memberIds,
              'listmember',
              e.payerMemberId,
            ),
            'original_minor': e.originalMinor,
            'currency_code': currency(e.currencyCode),
            'rate_to_inr_micros': e.rateToInrMicros,
            'amount_paise': e.amountPaise,
            'split_mode': e.splitMode.name,
            'tax_paise': e.taxPaise,
            'tip_paise': e.tipPaise,
            'discount_paise': e.discountPaise,
            'occurrence_key': e.occurrenceKey,
            'updated_at': at(e.updatedAt),
          },
    ],
    'list_payments': [
      for (final p in snapshot.payments)
        if (listIds.contains(p.listId) &&
            memberIds.contains(p.fromMemberId) &&
            memberIds.contains(p.toMemberId) &&
            p.fromMemberId != p.toMemberId &&
            p.amountPaise > 0)
          {
            'id': await uuidFor('listpayment', p.id),
            'list_id': await uuidFor('list', p.listId),
            'local_id': p.id,
            'from_member_id': await uuidFor('listmember', p.fromMemberId),
            'to_member_id': await uuidFor('listmember', p.toMemberId),
            'amount_paise': p.amountPaise,
            'occurred_on': day(p.date),
            'note': cutText(p.note, 160),
            'updated_at': at(p.updatedAt),
          },
    ],
    'list_entry_items': [
      for (final i in snapshot.entryItems)
        if (entryIds.contains(i.entryId))
          {
            'id': await uuidFor('listentryitem', i.id),
            'entry_id': await uuidFor('listentry', i.entryId),
            'local_id': i.id,
            'name': namedText(i.name, 120, 'Item'),
            'amount_paise': positive(i.amountPaise),
            'participant_member_ids': [
              for (final id in i.participantMemberIds)
                ?await known(memberIds, 'listmember', id),
            ],
            'sort_order': i.sortOrder,
          },
    ],
    'list_entry_shares': [
      for (final s in snapshot.entryShares)
        if (entryIds.contains(s.entryId) && memberIds.contains(s.memberId))
          {
            'entry_id': await uuidFor('listentry', s.entryId),
            'member_id': await uuidFor('listmember', s.memberId),
            'share_paise': positive(s.sharePaise),
            'input_value': s.inputValue,
            'included': s.included,
          },
    ],
  };
  return {
    for (final MapEntry(key: table, value: list) in rows.entries)
      table: {for (final row in list) _keyOf(table, row).values.join('/'): row},
  };
}

WireRow _keyOf(String table, WireRow row) => table == 'list_entry_shares'
    ? {'entry_id': row['entry_id'], 'member_id': row['member_id']}
    : {'id': row['id']};

bool _same(Object? a, Object? b) => a is List && b is List
    ? a.length == b.length &&
          Iterable<int>.generate(a.length).every((i) => a[i] == b[i])
    : a == b;

/// Compares the lists as last shared with [now]. Rows only the partner knows
/// are in neither, so they are never touched.
TogetherChanges togetherChanges(TogetherRows shared, TogetherRows now) {
  final added = <String, List<WireRow>>{};
  final changed = <({String table, WireRow key, WireRow values})>[];
  final removed = <({String table, WireRow key})>[];
  final gone = <String, Set<Object?>>{};
  for (final MapEntry(key: table, value: rows) in now.entries) {
    final before = shared[table] ?? const <String, WireRow>{};
    for (final MapEntry(:key, value: row) in rows.entries) {
      final old = before[key];
      if (old == null) {
        (added[table] ??= []).add(row);
        continue;
      }
      final values = {
        for (final e in row.entries)
          if (!_same(e.value, old[e.key])) e.key: e.value,
      };
      if (values.isNotEmpty) {
        changed.add((table: table, key: _keyOf(table, row), values: values));
      }
    }
    for (final MapEntry(:key, value: row) in before.entries) {
      if (rows.containsKey(key)) continue;
      (gone[table] ??= {}).add(row['id']);
      // Rows go with their list or expense.
      final parent = _parentOf[table];
      if (parent != null &&
          (gone[parent.$1]?.contains(row[parent.$2]) ?? false)) {
        continue;
      }
      removed.add((table: table, key: _keyOf(table, row)));
    }
  }
  return TogetherChanges(added: added, changed: changed, removed: removed);
}
