import 'package:flutter/material.dart';

import '../../domain/categories.dart';
import '../../domain/ledger.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'ledger_icons.dart';
import 'press_scale.dart';

/// Opens the category sheet. Returns the chosen or newly typed name, or null
/// when it is closed.
Future<String?> pickCategory(
  BuildContext context, {
  required TransactionKind kind,
  required Iterable<LedgerTransaction> history,
  String selected = '',
  String? suggested,
}) {
  final used = usedCategories(history, kind, now: DateTime.now());
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => _CategorySheet(
      kind: kind,
      used: used,
      selected: selected.trim(),
      suggested: suggested,
    ),
  );
}

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({
    required this.kind,
    required this.used,
    required this.selected,
    required this.suggested,
  });
  final TransactionKind kind;
  final List<String> used;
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
      for (final c in categoriesFor(widget.kind)) c.name,
    };
    final exact = names
        .where((n) => n.toLowerCase() == typed.toLowerCase())
        .firstOrNull;
    Navigator.pop(context, exact ?? typed);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text.trim();
    final catalogue = categoriesFor(widget.kind);
    final known = {for (final c in catalogue) c.name.toLowerCase()};
    final own = [
      for (final name in widget.used)
        if (!known.contains(name.toLowerCase())) name,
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
      for (final name in widget.used) name.toLowerCase(),
    }.contains(query.toLowerCase());
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .82,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s3),
              child: Text('Category', style: K.h2),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s2),
              child: TextField(
                controller: _query,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: 'Search or type a new one',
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
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s6),
                children: [
                  if (query.isNotEmpty && !exists)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.add_rounded, color: K.green),
                      title: Text('Add “$query”', style: K.title),
                      onTap: () => Navigator.pop(context, query),
                    ),
                  for (final (label, names) in sections) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: K.s4, bottom: K.s2),
                      child: Text(label, style: K.label),
                    ),
                    Wrap(
                      spacing: K.s2,
                      runSpacing: K.s1,
                      children: [
                        for (final name in names)
                          _CategoryChip(
                            name: name,
                            selected: _isSelected(name),
                            onTap: () => Navigator.pop(context, name),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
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
    avatar: Icon(categoryIcon(name), size: 18, color: categoryTone(name).fg),
    showCheckmark: false,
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
  });
  final String value;
  final Iterable<LedgerTransaction> history;
  final ValueChanged<String> onChanged;
  final TransactionKind kind;

  @override
  Widget build(BuildContext context) => Semantics(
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
          suffixIcon: Icon(Icons.keyboard_arrow_down_rounded, color: K.muted),
        ),
        child: Row(
          children: [
            Icon(categoryIcon(value), size: 18, color: categoryTone(value).fg),
            const SizedBox(width: K.s2),
            Expanded(
              child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    ),
  );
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
