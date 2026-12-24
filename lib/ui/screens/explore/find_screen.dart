import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../theme.dart';
import 'app_features.dart';
import 'feature_tile.dart';
import '../../common/thumb_bar.dart';
import '../../common/page_tint.dart';

/// Everything the app can do, in groups, with a search over it.
class FindScreen extends ConsumerStatefulWidget implements TintedPage {
  const FindScreen({super.key, this.typing = false});

  /// Opens with the keyboard up, for people who came to search.
  final bool typing;

  @override
  Color pageTint(BuildContext context) => PageTint.slate;

  @override
  ConsumerState<FindScreen> createState() => _FindScreenState();
}

class _FindScreenState extends ConsumerState<FindScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final onDevice = ref.watch(deviceServicesProvider) != null;
    final today = DateUtils.dateOnly(DateTime.now());
    final query = _search.text.trim();
    final found = [
      for (final f in AppFeature.values)
        if (f.available(app, onDevice: onDevice) && f.matches(query)) f,
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('All features')),
      bottomNavigationBar: ThumbBar(
        child: ThumbSearch(
          controller: _search,
          autofocus: widget.typing,
          hint: 'Try “recharge” or “EMI”',
          onChanged: (_) => setState(() {}),
        ),
      ),
      // A short list settles just above the search, near the thumb.
      body: Align(
        alignment: Alignment.bottomCenter,
        child: ListView(
          shrinkWrap: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(K.pad, K.s2, K.pad, K.s8),
          children: [
            if (found.isEmpty)
              EmptyState(
                icon: Icons.search_off_rounded,
                title: 'Nothing found for “$query”',
                message: 'Try a shorter word, or clear the search to see everything.',
                actionLabel: 'Clear search',
                onAction: () => setState(_search.clear),
              ),
            for (final group in FeatureGroup.values)
              if (found.where((f) => f.group == group).toList() case final rows
                  when rows.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: K.s5),
                  child: MenuGroup(
                    title: group.label,
                    children: [
                      for (final f in rows)
                        MenuRow(
                          icon: f.icon,
                          leading: FeatureIcon(f, size: 42),
                          title: f.title,
                          subtitle: f.status(app, today),
                          onTap: () => f.open(context, app),
                        ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
