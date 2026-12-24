import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/full_date.dart';
import '../explore/app_features.dart';
import '../../common/section_title.dart';
import '../../common/page_tint.dart';
import '../../../application/app_controller.dart';
import '../../common/book_scope.dart';
import '../../common/app_services.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../../common/row_chevron.dart';

class DataControls extends ConsumerStatefulWidget implements TintedPage {
  const DataControls({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.dataControls.color;

  @override
  ConsumerState<DataControls> createState() => _DataControlsState();
}

class _DataControlsState extends ConsumerState<DataControls> {
  bool busy = false;
  int _shown = 20;
  String message = '';
  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await fn();
    } catch (_) {
      message = 'Could not complete this action. Check your storage or device settings.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  int? _amount(Map<String, dynamic> entry, String? accountId) {
    final postings = entry['postings'];
    if (postings is! List || accountId == null) return null;
    for (final posting in postings) {
      if (posting is List &&
          posting.length == 2 &&
          posting.first == accountId &&
          posting.last is int) {
        return (posting.last as int).abs();
      }
    }
    return null;
  }

  String? _correctionAmounts(
    List<Map<String, dynamic>> history,
    int index,
    AppController app,
  ) {
    final evidence = history[index];
    if (evidence['action'] is! String ||
        !(evidence['action'] as String).startsWith('Statement evidence · ') ||
        index == 0) {
      return null;
    }
    final original = history[index - 1];
    final account = _negativeAccount(evidence);
    final originalId = original['id'];
    final matched = app.matchedImports[evidence['id']];
    // The correction appends these consecutive snapshots, even if the SMS
    // entry was later deleted and its import match is no longer active.
    if (original['action'] != 'Before edit' ||
        account == null ||
        originalId is! String ||
        !originalId.startsWith('import-$account-sms-') ||
        (matched != null && matched != originalId)) {
      return null;
    }
    final before = _amount(original, account);
    final posted = _amount(evidence, account);
    if (before == null || posted == null) return null;
    String format(int value) =>
        app.showBalance ? money(value, showPaise: true) : K.masked;
    return 'Original SMS: ${format(before)}\nPosted statement: ${format(posted)}';
  }

  String? _negativeAccount(Map<String, dynamic> entry) {
    final postings = entry['postings'];
    if (postings is! List) return null;
    for (final posting in postings) {
      if (posting is List &&
          posting.length == 2 &&
          posting.first is String &&
          posting.last is int &&
          (posting.last as int) < 0) {
        return posting.first as String;
      }
    }
    return null;
  }

  String _when(Object? time) {
    final at = DateTime.tryParse('$time')?.toLocal();
    return at == null
        ? '$time'
        : '${fullDate(at)}, ${TimeOfDay.fromDateTime(at).format(context)}';
  }

  Widget _historyEntry(
    List<Map<String, dynamic>> history,
    int index,
    AppController app,
  ) {
    final e = history[index];
    final amounts = _correctionAmounts(history, index, app);
    return ListTile(
      leading: const Icon(Icons.history_rounded),
      title: Text('${e['action']} · ${e['title']}'),
      subtitle: Text(
        '${_when(e['time'])} · ${e['category']}${amounts == null ? '' : '\n$amounts'}',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final device = ref.watch(deviceServicesProvider);
    final history = app.history.reversed
        .where((e) => e['workspace'] == app.workspace)
        .toList();
    return SubPage(
      title: 'Data and display',
      children: [
        const SectionTitle('Show on Home'),
        for (final section in [
          'Net worth',
          'Monthly summary',
          'Spending breakdown',
        ])
          SwitchListTile(
            title: Text(section),
            value: !app.hiddenSections.contains(section),
            onChanged: (on) => app.setHidden(section, !on),
          ),
        const SizedBox(height: K.s2),
        const SectionTitle('Settings'),
        if (app.local)
          SwitchListTile(
            secondary: const Icon(Icons.lock_rounded),
            title: const Text('Require device unlock'),
            subtitle: const Text('Asks for your fingerprint or phone lock'),
            value: app.lockEnabled,
            onChanged: busy
                ? null
                : (value) => run(() async {
                    if (await device?.authenticate(
                          'Change Kanakupulla app lock',
                        ) ==
                        true) {
                      app.setLock(value);
                    }
                  }),
          ),
        ListTile(
          leading: const Icon(Icons.download_rounded),
          title: const Text('Export activity as CSV'),
          subtitle: const Text(
            'Spreadsheet for this workspace. Use bank statements for imports.',
          ),
          trailing: const RowChevron(),
          onTap: busy
              ? null
              : () => run(() async {
                  if (await device?.exportActivity(app.transactions) == true) {
                    message = 'CSV saved.';
                  }
                }),
        ),
        if (busy) const LinearProgressIndicator(),
        if (message.isNotEmpty) Notice(message),
        if (history.isNotEmpty) ...[
          const SizedBox(height: K.s2),
          SectionTitle('Transaction history', note: '${history.length}'),
          for (var i = 0; i < math.min(_shown, history.length); i++)
            _historyEntry(history, i, app),
          if (history.length > _shown)
            TextButton(
              onPressed: () => setState(() => _shown += 50),
              child: const Text('Show more'),
            ),
        ],
      ],
    );
  }
}
