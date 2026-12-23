import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/list_split_engine.dart';
import '../../../domain/lists.dart';
import '../../../domain/money.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/contact_picker.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/eyebrow.dart';
import '../../common/glass_press.dart';
import '../../common/icon_square.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
import '../../common/money_label.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import 'shopping_list_screen.dart';
import 'split_list_screen.dart';
import '../../common/reveal.dart';

class ListsScreen extends ConsumerStatefulWidget {
  const ListsScreen({super.key, this.initialType, this.initialVisibility});

  final ListType? initialType;
  final ListVisibility? initialVisibility;

  @override
  ConsumerState<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends ConsumerState<ListsScreen> {
  late String _typeFilter = switch (widget.initialType) {
    ListType.shopping => 'Shopping',
    ListType.split => 'Split',
    null => 'All',
  };

  late String _scopeFilter = switch (widget.initialVisibility) {
    ListVisibility.private => 'Private',
    ListVisibility.together => 'Together',
    null => 'All',
  };

  Future<void> _createListSheet(AppController app) async {
    final created = await showModalBottomSheet<AppList>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _CreateListSheet(
        app: app,
        initialType: _typeFilter == 'Split'
            ? ListType.split
            : ListType.shopping,
        initialVisibility: switch (_scopeFilter) {
          'Private' => ListVisibility.private,
          'Together' when app.linked => ListVisibility.together,
          _ => app.together ? ListVisibility.together : ListVisibility.private,
        },
      ),
    );
    if (created != null && mounted) {
      setState(() {
        if (_typeFilter != 'All') {
          _typeFilter = created.isSplit ? 'Split' : 'Shopping';
        }
        if (_scopeFilter != 'All') {
          _scopeFilter = created.isTogether ? 'Together' : 'Private';
        }
      });
      await pushPage(
        context,
        created.isSplit
            ? SplitListScreen(listId: created.id)
            : ShoppingListScreen(listId: created.id),
      );
    }
  }

  void _openList(AppList list) {
    pushPage(
      context,
      list.isSplit
          ? SplitListScreen(listId: list.id)
          : ShoppingListScreen(listId: list.id),
    );
  }

  Future<void> _deleteList(AppController app, AppList list) async {
    if (await confirmRemoval(
          context,
          title: 'Delete “${list.name}”?',
          message: 'This removes the list and its contents. Linked records stay in your book.',
        ) &&
        mounted) {
      app.deleteAppList(list.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final lists = app.allLists.where((list) {
      if (_typeFilter == 'Shopping' && !list.isShopping) return false;
      if (_typeFilter == 'Split' && !list.isSplit) return false;
      if (app.linked) {
        if (_scopeFilter == 'Private' && list.isTogether) return false;
        if (_scopeFilter == 'Together' && !list.isTogether) return false;
      }
      return true;
    }).toList();
    final active = lists.where((l) => !l.isArchived).toList();
    final archived = lists.where((l) => l.isArchived).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Lists')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createListSheet(app),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New list'),
      ),
      body: RevealGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(K.s4, K.s3, K.s4, 96),
          children: revealAll([
            PillChoices(
              options: const ['All', 'Shopping', 'Split'],
              selected: _typeFilter,
              onSelected: (v) => setState(() => _typeFilter = v),
            ),
            if (app.linked) ...[
              const SizedBox(height: K.s1),
              PillChoices(
                options: const ['All', 'Private', 'Together'],
                selected: _scopeFilter,
                onSelected: (v) => setState(() => _scopeFilter = v),
              ),
            ],
            const SizedBox(height: K.s3),
            if (lists.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: K.s4),
                child: switch (_typeFilter) {
                  'Split' => const EmptyState(
                    title: 'No split lists here',
                    message:
                        'Create a list to split expenses for a trip or group.',
                  ),
                  'Shopping' => const EmptyState(
                    title: 'No shopping lists here',
                    message: 'Create a list to track what to buy and what you picked.',
                  ),
                  _ => const EmptyState(
                    title: 'No lists here',
                    message: 'Create a shopping list or split expenses with a group.',
                  ),
                },
              )
            else ...[
              if (active.isNotEmpty) ...[
                _ListsOverviewCard(lists: active, app: app),
                const SizedBox(height: K.s3),
                const Eyebrow('ACTIVE'),
                const SizedBox(height: K.s2),
                for (final list in active) ...[
                  _ListCard(
                    list: list,
                    items: app.itemsForList(list.id),
                    splitSummary: list.isSplit
                        ? app.splitSummary(list.id)
                        : null,
                    splitEntryCount: list.isSplit
                        ? app.entriesForList(list.id).length
                        : 0,
                    splitMemberCount: list.isSplit
                        ? app
                              .membersForList(list.id)
                              .where((m) => !m.archived)
                              .length
                        : 0,
                    showBalance: app.showBalance,
                    onTap: () => _openList(list),
                    onArchive: () =>
                        app.archiveAppList(list.id, archived: true),
                    onDelete: () => _deleteList(app, list),
                  ),
                  const SizedBox(height: K.s2),
                ],
              ],
              if (archived.isNotEmpty) ...[
                const SizedBox(height: K.s3),
                const Eyebrow('ARCHIVED'),
                const SizedBox(height: K.s2),
                for (final list in archived) ...[
                  _ListCard(
                    list: list,
                    items: app.itemsForList(list.id),
                    splitSummary: list.isSplit
                        ? app.splitSummary(list.id)
                        : null,
                    splitEntryCount: list.isSplit
                        ? app.entriesForList(list.id).length
                        : 0,
                    splitMemberCount: list.isSplit
                        ? app
                              .membersForList(list.id)
                              .where((m) => !m.archived)
                              .length
                        : 0,
                    showBalance: app.showBalance,
                    onTap: () => _openList(list),
                    onArchive: () =>
                        app.archiveAppList(list.id, archived: false),
                    onDelete: () => _deleteList(app, list),
                  ),
                  const SizedBox(height: K.s2),
                ],
              ],
            ],
          ]),
        ),
      ),
    );
  }
}

class _ListsOverviewCard extends StatelessWidget {
  const _ListsOverviewCard({required this.lists, required this.app});

  final List<AppList> lists;
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final shoppingCount = lists.where((l) => l.isShopping).length;
    final splits = lists.where((l) => l.isSplit).toList();
    var netSplitsPaise = 0;
    for (final s in splits) {
      netSplitsPaise += app.splitSummary(s.id)?.myNetPaise ?? 0;
    }
    final netText = !app.showBalance
        ? K.masked
        : netSplitsPaise > 0
        ? 'Owed ${money(netSplitsPaise)}'
        : netSplitsPaise < 0
        ? 'You owe ${money(-netSplitsPaise)}'
        : 'All settled';
    final netColor = netSplitsPaise > 0
        ? K.positive
        : netSplitsPaise < 0
        ? K.destructive
        : K.muted;

    return KCard(
      borderColor: K.border,
      padding: const EdgeInsets.symmetric(horizontal: K.s4, vertical: K.s3),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('ACTIVE SHOPPING'),
                const SizedBox(height: 2),
                Text('$shoppingCount', style: K.bodyStrong),
              ],
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('ACTIVE SPLITS'),
                const SizedBox(height: 2),
                Text('${splits.length}', style: K.bodyStrong),
              ],
            ),
          ),
          if (splits.isNotEmpty)
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Eyebrow('SPLITS NET'),
                  const SizedBox(height: 2),
                  MoneyLabel(
                    netText,
                    style: K.bodyStrong.copyWith(color: netColor),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.list,
    required this.items,
    this.splitSummary,
    this.splitEntryCount = 0,
    this.splitMemberCount = 0,
    required this.showBalance,
    required this.onTap,
    required this.onArchive,
    required this.onDelete,
  });

  final AppList list;
  final List<ListItem> items;
  final SplitListSummary? splitSummary;
  final int splitEntryCount;
  final int splitMemberCount;
  final bool showBalance;
  final VoidCallback onTap;
  final VoidCallback onArchive;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final int amountPaise;
    final List<String> subtitleParts;
    if (list.isSplit) {
      amountPaise = splitSummary?.totalSpentPaise ?? 0;
      final net = splitSummary?.myNetPaise ?? 0;
      subtitleParts = [
        if (splitEntryCount == 0)
          'No entries yet'
        else
          '$splitEntryCount ${splitEntryCount == 1 ? 'entry' : 'entries'}',
        '$splitMemberCount ${splitMemberCount == 1 ? 'member' : 'members'}',
        if (splitSummary?.hasUnassignedPayers == true)
          'Payer needed'
        else if (splitEntryCount > 0 && splitSummary?.isSettled == true)
          'Settled'
        else if (net > 0)
          "You're owed ${showBalance ? money(net) : K.masked}"
        else if (net < 0)
          'You owe ${showBalance ? money(-net) : K.masked}',
        if (list.isLocked) 'Locked',
      ];
    } else {
      final picked = items.where((i) => i.isPicked).length;
      final unfound = items.where((i) => i.isNotFound).length;
      final plannedTotal = shoppingEstimatedPlannedTotal(items);
      amountPaise = list.billTotalPaise ?? plannedTotal;
      subtitleParts = [
        if (items.isEmpty)
          'No items yet'
        else
          '$picked of ${items.length} picked',
        if (unfound > 0) '$unfound not found',
        if (list.hasLinkedPurchase)
          list.linkedTransactionIds.length > 1 ? 'Saved (split)' : 'Saved',
      ];
    }

    return KCard(
      padding: EdgeInsets.zero,
      borderColor: K.border,
      child: GlassPress(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.s4, vertical: K.s3),
          child: Row(
            children: [
              IconSquare(
                list.isShopping
                    ? Icons.shopping_cart_outlined
                    : Icons.call_split_rounded,
                tone: list.isShopping ? K.sage : K.lilac,
              ),
              const SizedBox(width: K.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(list.name, style: K.title),
                    const SizedBox(height: K.s1),
                    Text(subtitleParts.join(' · '), style: K.small),
                    if (list.isTogether ||
                        list.currency != 'INR' ||
                        amountPaise > 0) ...[
                      const SizedBox(height: K.s2),
                      Wrap(
                        spacing: K.s2,
                        runSpacing: K.s1,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (list.isTogether) KBadge('Together', tone: K.blue),
                          if (list.isSplit && list.currency != 'INR')
                            KBadge(list.currency, tone: K.lilac),
                          if (amountPaise > 0)
                            MoneyLabel(
                              showBalance ? money(amountPaise) : K.masked,
                              style: K.amount,
                            ),
                        ],
                      ),
                    ],
                    if (list.isShopping && items.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(K.rBar),
                        child: LinearProgressIndicator(
                          minHeight: 3.5,
                          value:
                              items.where((i) => i.isPicked).length /
                              items.length,
                          backgroundColor: K.track,
                          color: K.positive,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: K.s2),
              PopupMenuButton<String>(
                tooltip: 'List options',
                onSelected: (value) {
                  if (value == 'archive') onArchive();
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'archive',
                    child: Text(list.isArchived ? 'Restore' : 'Archive'),
                  ),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateListSheet extends ConsumerStatefulWidget {
  const _CreateListSheet({
    required this.app,
    required this.initialType,
    required this.initialVisibility,
  });

  final AppController app;
  final ListType initialType;
  final ListVisibility initialVisibility;

  @override
  ConsumerState<_CreateListSheet> createState() => _CreateListSheetState();
}

class _CreateListSheetState extends ConsumerState<_CreateListSheet> {
  final _nameController = TextEditingController();
  final _membersController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  late var _selectedType = widget.initialType;
  late var _selectedVisibility = widget.initialVisibility;
  var _currency = 'INR';
  var _carryUnfound = true;

  @override
  void dispose() {
    _nameController.dispose();
    _membersController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final candidate = _selectedType == ListType.shopping
        ? widget.app.shoppingCarryCandidate(visibility: _selectedVisibility)
        : null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: K.s5,
          right: K.s5,
          bottom: MediaQuery.viewInsetsOf(context).bottom + K.s5,
        ),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('New list', style: K.h2),
                const SizedBox(height: K.s4),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'List name',
                    hintText: 'Weekly groceries, Onam dinner...',
                  ),
                  validator: (value) =>
                      (value ?? '').trim().isEmpty ? 'Enter a list name' : null,
                ),
                const SizedBox(height: K.s4),
                const Eyebrow('TYPE'),
                const SizedBox(height: K.s1),
                PillChoices(
                  options: const ['Shopping', 'Split'],
                  selected: _selectedType == ListType.shopping
                      ? 'Shopping'
                      : 'Split',
                  onSelected: (value) => setState(() {
                    _selectedType = value == 'Split'
                        ? ListType.split
                        : ListType.shopping;
                  }),
                ),
                if (_selectedType == ListType.split) ...[
                  const SizedBox(height: K.s3),
                  SheetSelectField<String>(
                    value: _currency,
                    labelText: 'Default currency',
                    options: [
                      for (final code in supportedCurrencyCodes)
                        SheetSelectOption(value: code, label: code),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _currency = value);
                    },
                  ),
                  const SizedBox(height: K.s3),
                  TextFormField(
                    controller: _membersController,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: 'Friends (optional, comma-separated)',
                      hintText: 'Arun, Divya',
                      helperText: "You're added automatically. Tap contacts to search & select.",
                      suffixIcon: ContactPickerIconButton(
                        tooltip: 'Add from contacts',
                        onPressed: () async {
                          final picked = await pickContactNames(
                            context,
                            ref.read(deviceServicesProvider),
                            title: 'Add friends',
                            existingNames: parseCommaNames(
                              _membersController.text,
                            ),
                          );
                          if (picked != null && picked.isNotEmpty && mounted) {
                            setState(() {
                              _membersController.text = appendContactNames(
                                _membersController.text,
                                picked,
                              );
                            });
                          }
                        },
                      ),
                    ),
                  ),
                ],
                if (widget.app.linked) ...[
                  const SizedBox(height: K.s4),
                  const Eyebrow('WHO CAN SEE IT'),
                  const SizedBox(height: K.s1),
                  PillChoices(
                    options: const ['Private', 'Together'],
                    selected: _selectedVisibility == ListVisibility.together
                        ? 'Together'
                        : 'Private',
                    onSelected: (value) => setState(() {
                      _selectedVisibility = value == 'Together'
                          ? ListVisibility.together
                          : ListVisibility.private;
                    }),
                  ),
                ],
                if (candidate != null) ...[
                  const SizedBox(height: K.s4),
                  KCard(
                    borderColor: K.border,
                    padding: const EdgeInsets.symmetric(
                      horizontal: K.s3,
                      vertical: K.s2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          value: _carryUnfound,
                          onChanged: (v) => setState(() => _carryUnfound = v),
                          title: Text(
                            'Carry ${candidate.items.length} unfound ${candidate.items.length == 1 ? 'item' : 'items'}',
                            style: K.bodyStrong,
                          ),
                          subtitle: Text(
                            'From ${candidate.source.name}',
                            style: K.small,
                          ),
                        ),
                        Wrap(
                          spacing: K.s1,
                          runSpacing: K.s1,
                          children: [
                            for (final item in candidate.items.take(4))
                              KBadge(item.name, tone: K.badgeAmber),
                            if (candidate.items.length > 4)
                              KBadge(
                                '+${candidate.items.length - 4} more',
                                tone: K.blue,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: K.s5),
                FilledButton(
                  onPressed: () {
                    if (!(_formKey.currentState?.validate() ?? false)) {
                      return;
                    }
                    final AppList list;
                    if (_selectedType == ListType.split) {
                      final friends = [
                        for (final raw in _membersController.text.split(','))
                          if (raw.trim().isNotEmpty)
                            (name: raw.trim(), upiId: null),
                      ];
                      list = widget.app.createSplitList(
                        name: _nameController.text,
                        visibility: _selectedVisibility,
                        currency: _currency,
                        myName: widget.app.ownName ?? ListMember.unnamedMe,
                        initialMembers: friends,
                      );
                    } else {
                      list = widget.app.createShoppingList(
                        name: _nameController.text,
                        visibility: _selectedVisibility,
                        carryItems: _carryUnfound && candidate != null
                            ? candidate.items
                            : const [],
                        carriedFromListId: _carryUnfound
                            ? candidate?.source.id
                            : null,
                      );
                    }
                    Navigator.pop(context, list);
                  },
                  child: const Text('Create list'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
