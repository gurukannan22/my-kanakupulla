import 'package:flutter/material.dart';

import 'category_circle.dart';
import 'section_title.dart';
import 'picker_bottom_bar.dart';
import 'page_tint.dart';
import '../../domain/categories.dart';
import '../../domain/ledger.dart';
import '../../domain/record_tags.dart';
import '../screens/tag_settings/tag_editor_screen.dart';
import '../screens/tag_settings/tag_settings_screen.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'ledger_icons.dart';
import 'press_scale.dart';
import 'push_page.dart';
import 'tag_looks.dart';

/// Opens the category sheet. Returns the chosen or newly typed name, or null
/// when it is closed. [without] is left out, for choosing where the records of
/// a deleted category go.
Future<String?> pickCategory(
  BuildContext context, {
  required TransactionKind kind,
  required Iterable<LedgerTransaction> history,
  String selected = '',
  String? suggested,
  String title = 'Category',
  String? without,
}) {
  final tags = tagsInUse;
  bool offered(String name) =>
      !tags.hidesCategory(name) &&
      (without == null || tagKey(name) != tagKey(without));
  final used = usedCategories(
    history,
    kind,
    now: DateTime.now(),
  ).where(offered).toList();
  final usedKeys = {for (final name in used) tagKey(name)};
  final tagKind = kind == TransactionKind.income
      ? TagKind.income
      : TagKind.expense;
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CategorySheet(
      kind: kind,
      tagKind: tagKind,
      title: title,
      settings: without == null,
      used: used,
      unused: [
        for (final name in tags.ownNames(tagKind))
          if (offered(name) && !usedKeys.contains(tagKey(name))) name,
      ],
      readyMade: [
        for (final c in categoriesFor(kind))
          if (offered(c.name)) c,
      ],
      selected: selected.trim(),
      suggested: suggested,
    ),
  );
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.kind,
    required this.tagKind,
    required this.title,
    required this.settings,
    required this.used,
    required this.unused,
    required this.readyMade,
    required this.selected,
    required this.suggested,
  });
  final TransactionKind kind;
  final TagKind tagKind;
  final String title;

  /// Whether to offer the way to the category settings.
  final bool settings;
  final List<String> used;

  /// The owner's own categories that no recent record has.
  final List<String> unused;
  final List<CategoryInfo> readyMade;
  final String selected;
  final String? suggested;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  final _query = TextEditingController();
  static const _oftenShown = 8;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _isSelected(String name) =>
      name.toLowerCase() == widget.selected.toLowerCase();

  /// The keyboard's Done picks an exact name, else the only match, else the
  /// typed text as a new category.
  void _submit(String text) {
    final typed = text.trim();
    if (typed.isEmpty) return;
    final names = {
      ...widget.used,
      ...widget.unused,
      for (final c in categoriesFor(widget.kind)) c.name,
    };
    final exact = names
        .where((n) => n.toLowerCase() == typed.toLowerCase())
        .firstOrNull;
    Navigator.pop(context, exact ?? typed);
  }

  /// The names on this sheet may change there, so it closes first.
  void _openSettings() {
    final navigator = Navigator.of(context);
    navigator.pop();
    pushPage(navigator.context, TagSettingsScreen(initial: widget.tagKind));
  }

  Future<void> _addWithLook(String name) async {
    final added = await pushPage<String>(
      context,
      TagEditorScreen(kind: widget.tagKind, name: name),
    );
    if (added != null && mounted) Navigator.pop(context, added);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    final catalogue = widget.readyMade;
    final known = {
      for (final c in categoriesFor(widget.kind)) c.name.toLowerCase(),
    };
    final own = [
      for (final name in widget.used)
        if (!known.contains(name.toLowerCase())) name,
      ...widget.unused,
    ];
    final often = <String>{
      ?widget.suggested,
      if (widget.selected.isNotEmpty &&
          !systemCategories.contains(widget.selected.toLowerCase()))
        widget.selected,
      ...widget.used,
    }.take(_oftenShown).toList();
    final sections = <(String, List<String>)>[
      if (query.isEmpty && often.isNotEmpty) ('Often used', often),
      (
        'Yours',
        [
          for (final name in own)
            if (categoryMatches(name, query) &&
                (query.isNotEmpty || !often.contains(name)))
              name,
        ],
      ),
      for (final group in CategoryGroup.values)
        (
          group.label,
          [
            for (final c in catalogue)
              if (c.group == group && categoryMatches(c.name, query)) c.name,
          ],
        ),
    ].where((s) => s.$2.isNotEmpty).toList();
    final exists = {
      ...known,
      for (final name in [...widget.used, ...widget.unused]) name.toLowerCase(),
    }.contains(query.toLowerCase());
    return PickerSheetScaffold(
      heightFactor: .86,
      title: Padding(
        padding: const EdgeInsets.fromLTRB(K.pad + K.rowPad, 0, K.s2, 0),
        child: Row(
          children: [
            Expanded(child: Text(widget.title, style: K.h2)),
            if (widget.settings)
              TextButton(onPressed: _openSettings, child: const Text('Edit')),
          ],
        ),
      ),
      bottomDock: PickerBottomDock(
        searchField: TextField(
          controller: _query,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: 'Search or type a new one',
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () => setState(_query.clear),
                    icon: const Icon(Icons.close_rounded),
                  ),
          ),
          onChanged: (_) => setState(() {}),
          onSubmitted: _submit,
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s6),
        children: [
          if (query.isNotEmpty && !exists)
            ListTile(
              leading: Icon(Icons.add_rounded, color: context.tintInk),
              title: Text('Add “$query”'),
              trailing: widget.settings
                  ? TextButton(
                      onPressed: () => _addWithLook(query),
                      child: const Text('Icon and colour'),
                    )
                  : null,
              onTap: () => Navigator.pop(context, query),
            ),
          for (final (label, names) in sections) ...[
            SectionTitle(label),
            if (label == 'Often used')
              Wrap(
                spacing: K.s2,
                children: [
                  for (final name in names)
                    _CategoryChip(
                      name: name,
                      selected: _isSelected(name),
                      onTap: () => Navigator.pop(context, name),
                    ),
                ],
              )
            else
              _CategoryGrid(
                names,
                isSelected: _isSelected,
                onPick: (name) => Navigator.pop(context, name),
              ),
          ],
        ],
      ),
    );
  }
}

/// Coloured circles with their names, four in a row.
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid(
    this.names, {
    required this.isSelected,
    required this.onPick,
  });
  final List<String> names;
  final bool Function(String) isSelected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = (box.maxWidth / (84 * scale.clamp(1, 1.7))).floor().clamp(
        2,
        8,
      );
      return Wrap(
        children: [
          for (final name in names)
            SizedBox(
              width: box.maxWidth / columns,
              child: Semantics(
                button: true,
                selected: isSelected(name),
                child: PressInk(
                  borderRadius: BorderRadius.circular(K.rSm),
                  onTap: () => onPick(name),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: K.s2),
                    child: Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 2,
                              color: isSelected(name)
                                  ? context.tintInk
                                  : Colors.transparent,
                            ),
                          ),
                          child: CategoryCircle(name, size: 46),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: K.label.copyWith(
                            color: K.text,
                            fontWeight: isSelected(name)
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.name,
    required this.selected,
    required this.onTap,
  });
  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
    avatar: Icon(
      categoryIcon(name),
      size: 18,
      color: selected ? K.onTint : K.text,
    ),
    label: Text(name),
    selected: selected,
    onSelected: (_) => onTap(),
  );
}

/// A form field that shows the chosen category and opens the category sheet.
class CategoryField extends StatelessWidget {
  const CategoryField({
    super.key,
    required this.value,
    required this.history,
    required this.onChanged,
    this.kind = TransactionKind.expense,
    this.errorText,
  });
  final String value;
  final Iterable<LedgerTransaction> history;
  final ValueChanged<String> onChanged;
  final TransactionKind kind;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final empty = value.trim().isEmpty;
    return Semantics(
      button: true,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rMd),
        onTap: () async {
          FocusScope.of(context).unfocus();
          final picked = await pickCategory(
            context,
            kind: kind,
            history: history,
            selected: value,
          );
          if (picked != null) onChanged(picked.trim());
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Category',
            errorText: errorText,
            suffixIcon: Icon(Icons.keyboard_arrow_down_rounded, color: K.muted),
          ),
          child: Row(
            children: [
              Icon(
                empty ? Icons.category_outlined : categoryIcon(value),
                size: 18,
                color: empty ? K.muted : categoryTone(value).fg,
              ),
              const SizedBox(width: K.s2),
              Expanded(
                child: Text(
                  empty ? 'Choose category' : value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: empty ? TextStyle(color: K.muted) : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The button at the end of a typed category field. It opens the same sheet.
class CategoryPickButton extends StatelessWidget {
  const CategoryPickButton({
    super.key,
    required this.controller,
    required this.history,
    this.kind = TransactionKind.expense,
    this.onPicked,
  });
  final TextEditingController controller;
  final Iterable<LedgerTransaction> history;
  final TransactionKind kind;
  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Choose category',
    icon: Icon(Icons.keyboard_arrow_down_rounded, color: K.muted),
    onPressed: () async {
      final picked = await pickCategory(
        context,
        kind: kind,
        history: history,
        selected: controller.text,
      );
      if (picked == null) return;
      controller.text = picked.trim();
      onPicked?.call();
    },
  );
}
