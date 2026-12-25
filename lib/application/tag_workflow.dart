part of 'app_controller.dart';

/// The owner's own categories and labels. Everything here changes the
/// personal book only, never records shared in Together.
mixin _TagWorkflow on _BookState {
  /// How many personal records use [name].
  int recordsUsing(String name, {required bool label}) {
    final key = tagKey(name);
    return _repo
        .transactionsFor('me')
        .where((t) => _uses(t, key, label: label))
        .length;
  }

  /// Why [tag] cannot be saved, or null. [old] is the tag being edited.
  String? tagProblem(RecordTag tag, {RecordTag? old}) {
    final key = tagKey(tag.name);
    if (key.isEmpty) return 'Enter a name';
    if (tag.name.trim().runes.length > tagNameLimit) {
      return 'Use $tagNameLimit characters or fewer';
    }
    if (old != null && old.id == tag.id) return null;
    if (tag.isLabel) {
      final taken =
          tags.label(key) != null || recordsUsing(key, label: true) > 0;
      return taken ? 'You already have this label' : null;
    }
    if (isAppCategory(key)) return 'The app uses this name';
    final taken =
        categoryInfo(key) != null ||
        tags.category(key) != null ||
        recordsUsing(key, label: false) > 0;
    return taken ? 'You already have this category' : null;
  }

  /// Adds or changes a category or label. A new name is also given to the
  /// records, budgets and plans that used the [old] one.
  void saveTag(RecordTag tag, {RecordTag? old}) {
    final clean = tag.copyWith(name: tag.name.trim());
    if (tagProblem(clean, old: old) case final problem?) {
      throw StateError(problem);
    }
    if (old != null && old.name != clean.name) {
      if (old.readyMade || (!old.isLabel && isAppCategory(old.name))) {
        throw StateError('This name cannot change');
      }
      _renameTag(old.name, clean.name, label: old.isLabel);
      tags = tags.remove(old);
    }
    tags = tags.put(clean);
    _notifyDurable();
  }

  /// Shows or hides a name in the pickers.
  void setTagHidden(RecordTag tag, bool hidden) {
    tags = tags.put(tag.copyWith(hidden: hidden));
    _notifyDurable();
  }

  /// Deletes an own category or label. What used it moves to [moveTo]; a
  /// label without one is taken off its records.
  void deleteTag(RecordTag tag, {String? moveTo}) {
    if (tag.readyMade) throw StateError('Hide this category instead');
    final target = moveTo?.trim() ?? '';
    if (target.isEmpty &&
        !tag.isLabel &&
        recordsUsing(tag.name, label: false) > 0) {
      throw StateError('Choose another category for its records');
    }
    if (target.isNotEmpty && tagKey(target) == tagKey(tag.name)) {
      throw StateError('Choose a different one');
    }
    if (target.isNotEmpty || tag.isLabel) {
      _renameTag(tag.name, target, label: tag.isLabel);
    }
    tags = tags.remove(tag);
    _notifyDurable();
  }

  bool _uses(LedgerTransaction t, String key, {required bool label}) =>
      label ? t.labels.any((l) => tagKey(l) == key) : tagKey(t.category) == key;

  void _renameTag(String from, String to, {required bool label}) {
    final key = tagKey(from);
    for (final t in _repo.transactionsFor('me')) {
      if (!_uses(t, key, label: label)) continue;
      _repo.removeTransaction('me', t.id);
      _repo.addTransaction(
        label
            ? t.revised(labels: _renamedLabels(t.labels, key, to))
            : t.revised(category: to),
      );
    }
    if (label) return;
    for (final (i, b) in _budgets.indexed) {
      if (b.workspaceId != 'me' || tagKey(b.category ?? '') != key) continue;
      _budgets[i] = Budget(
        id: b.id,
        workspaceId: b.workspaceId,
        title: tagKey(b.title) == key ? to : b.title,
        limitPaise: b.limitPaise,
        periodMonths: b.periodMonths,
        category: to,
        startDate: b.startDate,
        endDate: b.endDate,
        everyone: b.everyone,
      );
    }
    for (final (i, item) in _items.indexed) {
      // Bills, templates and rules keep their category in the note.
      if (item.workspace != 'me' ||
          item.type == PlanType.receipt ||
          tagKey(item.note) != key) {
        continue;
      }
      _items[i] = PlannerItem.fromJson({...item.toJson(), 'note': to});
    }
    final lists = {
      for (final l in _lists)
        if (l.workspaceId == 'me') l.id,
    };
    for (final (i, e) in _listEntries.indexed) {
      if (lists.contains(e.listId) && tagKey(e.category) == key) {
        _listEntries[i] = e.copyWith(category: to);
      }
    }
    for (final rule in payeeRules.values.toList()) {
      if (tagKey(rule.category) != key) continue;
      final renamed = PayeeRule.fromJson({...rule.toJson(), 'category': to});
      if (renamed != null) payeeRules[rule.payeeKey] = renamed;
    }
  }

  /// [labels] with [key] replaced by [to], without repeating a label.
  List<String> _renamedLabels(List<String> labels, String key, String to) {
    final seen = <String>{};
    return [
      for (final l in labels.map((l) => tagKey(l) == key ? to : l))
        if (l.isNotEmpty && seen.add(tagKey(l))) l,
    ];
  }
}
