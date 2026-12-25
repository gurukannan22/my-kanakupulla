import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/device_services.dart';
import '../../domain/name_search.dart';
import '../theme.dart';
import 'app_services.dart';
import 'contact_picker.dart';
import 'person_circle.dart';
import 'press_scale.dart';

/// A name to offer while one is typed. [detail] tells people with the same
/// name apart, such as a phone number.
typedef NamedPerson = ({String name, String? detail});

/// The phone's contacts for one field, read when it is first used. They are
/// only held while the field is open and never leave the phone.
///
/// With [ask], the owner is asked for access once; after a refusal typing asks
/// no more until the app starts again, and the field stays a plain one.
mixin ContactSuggestions<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  static bool _refused = false;

  @visibleForTesting
  static void forgetRefusal() => _refused = false;

  List<DeviceContact> contacts = const [];
  bool _loading = false, _loaded = false;

  Future<void> loadContacts({required bool ask}) async {
    if (_loading || _loaded) return;
    final services = ref.read(deviceServicesProvider);
    if (services == null) return;
    _loading = true;
    final asking = ask && !_refused;
    try {
      final book = await services.readContacts(ask: asking);
      if (asking && book.denied) _refused = true;
      _loaded = !book.denied;
      if (mounted && !book.denied) setState(() => contacts = book.contacts);
    } catch (_) {
      // Typing the name still works.
    } finally {
      _loading = false;
    }
  }

  int _shown = 0;

  /// Scrolls to the suggestions when more of them show, as what appears below
  /// a field can sit behind the keyboard or the save button.
  void revealWhenMore(int count) {
    if (count > _shown) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || Scrollable.maybeOf(context) == null) return;
        Scrollable.ensureVisible(
          context,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      });
    }
    _shown = count;
  }

  List<DeviceContact> contactsNamed(
    String typed, {
    Iterable<String> skip = const [],
    int limit = 4,
  }) => matchNames(
    contacts,
    typed,
    nameOf: (c) => c.name,
    also: (c) => matchesPhone(c, typed),
    skip: skip,
    limit: limit,
  );
}

/// People offered under a name field while it is typed in: those already in
/// lists and debts, then the phone's contacts. Tapping one calls [onPicked].
class PeopleSuggestions extends ConsumerStatefulWidget {
  const PeopleSuggestions({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onPicked,
    this.known = const [],
    this.skip = const [],
    this.addTyped = false,
    this.enabled = true,
  });
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onPicked;

  /// Names the app already has, offered before contacts.
  final List<String> known;

  /// Names already chosen.
  final List<String> skip;

  /// Ends with a row that adds what was typed, for a field of several people.
  final bool addTyped;

  /// Off where the name is not a person's.
  final bool enabled;

  @override
  ConsumerState<PeopleSuggestions> createState() => _PeopleSuggestionsState();
}

class _PeopleSuggestionsState extends ConsumerState<PeopleSuggestions>
    with ContactSuggestions {
  /// The text already dealt with: what the field held at first, or a pick.
  String _settled = '';

  @override
  void initState() {
    super.initState();
    _settled = widget.controller.text;
    widget.controller.addListener(_changed);
    widget.focusNode.addListener(_focused);
    if (widget.focusNode.hasFocus) _focused();
  }

  @override
  void didUpdateWidget(PeopleSuggestions old) {
    super.didUpdateWidget(old);
    if (widget.enabled && !old.enabled) _focused();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.focusNode.removeListener(_focused);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _focused() {
    if (widget.enabled && widget.focusNode.hasFocus) {
      unawaited(loadContacts(ask: true));
    }
    if (mounted) setState(() {});
  }

  void _pick(String name) {
    HapticFeedback.selectionClick();
    _settled = name;
    widget.onPicked(name);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final typed = widget.controller.text.trim();
    if (!widget.enabled ||
        typed.isEmpty ||
        typed == _settled.trim() ||
        !widget.focusNode.hasFocus) {
      revealWhenMore(0);
      return const SizedBox.shrink();
    }
    final known = matchNames(
      widget.known,
      typed,
      nameOf: (name) => name,
      skip: widget.skip,
      limit: 2,
    );
    final people = <NamedPerson>[
      for (final name in known) (name: name, detail: 'In your lists and debts'),
      for (final c in contactsNamed(
        typed,
        skip: [...widget.skip, ...known],
        limit: 4 - known.length,
      ))
        (name: c.name, detail: c.phone),
    ];
    final taken = widget.skip.any(
      (name) => name.trim().toLowerCase() == typed.toLowerCase(),
    );
    final rows = [
      for (final person in people)
        _SuggestionRow(
          leading: PersonCircle(person.name, size: 36),
          title: person.name,
          detail: person.detail,
          onTap: () => _pick(person.name),
        ),
      if (widget.addTyped && !taken)
        _SuggestionRow(
          leading: CircleAvatar(
            radius: 18,
            backgroundColor: K.surface,
            child: Icon(Icons.add_rounded, size: 20, color: K.text),
          ),
          title: 'Add “$typed”',
          onTap: () => _pick(typed),
        ),
    ];
    revealWhenMore(rows.length);
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: K.s2),
      child: Material(
        color: K.soft,
        borderRadius: BorderRadius.circular(K.rSm),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.leading,
    required this.title,
    required this.onTap,
    this.detail,
  });
  final Widget leading;
  final String title;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressInk(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: K.s4, vertical: 6),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.bodyStrong,
                  ),
                  if (detail case final detail?)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.small,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Several people in one field: those added are chips, and a name being typed
/// is completed from [PeopleSuggestions]. A comma or Done adds it too.
class PeopleField extends ConsumerStatefulWidget {
  const PeopleField({
    super.key,
    required this.controller,
    required this.names,
    required this.onChanged,
    required this.labelText,
    this.hintText,
    this.helperText,
    this.pickerTitle = 'Add people',
    this.known = const [],
  });

  /// The name still being typed. Read it on save, so that it is not lost.
  final TextEditingController controller;
  final List<String> names;
  final ValueChanged<List<String>> onChanged;
  final String labelText, pickerTitle;
  final String? hintText, helperText;
  final List<String> known;

  @override
  ConsumerState<PeopleField> createState() => _PeopleFieldState();
}

class _PeopleFieldState extends ConsumerState<PeopleField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _add(Iterable<String> names) =>
      widget.onChanged(addNames(widget.names, names));

  void _typed(String value) {
    if (!value.contains(',')) return;
    final parts = value.split(',');
    final rest = parts.removeLast().trimLeft();
    widget.controller.value = TextEditingValue(
      text: rest,
      selection: TextSelection.collapsed(offset: rest.length),
    );
    _add(parts);
  }

  void _take(String name) {
    widget.controller.clear();
    _add([name]);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.names.isNotEmpty) ...[
        Wrap(
          spacing: K.s2,
          children: [
            for (final name in widget.names)
              InputChip(
                avatar: PersonCircle(name, size: 24),
                label: Text(name, overflow: TextOverflow.ellipsis),
                deleteButtonTooltipMessage: 'Remove $name',
                onDeleted: () => widget.onChanged([
                  for (final other in widget.names)
                    if (other != name) other,
                ]),
              ),
          ],
        ),
        const SizedBox(height: K.s2),
      ],
      TextField(
        controller: widget.controller,
        focusNode: _focus,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.done,
        onChanged: _typed,
        // Keeps the keyboard for the next name; Done on an empty field ends.
        onEditingComplete: () => widget.controller.text.trim().isEmpty
            ? _focus.unfocus()
            : _take(widget.controller.text),
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
          helperText: widget.helperText,
          helperMaxLines: 2,
          suffixIcon: ContactPickerIconButton(
            tooltip: 'Add from contacts',
            onPressed: () async {
              final picked = await pickContactNames(
                context,
                ref.read(deviceServicesProvider),
                title: widget.pickerTitle,
                existingNames: widget.names,
              );
              if (picked != null && mounted) _add(picked);
            },
          ),
        ),
      ),
      PeopleSuggestions(
        controller: widget.controller,
        focusNode: _focus,
        known: widget.known,
        skip: widget.names,
        addTyped: true,
        onPicked: _take,
      ),
    ],
  );
}

/// Chips under a record's note while it is typed: [used] notes first, then
/// contacts when access is already allowed. A note never asks for it.
class NoteSuggestions extends ConsumerStatefulWidget {
  const NoteSuggestions({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.used,
    required this.onPicked,
    this.people = true,
  });
  final TextEditingController controller;
  final FocusNode focusNode;

  /// Earlier notes that answer the typed text.
  final List<String> Function(String typed) used;
  final ValueChanged<String> onPicked;

  /// Whether the record can be with a person.
  final bool people;

  @override
  ConsumerState<NoteSuggestions> createState() => _NoteSuggestionsState();
}

class _NoteSuggestionsState extends ConsumerState<NoteSuggestions>
    with ContactSuggestions {
  String _settled = '';

  @override
  void initState() {
    super.initState();
    _settled = widget.controller.text;
    widget.controller.addListener(_changed);
    widget.focusNode.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    widget.focusNode.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (widget.people && widget.focusNode.hasFocus) {
      unawaited(loadContacts(ask: false));
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final typed = widget.controller.text.trim();
    if (typed.isEmpty ||
        typed == _settled.trim() ||
        !widget.focusNode.hasFocus) {
      return const SizedBox.shrink();
    }
    final notes = widget.used(typed);
    // One letter would match too many people to be of use.
    final people = widget.people && typed.length > 1
        ? contactsNamed(typed, skip: notes, limit: 3)
        : const <DeviceContact>[];
    revealWhenMore(notes.length + people.length);
    if (notes.isEmpty && people.isEmpty) return const SizedBox.shrink();
    Widget chip(String name, Widget avatar) => ActionChip(
      avatar: avatar,
      label: Text(name, overflow: TextOverflow.ellipsis),
      onPressed: () {
        HapticFeedback.selectionClick();
        _settled = name;
        widget.onPicked(name);
      },
    );
    return Padding(
      padding: const EdgeInsets.only(top: K.s1),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: K.s2,
          children: [
            for (final note in notes)
              chip(note, Icon(Icons.history_rounded, size: 18, color: K.muted)),
            for (final person in people)
              chip(person.name, PersonCircle(person.name, size: 24)),
          ],
        ),
      ),
    );
  }
}
