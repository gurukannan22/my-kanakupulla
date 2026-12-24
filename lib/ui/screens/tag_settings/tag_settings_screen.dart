import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/row_actions.dart';
import '../../common/notice.dart';
import '../../common/section_title.dart';
import '../explore/app_features.dart';
import '../../../application/app_controller.dart';
import '../../../domain/categories.dart';
import '../../../domain/ledger.dart';
import '../../../domain/quick_fill.dart';
import '../../../domain/record_tags.dart';
import '../../common/add_action.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/record_label_chip.dart';
import '../../common/segmented.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import 'tag_editor_screen.dart';
import '../../common/thumb_bar.dart';
import '../../common/page_tint.dart';

/// Where the owner adds categories and labels and chooses how they look.
class TagSettingsScreen extends ConsumerStatefulWidget implements TintedPage {
  const TagSettingsScreen({super.key, this.initial = TagKind.expense});
  final TagKind initial;

  @override
  Color pageTint(BuildContext context) => AppFeature.tags.color;

  @override
  ConsumerState<TagSettingsScreen> createState() => _TagSettingsScreenState();
}

class _TagSettingsScreenState extends ConsumerState<TagSettingsScreen> {
  late TagKind _kind = widget.initial;
  static const _hidden = 'Hidden from pickers';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _add() => pushPage(
    context,
    TagEditorScreen(kind: _kind, name: _search.text.trim()),
  );

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final label = _kind == TagKind.label;
    final uses = _countUses(app, label: label);
    final sections = _sections(app);
    final query = _search.text.trim();
    return SubPage(
      title: 'Categories & labels',
      hero: Segmented<TagKind>(
        options: const {
          TagKind.expense: 'Expense',
          TagKind.income: 'Income',
          TagKind.label: 'Labels',
        },
        value: _kind,
        onChanged: (kind) => setState(() => _kind = kind),
      ),
      bottom: ThumbSearch(
        controller: _search,
        hint: label ? 'Search labels' : 'Search categories',
        onChanged: (_) => setState(() {}),
      ),
      add: AddAction(label: label ? 'Label' : 'Category', onPressed: _add),
      children: [
        if (sections.isEmpty) _empty(query, label: label),
        for (final (title, tags) in sections) ...[
          SectionTitle(
            title,
            note: title == _hidden || title.startsWith('Your ')
                ? '${tags.length}'
                : null,
          ),
          for (final tag in tags)
            _TagRow(
              tag: tag,
              uses: uses[tagKey(tag.name)] ?? 0,
              onShow: () => app.setTagHidden(tag, false),
            ),
          const SizedBox(height: K.s2),
        ],
        if (label && query.isEmpty && sections.isNotEmpty)
          const Notice(
            'Labels group records across categories, such as a trip or a '
            'festival.',
            icon: Icons.label_rounded,
          ),
      ],
    );
  }

  Widget _empty(String query, {required bool label}) => query.isNotEmpty
      ? EmptyState(
          icon: Icons.search_off_rounded,
          title: 'No match for “$query”',
          message: label
              ? 'Add it as a new label.'
              : 'Add it as a new category.',
          actionLabel: 'Add “$query”',
          onAction: _add,
        )
      : EmptyState(
          icon: Icons.label_outline_rounded,
          title: 'No labels yet',
          message:
              'Labels group records across categories, such as a trip or a '
              'function.',
          actionLabel: 'Add a label',
          onAction: _add,
        );

  List<(String, List<RecordTag>)> _sections(AppController app) {
    final tags = app.tags;
    final query = _search.text.trim();
    final label = _kind == TagKind.label;
    RecordTag tagOf(String name) =>
        (label ? tags.label(name) : tags.category(name)) ??
        RecordTag(kind: _kind, name: name);

    final names = <String, String>{
      for (final name in [
        ...tags.ownNames(_kind),
        ...label
            ? labelSuggestions(app.ledger.transactionsFor('me'))
            : usedCategories(
                app.ledger.transactionsFor('me'),
                _kind == TagKind.income
                    ? TransactionKind.income
                    : TransactionKind.expense,
                now: DateTime.now(),
              ).where((name) => categoryInfo(name) == null),
      ].reversed)
        tagKey(name): name,
    };
    final yours = [for (final name in names.values) tagOf(name)]
      ..sort((a, b) => tagKey(a.name).compareTo(tagKey(b.name)));
    final readyMade = label
        ? const <CategoryInfo>[]
        : categoriesFor(
            _kind == TagKind.income
                ? TransactionKind.income
                : TransactionKind.expense,
          );
    bool matches(RecordTag t) => label
        ? tagKey(t.name).contains(query.toLowerCase())
        : categoryMatches(t.name, query);

    final all = [
      (label ? 'Your labels' : 'Your categories', yours),
      for (final group in CategoryGroup.values)
        (
          group.label,
          [
            for (final c in readyMade)
              if (c.group == group) tagOf(c.name),
          ],
        ),
    ];
    return [
      for (final (title, list) in all)
        (
          title,
          [
            for (final t in list)
              if (!t.hidden && matches(t)) t,
          ],
        ),
      (
        _hidden,
        [
          for (final (_, list) in all)
            for (final t in list)
              if (t.hidden && matches(t)) t,
        ],
      ),
    ].where((s) => s.$2.isNotEmpty).toList();
  }

  Map<String, int> _countUses(AppController app, {required bool label}) {
    final uses = <String, int>{};
    for (final t in app.ledger.transactionsFor('me')) {
      final names = label
          ? {for (final l in t.labels) tagKey(l)}
          : {tagKey(t.category)};
      for (final name in names) {
        uses[name] = (uses[name] ?? 0) + 1;
      }
    }
    return uses;
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.tag, required this.uses, required this.onShow});
  final RecordTag tag;
  final int uses;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) => MenuRow(
    icon: Icons.label_rounded,
    leading: CircleAvatar(
      radius: 21,
      backgroundColor: solidTone(
        tag.isLabel ? labelTone(tag.name) : categoryTone(tag.name),
      ),
      child: Icon(
        tag.isLabel ? labelIcon(tag.name) : categoryIcon(tag.name),
        size: 22,
        color: Colors.white,
      ),
    ),
    title: tag.name,
    subtitle: uses == 0 ? 'Not used yet' : 'Used in ${recordCount(uses)}',
    trailing: tag.hidden
        ? RowActions(
            children: [
              TextButton(
                onPressed: onShow,
                child: Text('Show', semanticsLabel: 'Show ${tag.name}'),
              ),
            ],
          )
        : null,
    onTap: () => pushPage(context, TagEditorScreen.edit(tag)),
  );
}
