import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../application/app_controller.dart';
import '../../../domain/list_split_engine.dart';
import '../../../domain/lists.dart';
import '../../../domain/money.dart';
import '../../common/add_action.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/contact_picker.dart';
import '../../common/control_animation.dart';
import '../../common/keyboard_motion.dart';
import '../../common/empty_state.dart';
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
import '../../common/page_tint.dart';
import '../../common/adaptive_pair.dart';
import '../../common/header_block.dart';
import '../../common/k_progress.dart';
import '../../common/press_scale.dart';
import '../../common/section_title.dart';
import '../../common/segmented.dart';
import '../../common/sub_page.dart';
import '../planner/plan_presentation.dart' show planAmount;

class ListsScreen extends ConsumerStatefulWidget implements TintedPage {
  const ListsScreen({
    super.key,
    this.initialType,
    this.initialVisibility,
    this.adding = false,
  });

  /// Opens the new list form straight away.
  final bool adding;

  final ListType? initialType;
  final ListVisibility? initialVisibility;

  @override
  Color pageTint(BuildContext context) =>
      initialVisibility == ListVisibility.together
      ? PageTint.together
      : AppFeature.lists.color;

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

  @override
  void initState() {
    super.initState();
    if (widget.adding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _createListSheet(ref.read(bookControllerProvider));
      });
    }
  }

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

    Widget card(AppList list) => Padding(
      padding: const EdgeInsets.only(bottom: K.s2),
      child: _ListCard(
        list: list,
        items: app.itemsForList(list.id),
        splitSummary: list.isSplit ? app.splitSummary(list.id) : null,
        splitEntryCount: list.isSplit ? app.entriesForList(list.id).length : 0,
        splitMemberCount: list.isSplit
            ? app.membersForList(list.id).where((m) => !m.archived).length
            : 0,
        showBalance: app.showBalance,
        onTap: () => _openList(list),
        onArchive: () =>
            app.archiveAppList(list.id, archived: !list.isArchived),
        onDelete: () => _deleteList(app, list),
      ),
    );

    return SubPage(
      title: widget.initialVisibility == ListVisibility.together
          ? 'Shared lists'
          : 'Lists',
      add: AddAction(
        label: 'New list',
        tooltip: 'New list',
        onPressed: () => _createListSheet(app),
      ),
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Segmented<String>(
            options: const {
              'All': 'All',
              'Shopping': 'Shopping',
              'Split': 'Split',
            },
            value: _typeFilter,
            onChanged: (v) => setState(() => _typeFilter = v),
          ),
          if (active.isNotEmpty) ...[
            const SizedBox(height: K.s4),
            _overview(active, app),
          ],
        ],
      ),
      children: [
        if (app.linked) ...[
          PillChoices(
            options: const ['All', 'Private', 'Together'],
            selected: _scopeFilter,
            onSelected: (v) => setState(() => _scopeFilter = v),
          ),
          const SizedBox(height: K.s2),
        ],
        if (lists.isEmpty)
          switch (_typeFilter) {
            'Split' => const EmptyState(
              title: 'No split lists here',
              message: 'Create a list to split expenses for a trip or group.',
            ),
            'Shopping' => const EmptyState(
              title: 'No shopping lists here',
              message:
                  'Create a list to track what to buy and what you picked.',
            ),
            _ => const EmptyState(
              title: 'No lists here',
              message: 'Create a shopping list or split expenses with a group.',
            ),
          },
        if (active.isNotEmpty) ...[
          SectionTitle('Active', note: '${active.length} open'),
          for (final list in active) card(list),
        ],
        if (archived.isNotEmpty) ...[
          const SizedBox(height: K.s2),
          SectionTitle('Archived', note: '${archived.length}'),
          for (final list in archived) card(list),
        ],
      ],
    );
  }

  Widget _overview(List<AppList> lists, AppController app) {
    final splits = lists.where((l) => l.isSplit).toList();
    final net = splits.fold(
      0,
      (sum, l) => sum + (app.splitSummary(l.id)?.myNetPaise ?? 0),
    );
    return HeaderPair([
      ('Active shopping', '${lists.length - splits.length}'),
      ('Active splits', '${splits.length}'),
      if (splits.isNotEmpty)
        (
          'Splits net',
          !app.showBalance
              ? K.masked
              : net > 0
              ? 'Owed ${planAmount(net)}'
              : net < 0
              ? 'You owe ${planAmount(-net)}'
              : 'All settled',
        ),
    ]);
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
    String amount(int paise) => showBalance ? planAmount(paise) : K.masked;
    final String figure;
    final List<String> details;
    double? progress;
    if (list.isSplit) {
      final spent = splitSummary?.totalSpentPaise ?? 0;
      final net = splitSummary?.myNetPaise ?? 0;
      figure = net > 0
          ? 'Owed ${amount(net)}'
          : net < 0
          ? 'You owe ${amount(-net)}'
          : amount(spent);
      details = [
        if (splitEntryCount == 0)
          'No entries yet'
        else
          '$splitEntryCount ${splitEntryCount == 1 ? 'entry' : 'entries'}',
        '$splitMemberCount ${splitMemberCount == 1 ? 'member' : 'members'}',
        if (net != 0) '${amount(spent)} spent',
        if (splitSummary?.hasUnassignedPayers == true)
          'Payer needed'
        else if (splitEntryCount > 0 && splitSummary?.isSettled == true)
          'Settled',
        if (list.isLocked) 'Locked',
      ];
    } else {
      final picked = items.where((i) => i.isPicked).length;
      final unfound = items.where((i) => i.isNotFound).length;
      figure = amount(
        list.billTotalPaise ?? shoppingEstimatedPlannedTotal(items),
      );
      if (items.isNotEmpty) progress = picked / items.length;
      details = [
        if (items.isEmpty)
          'No items yet'
        else
          '$picked of ${items.length} picked',
        if (unfound > 0) '$unfound not found',
        if (list.hasLinkedPurchase)
          list.linkedTransactionIds.length > 1 ? 'Saved (split)' : 'Saved',
      ];
    }

    return Material(
      color: K.soft,
      borderRadius: BorderRadius.circular(K.rMd),
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rMd),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, K.s3, 0, K.s3),
          child: Column(
            children: [
              Row(
                children: [
                  IconSquare(
                    list.isShopping
                        ? Icons.shopping_cart_rounded
                        : Icons.call_split_rounded,
                    size: 42,
                    radius: K.s3,
                    tone: Tone(
                      list.isArchived ? K.muted : listTint(list),
                      K.onTint,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: AdaptivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(list.name, style: K.title),
                          const SizedBox(height: 2),
                          Text(
                            [
                              if (list.isTogether) 'Together',
                              ...details,
                              if (list.isSplit && list.currency != 'INR')
                                list.currency,
                            ].join(' · '),
                            style: K.small,
                          ),
                        ],
                      ),
                      secondary: MoneyLabel(figure, style: K.amount),
                    ),
                  ),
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
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
                ],
              ),
              if (progress != null && !list.isArchived)
                Padding(
                  padding: const EdgeInsets.only(top: K.s3, right: 14),
                  child: KProgress(progress, fill: listTint(list)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A shopping list is green, a split list blue-green.
Color listTint(AppList list) =>
    list.isShopping ? AppFeature.lists.color : splitListTint;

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
    ref.watch(bookStateProvider);
    final partnerName = _selectedVisibility == ListVisibility.together
        ? widget.app.newTogetherSplitPartnerName
        : null;
    final candidate = _selectedType == ListType.shopping
        ? widget.app.shoppingCarryCandidate(visibility: _selectedVisibility)
        : null;
    return SafeArea(
      child: KeyboardPadding(
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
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
                const SizedBox(height: K.s2),
                const SectionTitle('Type'),
                Row(
                  children: [
                    for (final type in [ListType.shopping, ListType.split]) ...[
                      if (type == ListType.split) const SizedBox(width: K.s2),
                      Expanded(
                        child: _TypeTile(
                          type,
                          selected: _selectedType == type,
                          onTap: () => setState(() => _selectedType = type),
                        ),
                      ),
                    ],
                  ],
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
                  if (partnerName != null) ...[
                    const SizedBox(height: K.s1),
                    Text('$partnerName is already in.', style: K.small),
                  ],
                ],
                if (widget.app.linked) ...[
                  const SizedBox(height: K.s2),
                  const SectionTitle('Who can see it'),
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: K.s3,
                      vertical: K.s2,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SwitchListTile.adaptive(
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

class _TypeTile extends StatelessWidget {
  const _TypeTile(this.type, {required this.selected, required this.onTap});
  final ListType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = selected ? K.onTint : K.text;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? context.tint : K.soft,
        borderRadius: BorderRadius.circular(K.rMd),
        child: PressInk(
          borderRadius: BorderRadius.circular(K.rMd),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: K.s4),
            child: Column(
              children: [
                Icon(
                  type == ListType.shopping
                      ? Icons.shopping_cart_rounded
                      : Icons.call_split_rounded,
                  color: ink,
                  size: 28,
                ),
                const SizedBox(height: 6),
                Text(
                  type == ListType.shopping ? 'Shopping' : 'Split',
                  style: K.title.copyWith(color: ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
