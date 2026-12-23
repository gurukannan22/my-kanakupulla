import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../application/device_services.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'picker_bottom_bar.dart';

Future<ContactDirectory?> _loadDirectory(
  BuildContext context,
  DeviceServices? services,
) async {
  final directory = await services?.readContacts();
  if (directory == null || !context.mounted) return null;
  if (directory.denied) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Contacts access is off. Type the name instead.'),
      ),
    );
    return null;
  }
  return directory;
}

/// Opens a searchable contact picker bottom sheet and returns one selected name.
Future<String?> pickContactName(
  BuildContext context,
  DeviceServices? services, {
  String title = 'Choose contact',
}) async {
  final directory = await _loadDirectory(context, services);
  if (directory == null || !context.mounted) return null;
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) =>
        _ContactPickerSheet.single(title: title, contacts: directory.contacts),
  );
}

/// Opens a searchable contact picker bottom sheet allowing multiple contacts to
/// be selected at once. Names in [existingNames] are shown as already added.
Future<List<String>?> pickContactNames(
  BuildContext context,
  DeviceServices? services, {
  String title = 'Select contacts',
  List<String> existingNames = const [],
}) async {
  final directory = await _loadDirectory(context, services);
  if (directory == null || !context.mounted) return null;
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<List<String>>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => _ContactPickerSheet.multi(
      title: title,
      contacts: directory.contacts,
      existingNames: existingNames,
    ),
  );
}

/// Splits a comma-separated member string into trimmed non-empty names.
List<String> parseCommaNames(String value) => [
  for (final part in value.split(','))
    if (part.trim().isNotEmpty) part.trim(),
];

/// Appends [names] to a comma-separated list without duplicating existing names.
String appendContactNames(String existing, Iterable<String> names) {
  final current = parseCommaNames(existing);
  final seen = {for (final item in current) item.toLowerCase()};
  for (final raw in names) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(trimmed.toLowerCase())) {
      current.add(trimmed);
    }
  }
  return current.join(', ');
}

/// Appends [name] to a comma-separated list without duplicating existing names.
String appendContactName(String existing, String name) =>
    appendContactNames(existing, [name]);

/// Standard trailing contact-picker icon button for member, debt, and
/// payee/payer text fields.
class ContactPickerIconButton extends StatelessWidget {
  const ContactPickerIconButton({
    super.key,
    required this.onPressed,
    this.tooltip = 'Choose from contacts',
  });

  final VoidCallback onPressed;
  final String tooltip;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    icon: Icon(Icons.contacts_outlined, color: K.muted),
    onPressed: onPressed,
  );
}

bool _matchesContact(DeviceContact contact, String query) {
  final trimmed = query.trim().toLowerCase();
  if (trimmed.isEmpty) return true;
  if (contact.name.toLowerCase().contains(trimmed)) return true;
  final phone = contact.phone;
  if (phone == null || phone.isEmpty) return false;
  if (phone.toLowerCase().contains(trimmed)) return true;
  final onlyPhoneChars = trimmed.replaceAll(RegExp(r'[\d\s+\-()]'), '').isEmpty;
  if (!onlyPhoneChars) return false;
  final queryDigits = trimmed.replaceAll(RegExp(r'\D'), '');
  return queryDigits.isNotEmpty &&
      phone.replaceAll(RegExp(r'\D'), '').contains(queryDigits);
}

String _contactInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first[0].toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

class _ContactPickerSheet extends StatefulWidget {
  const _ContactPickerSheet.single({
    required this.title,
    required this.contacts,
  }) : multiSelect = false,
       existingNames = const [];

  const _ContactPickerSheet.multi({
    required this.title,
    required this.contacts,
    this.existingNames = const [],
  }) : multiSelect = true;

  final String title;
  final List<DeviceContact> contacts;
  final bool multiSelect;
  final List<String> existingNames;

  @override
  State<_ContactPickerSheet> createState() => _ContactPickerSheetState();
}

class _ContactPickerSheetState extends State<_ContactPickerSheet> {
  String _query = '';
  final LinkedHashMap<String, String> _selected =
      LinkedHashMap<String, String>();
  final List<DeviceContact> _customEntries = <DeviceContact>[];
  late final Set<String> _existingSet = {
    for (final name in widget.existingNames)
      if (name.trim().isNotEmpty) name.trim().toLowerCase(),
  };

  String _selectionKey(DeviceContact contact) =>
      '${contact.name.toLowerCase()}|${contact.phone ?? ''}';

  void _toggleSelection(DeviceContact contact) {
    final key = _selectionKey(contact);
    HapticFeedback.selectionClick();
    setState(() {
      if (_selected.containsKey(key)) {
        _selected.remove(key);
      } else {
        _selected[key] = contact.name;
      }
    });
  }

  void _addCustomSelection(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    if (!widget.multiSelect) {
      Navigator.pop(context, trimmed);
      return;
    }
    final entry = (name: trimmed, phone: null);
    final key = _selectionKey(entry);
    HapticFeedback.selectionClick();
    setState(() {
      if (!_customEntries.any(
        (c) => c.name.toLowerCase() == trimmed.toLowerCase(),
      )) {
        _customEntries.add(entry);
      }
      _selected[key] = trimmed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final allEntries = [..._customEntries, ...widget.contacts];
    final matches = [
      for (final contact in allEntries)
        if (_matchesContact(contact, _query)) contact,
    ];
    final trimmedQuery = _query.trim();
    final hasExactMatch =
        trimmedQuery.isNotEmpty &&
        (allEntries.any(
              (c) => c.name.toLowerCase() == trimmedQuery.toLowerCase(),
            ) ||
            _existingSet.contains(trimmedQuery.toLowerCase()));
    final showCustomTile = trimmedQuery.isNotEmpty && !hasExactMatch;
    final totalCount = matches.length + (showCustomTile ? 1 : 0);

    return PickerSheetScaffold(
      heightFactor: 0.85,
      title: Padding(
        padding: const EdgeInsets.fromLTRB(K.s4, 0, K.s4, K.s2),
        child: Row(
          children: [
            Expanded(child: Text(widget.title, style: K.h2)),
            Text(
              widget.multiSelect && _selected.isNotEmpty
                  ? '${_selected.length} selected'
                  : '${widget.contacts.length} contacts',
              style: K.small.copyWith(color: K.muted),
            ),
          ],
        ),
      ),
      body: totalCount == 0
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(K.s6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.contacts_outlined, size: 32, color: K.muted),
                    const SizedBox(height: K.s2),
                    Text(
                      widget.contacts.isEmpty
                          ? 'No contacts found on this device'
                          : 'No contacts match “$trimmedQuery”',
                      style: K.bodyStrong,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: K.s1),
                    Text(
                      'Type a name below to search or add it directly.',
                      style: K.small,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: K.s3),
              itemCount: totalCount,
              itemBuilder: (context, index) {
                if (showCustomTile && index == matches.length) {
                  return ListTile(
                    leading: CircleAvatar(
                      radius: 18,
                      backgroundColor: K.soft,
                      foregroundColor: K.text,
                      child: const Icon(
                        Icons.person_add_alt_1_outlined,
                        size: 18,
                      ),
                    ),
                    title: Text(
                      widget.multiSelect
                          ? 'Add “$trimmedQuery”'
                          : 'Use “$trimmedQuery”',
                    ),
                    onTap: () => _addCustomSelection(trimmedQuery),
                  );
                }
                final contact = matches[index];
                final alreadyAdded =
                    widget.multiSelect &&
                    _existingSet.contains(contact.name.toLowerCase());
                final selected = _selected.containsKey(_selectionKey(contact));
                return ListTile(
                  enabled: !alreadyAdded,
                  leading: CircleAvatar(
                    radius: 18,
                    backgroundColor: selected ? K.text : K.soft,
                    foregroundColor: selected ? K.surface : K.text,
                    child: Text(
                      _contactInitials(contact.name),
                      style: K.small.copyWith(
                        fontWeight: FontWeight.w600,
                        color: selected ? K.surface : K.text,
                      ),
                    ),
                  ),
                  title: Text(
                    contact.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: contact.phone == null
                      ? null
                      : Text(contact.phone!, style: K.small),
                  trailing: widget.multiSelect
                      ? (alreadyAdded
                            ? Text('Added', style: K.small)
                            : Checkbox(
                                value: selected,
                                onChanged: (_) => _toggleSelection(contact),
                              ))
                      : null,
                  onTap: alreadyAdded
                      ? null
                      : () {
                          if (widget.multiSelect) {
                            _toggleSelection(contact);
                          } else {
                            Navigator.pop(context, contact.name);
                          }
                        },
                );
              },
            ),
      bottomDock: PickerBottomDock(
        chips: widget.multiSelect && _selected.isNotEmpty
            ? SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: K.s4),
                  itemCount: _selected.length,
                  separatorBuilder: (_, _) => const SizedBox(width: K.s2),
                  itemBuilder: (context, index) {
                    final entry = _selected.entries.elementAt(index);
                    return Center(
                      child: InputChip(
                        label: Text(entry.value),
                        onDeleted: () =>
                            setState(() => _selected.remove(entry.key)),
                      ),
                    );
                  },
                ),
              )
            : null,
        searchField: widget.multiSelect
            ? Row(
                children: [
                  Expanded(
                    child: PickerSearchField(
                      key: const ValueKey('contact-picker-search'),
                      hintText: 'Search contacts or numbers',
                      onChanged: (value) => setState(() => _query = value),
                    ),
                  ),
                  const SizedBox(width: K.s2),
                  FilledButton(
                    key: const ValueKey('contact-picker-confirm'),
                    onPressed: _selected.isEmpty
                        ? null
                        : () => Navigator.pop(
                            context,
                            _selected.values.toList(growable: false),
                          ),
                    child: Text(
                      _selected.isEmpty ? 'Add' : 'Add (${_selected.length})',
                    ),
                  ),
                ],
              )
            : PickerSearchField(
                key: const ValueKey('contact-picker-search'),
                hintText: 'Search contacts or numbers',
                onChanged: (value) => setState(() => _query = value),
              ),
      ),
    );
  }
}
