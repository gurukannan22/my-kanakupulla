import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _migrations = [
  '20261217120000_lists_phase1.sql',
  '20261217130000_lists_phase2_repayment.sql',
];

const _tables = {
  'lists',
  'list_items',
  'list_members',
  'list_entries',
  'list_entry_items',
  'list_entry_shares',
  'list_payments',
};

Set<String> _columns(String raw) =>
    raw.split(',').map((column) => column.trim()).toSet();

void main() {
  // Personal sync and Together both upsert these tables. Postgres refuses the
  // whole upsert when any column it sets has no UPDATE grant, even for no rows.
  test('list tables let signed-in people update every column they insert', () {
    final sql = _migrations
        .map((name) => File('supabase/migrations/$name').readAsStringSync())
        .join('\n');
    final grants = RegExp(
      r'grant select,\s*insert \(([^)]*)\),\s*update \(([^)]*)\),\s*'
      r'delete on public\.(\w+) to authenticated;',
    ).allMatches(sql);

    expect({for (final grant in grants) grant[3]}, _tables);
    for (final grant in grants) {
      expect(
        _columns(grant[1]!).difference(_columns(grant[2]!)),
        isEmpty,
        reason: '${grant[3]} upserts need UPDATE on these columns',
      );
    }
  });
}
