import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/pill_choices.dart';
import '../explore/app_features.dart';
import '../../../domain/categories.dart';
import '../../../domain/ledger.dart';
import '../../../domain/record_tags.dart';
import '../../common/book_scope.dart';
import '../../common/category_picker.dart';
import '../../common/confirm_removal.dart';
import '../../common/form_page.dart';
import '../../common/ledger_icons.dart';
import '../../common/press_scale.dart';
import '../../common/record_label_chip.dart';
import '../../common/tag_looks.dart';
import '../../theme.dart';
import '../../common/page_tint.dart';
import '../../common/pop_in.dart';
import '../../common/control_animation.dart';

String recordCount(int count) => count == 1 ? '1 record' : '$count records';

/// Adds or edits one category or label. Pops with its name when saved.
class TagEditorScreen extends ConsumerStatefulWidget implements TintedPage {
  const TagEditorScreen({super.key, required this.kind, this.name = ''})
    : tag = null;
  TagEditorScreen.edit(RecordTag this.tag, {super.key})
    : kind = tag.kind,
      name = tag.name;

  /// Null while adding.
  final RecordTag? tag;
  final TagKind kind;
  final String name;

  @override
  Color pageTint(BuildContext context) =>
      tag == null ? AppFeature.tags.color : solidTone(_toneOf(tag!));

  @override
  ConsumerState<TagEditorScreen> createState() => _TagEditorScreenState();
}

class _TagEditorScreenState extends ConsumerState<TagEditorScreen> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.name);
  late TagKind _kind = widget.kind;
  late String _icon = widget.tag?.icon ?? '';
  late String _color = widget.tag?.color ?? '';
  late bool _hidden = widget.tag?.hidden ?? false;

  /// The icons on show.
  late String _group = tagIconGroups.entries
      .firstWhere(
        (g) => g.value.containsKey(_icon),
        orElse: () => tagIconGroups.entries.first,
      )
      .key;

  bool get _label => _kind == TagKind.label;
  bool get _fixedName {
    final tag = widget.tag;
    return tag != null &&
        !tag.isLabel &&
        (tag.readyMade || isAppCategory(tag.name));
  }

  RecordTag get _tag => RecordTag(
    kind: _kind,
    name: _name.text.trim(),
    icon: _icon,
    color: _color,
    hidden: _hidden,
  );

  bool get _edited =>
      _name.text.trim() != widget.name.trim() ||
      _kind != widget.kind ||
      _icon != (widget.tag?.icon ?? '') ||
      _color != (widget.tag?.color ?? '') ||
      _hidden != (widget.tag?.hidden ?? false);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final tag = _tag;
    ref.read(bookControllerProvider).saveTag(tag, old: widget.tag);
    HapticFeedback.selectionClick();
    Navigator.pop(context, tag.name);
  }

  Future<void> _delete() async {
    final app = ref.read(bookControllerProvider);
    final tag = widget.tag!;
    final uses = app.recordsUsing(tag.name, label: tag.isLabel);
    final messenger = ScaffoldMessenger.of(context);
    String? moveTo;
    if (uses > 0 && !tag.isLabel) {
      moveTo = await pickCategory(
        context,
        title: 'Move ${recordCount(uses)} to',
        kind: tag.kind == TagKind.income
            ? TransactionKind.income
            : TransactionKind.expense,
        history: app.transactions,
        without: tag.name,
      );
      if (moveTo == null || !mounted) return;
    }
    final sure = await confirmRemoval(
      context,
      title: 'Delete “${tag.name}”?',
      message: moveTo != null
          ? '${recordCount(uses)} will move to $moveTo. Budgets and plans '
                'that use it move too.'
          : uses > 0
          ? 'It will be taken off ${recordCount(uses)}. The records stay.'
          : null,
    );
    if (!sure || !mounted) return;
    try {
      app.deleteTag(tag, moveTo: moveTo);
    } on StateError catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('${tag.name} deleted')));
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final adding = widget.tag == null;
    final noun = _label ? 'label' : 'category';
    final chosen = _tag;
    final untouched = adding && _color.isEmpty && _name.text.trim().isEmpty;
    return PageTint.scope(
      color: untouched ? AppFeature.tags.color : solidTone(_toneOf(chosen)),
      child: FormPage(
        formKey: _form,
        title: adding ? 'New $noun' : 'Edit $noun',
        subtitle: null,
        saveLabel: adding ? 'Add $noun' : 'Save changes',
        hasEdits: _edited,
        onSave: _save,
        hero: _Preview(tag: chosen, uses: _usesNote(app.recordsUsing)),
        children: [
          TextFormField(
            controller: _name,
            enabled: !_fixedName,
            autofocus: adding && widget.name.isEmpty,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: 'Name',
              helperText: _fixedName
                  ? 'The app uses this name, so it cannot change.'
                  : null,
            ),
            onChanged: (_) => setState(() {}),
            validator: (_) => app.tagProblem(_tag, old: widget.tag),
          ),
          if (adding && !_label) ...[
            const SizedBox(height: K.s2),
            PillChoices(
              options: const ['Expense', 'Income'],
              selected: _kind == TagKind.income ? 'Income' : 'Expense',
              onSelected: (kind) => setState(
                () =>
                    _kind = kind == 'Income' ? TagKind.income : TagKind.expense,
              ),
            ),
          ],
          const SizedBox(height: K.s3),
          _heading('Colour', auto: _color.isEmpty, onAuto: () => _color = ''),
          _Grid(
            columns: 6,
            children: [
              for (final MapEntry(:key, :value) in tagColors.entries)
                _Swatch(
                  color: value,
                  selected: _color == key,
                  onTap: () => setState(() => _color = key),
                ),
            ],
          ),
          const SizedBox(height: K.s3),
          _heading('Icon', auto: _icon.isEmpty, onAuto: () => _icon = ''),
          PillChoices(
            options: [...tagIconGroups.keys],
            selected: _group,
            onSelected: (group) => setState(() => _group = group),
          ),
          const SizedBox(height: K.s1),
          _Grid(
            columns: 7,
            children: [
              for (final MapEntry(:key, :value)
                  in tagIconGroups[_group]!.entries)
                _IconChoice(
                  icon: value,
                  selected: _icon == key,
                  onTap: () => setState(() => _icon = key),
                ),
            ],
          ),
          if (!adding) ...[
            const SizedBox(height: K.s3),
            SwitchListTile(
              title: const Text('Show in pickers'),
              subtitle: const Text('Turn off to hide it. Records keep it.'),
              value: !_hidden,
              onChanged: (shown) => setState(() => _hidden = !shown),
            ),
            if (_label || !_fixedName)
              ListTile(
                onTap: _delete,
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: K.destructive,
                ),
                title: Text(
                  'Delete $noun',
                  style: K.title.copyWith(color: K.destructive),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /// Says what a new name will change, before it is saved.
  String? _usesNote(int Function(String, {required bool label}) count) {
    final tag = widget.tag;
    if (tag == null) return null;
    final uses = count(tag.name, label: tag.isLabel);
    if (uses == 0) return 'Not used yet';
    final renamed = _name.text.trim() != tag.name && _name.text.trim() != '';
    return renamed
        ? 'Renames it in ${recordCount(uses)}'
        : 'Used in ${recordCount(uses)}';
  }

  Widget _heading(
    String title, {
    required bool auto,
    required VoidCallback onAuto,
  }) => Padding(
    padding: const EdgeInsets.fromLTRB(K.rowPad, 0, 0, K.s1),
    child: Row(
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(title, style: K.h3)),
        ),
        ChoiceChip(
          label: Semantics(
            label: '$title, automatic',
            child: const Text('Auto'),
          ),
          selected: auto,
          onSelected: (_) => setState(onAuto),
        ),
      ],
    ),
  );
}

/// How [tag] will look, before it is saved.
IconData _iconOf(RecordTag tag) =>
    tagIcon(tag.icon) ??
    (tag.isLabel ? Icons.label_outline_rounded : usualCategoryIcon(tag.name));

Tone _toneOf(RecordTag tag) =>
    tagColors[tag.color]?.tone ??
    (tag.isLabel
        ? TagColor('', usualLabelColor(tag.name)).tone
        : usualCategoryTone(tag.name));

class _Preview extends StatelessWidget {
  const _Preview({required this.tag, required this.uses});
  final RecordTag tag;
  final String? uses;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      CircleAvatar(
        radius: 42,
        backgroundColor: K.onTint,
        child: Icon(_iconOf(tag), size: 44, color: context.tint),
      ),
      const SizedBox(height: K.s2),
      Text(
        tag.name.isEmpty ? 'Name' : tag.name,
        style: K.h2.copyWith(color: K.onTint),
        textAlign: TextAlign.center,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      if (uses case final uses?) Text(uses, style: K.headerNote),
    ],
  );
}

/// [children] in rows of [columns], or fewer where they would get narrower
/// than a fingertip.
class _Grid extends StatelessWidget {
  const _Grid({required this.columns, required this.children});
  final int columns;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final count = math.min(columns, box.maxWidth ~/ 48);
      return Wrap(
        children: [
          for (final child in children)
            SizedBox(
              width: (box.maxWidth / count).floorToDouble(),
              height: 54,
              child: Center(child: child),
            ),
        ],
      );
    },
  );
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.color,
    required this.selected,
    required this.onTap,
  });
  final TagColor color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: color.label,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rPill),
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: AnimatedContainer(
        duration: snapDurationOf(context),
        width: 50,
        height: 50,
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? K.text : Colors.transparent,
            width: 2.5,
          ),
        ),
        child: CircleAvatar(
          backgroundColor: solidTone(color.tone),
          child: PopIn(
            shown: selected,
            child: const Icon(
              Icons.check_rounded,
              size: 20,
              color: Colors.white,
            ),
          ),
        ),
      ),
    ),
  );
}

class _IconChoice extends StatelessWidget {
  const _IconChoice({
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final TagIcon icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: icon.label,
    child: Tooltip(
      message: icon.label,
      excludeFromSemantics: true,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.s3),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: AnimatedContainer(
          duration: snapDurationOf(context),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: selected ? context.tint : K.soft,
            borderRadius: BorderRadius.circular(K.s3),
          ),
          child: Icon(icon.icon, size: 24, color: selected ? K.onTint : K.text),
        ),
      ),
    ),
  );
}
