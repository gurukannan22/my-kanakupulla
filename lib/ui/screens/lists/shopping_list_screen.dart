import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/lists.dart';
import '../../../domain/money.dart';
import '../../common/account_identity.dart';
import '../../common/amount_field.dart';
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/confirm_removal.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
import '../../common/notice.dart';
import '../../common/pill_choices.dart';
import '../../common/push_page.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';

class ShoppingListScreen extends ConsumerStatefulWidget {
  const ShoppingListScreen({super.key, required this.listId});

  final String listId;

  @override
  ConsumerState<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends ConsumerState<ShoppingListScreen> {
  Future<void> _openItemSheet(AppController app, {ListItem? existing}) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) =>
          _ItemFormSheet(app: app, listId: widget.listId, existing: existing),
    );
  }

  Future<void> _openBillTotalSheet(
    AppController app,
    AppList list,
    List<ListItem> items,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _BillTotalSheet(
        app: app,
        list: list,
        pickedEst: shoppingEstimatedPickedTotal(items),
      ),
    );
  }

  Future<void> _openSaveExpenseSheet(
    AppController app,
    AppList list,
    List<ListItem> items,
  ) async {
    final accounts = app.paymentAccountsFor(list.workspaceId, paying: true);
    if (accounts.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Create an account first.')));
      return;
    }

    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _SaveExpenseSheet(app: app, list: list, items: items),
    );
    if (result != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result ? 'Saved as two split expenses.' : 'Saved as expense.',
          ),
        ),
      );
    }
  }

  Future<void> _rollOverUnfound(AppController app, AppList list) async {
    final created = app.rollOverShoppingUnfound(sourceListId: list.id);
    if (created == null || !mounted) return;
    await pushPage(context, ShoppingListScreen(listId: created.id));
  }

  Future<void> _renameList(AppController app, AppList list) async {
    final updated = await showDialog<String>(
      context: context,
      builder: (_) => _RenameListDialog(initialName: list.name),
    );
    if (updated != null) {
      app.saveAppList(list.copyWith(name: updated, updatedAt: DateTime.now()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final list = app.listById(widget.listId);
    if (list == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Shopping list')),
        body: const EmptyState(
          title: 'List not found',
          message: 'This list may have been removed.',
        ),
      );
    }
    final items = app.itemsForList(list.id);
    final pickedEst = shoppingEstimatedPickedTotal(items);
    final plannedEst = shoppingEstimatedPlannedTotal(items);
    final unfound = shoppingUnfoundItems(items);
    final gap = list.billTotalPaise == null
        ? null
        : shoppingBillGapPaise(list.billTotalPaise!, items);
    String fmt(int paise, {bool signed = false}) =>
        app.showBalance ? money(paise, signed: signed) : K.masked;

    return Scaffold(
      appBar: AppBar(
        title: Text(list.name),
        actions: [
          if (list.isTogether)
            Padding(
              padding: const EdgeInsets.only(right: K.s1),
              child: Center(child: KBadge('Together', tone: K.blue)),
            ),
          IconButton(
            tooltip: 'Add item',
            onPressed: () => _openItemSheet(app),
            icon: const Icon(Icons.add_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'More options',
            onSelected: (action) async {
              switch (action) {
                case 'rename':
                  await _renameList(app, list);
                case 'mark_all':
                  for (final item in items) {
                    if (!item.isPicked && !item.isNotFound) {
                      app.setShoppingItemState(
                        list.id,
                        item.id,
                        ShoppingItemState.picked,
                      );
                    }
                  }
                case 'rollover':
                  await _rollOverUnfound(app, list);
                case 'archive':
                  app.archiveAppList(list.id, archived: !list.isArchived);
                case 'delete':
                  final navigator = Navigator.of(context);
                  final confirmed = await confirmRemoval(
                    context,
                    title: 'Delete “${list.name}”?',
                    message: 'This removes the list and its items. Linked records stay in your book.',
                  );
                  if (!confirmed || !mounted) return;
                  app.deleteAppList(list.id);
                  navigator.pop();
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'rename', child: Text('Rename')),
              if (items.any((i) => !i.isPicked && !i.isNotFound))
                const PopupMenuItem(
                  value: 'mark_all',
                  child: Text('Mark all picked'),
                ),
              if (unfound.isNotEmpty)
                PopupMenuItem(
                  value: 'rollover',
                  child: Text('Roll over ${unfound.length} unfound'),
                ),
              PopupMenuItem(
                value: 'archive',
                child: Text(list.isArchived ? 'Restore' : 'Archive'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact =
              MediaQuery.textScalerOf(context).scale(14) > 20 ||
              constraints.maxHeight < 460;
          final footer = _ShoppingFooter(
            list: list,
            pickedEstText: fmt(pickedEst),
            plannedEstText: fmt(plannedEst),
            billTotalText: list.billTotalPaise == null
                ? null
                : fmt(list.billTotalPaise!),
            gapPaise: gap,
            gapText: gap == null
                ? null
                : gap == 0
                ? 'Matches estimate'
                : gap > 0
                ? '${fmt(gap, signed: true)} over est.'
                : '${fmt(gap, signed: true)} under est.',
            unfoundCount: unfound.length,
            hasItems: items.isNotEmpty,
            onEditBill: () => _openBillTotalSheet(app, list, items),
            onSaveExpense: () => _openSaveExpenseSheet(app, list, items),
            onRollOver: () => _rollOverUnfound(app, list),
          );
          return Column(
            children: [
              if (items.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(K.s4, K.s2, K.s4, K.s2),
                  decoration: BoxDecoration(
                    color: K.surface,
                    border: Border(bottom: BorderSide(color: K.divider)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: K.s3,
                        runSpacing: K.s1,
                        children: [
                          Text(
                            '${items.where((i) => i.isPicked).length} of ${items.length} picked',
                            style: K.small.copyWith(
                              fontWeight: FontWeight.w600,
                              color: K.text,
                            ),
                          ),
                          if (unfound.isNotEmpty)
                            Text(
                              '${unfound.length} not found',
                              style: K.small.copyWith(color: K.badgeAmber.fg),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(K.rBar),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          value:
                              items.where((i) => i.isPicked).length /
                              items.length,
                          backgroundColor: K.track,
                          color: K.positive,
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.all(K.s5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const EmptyState(
                              title: 'Empty shopping list',
                              message: 'Add items with quantity, unit, and optional MRP estimate.',
                            ),
                            const SizedBox(height: K.s4),
                            FilledButton.icon(
                              onPressed: () => _openItemSheet(app),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add item'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          K.s4,
                          K.s3,
                          K.s4,
                          K.s4,
                        ),
                        itemCount: items.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: K.s2),
                        itemBuilder: (_, index) {
                          final item = items[index];
                          return _ShoppingItemTile(
                            item: item,
                            showBalance: app.showBalance,
                            onTogglePicked: () {
                              HapticFeedback.selectionClick();
                              app.setShoppingItemState(
                                list.id,
                                item.id,
                                item.isPicked
                                    ? ShoppingItemState.pending
                                    : ShoppingItemState.picked,
                              );
                            },
                            onToggleNotFound: () {
                              HapticFeedback.selectionClick();
                              app.setShoppingItemState(
                                list.id,
                                item.id,
                                item.isNotFound
                                    ? ShoppingItemState.pending
                                    : ShoppingItemState.notFound,
                              );
                            },
                            onEdit: () => _openItemSheet(app, existing: item),
                            onDelete: () async {
                              final confirmed = await confirmRemoval(
                                context,
                                title: 'Remove “${item.name}”?',
                              );
                              if (confirmed && mounted) {
                                app.removeListItem(list.id, item.id);
                              }
                            },
                          );
                        },
                      ),
              ),
              if (compact)
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: constraints.maxHeight * .45,
                  ),
                  child: SingleChildScrollView(child: footer),
                )
              else
                footer,
            ],
          );
        },
      ),
    );
  }
}

class _ShoppingItemTile extends StatelessWidget {
  const _ShoppingItemTile({
    required this.item,
    required this.showBalance,
    required this.onTogglePicked,
    required this.onToggleNotFound,
    required this.onEdit,
    required this.onDelete,
  });

  final ListItem item;
  final bool showBalance;
  final VoidCallback onTogglePicked;
  final VoidCallback onToggleNotFound;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      item.quantityWithUnit,
      if (item.effectiveEstimatedPaise > 0)
        'Est. ${showBalance ? money(item.effectiveEstimatedPaise) : K.masked}',
      if (item.carriedFromListId != null) 'Carried over',
    ];
    return KCard(
      padding: const EdgeInsets.symmetric(horizontal: K.s2, vertical: K.s1),
      borderColor: item.isNotFound
          ? K.badgeAmber.fg.withValues(alpha: 0.4)
          : K.border,
      child: Row(
        children: [
          IconButton(
            tooltip: item.isPicked ? 'Mark pending' : 'Mark picked',
            onPressed: onTogglePicked,
            icon: Icon(
              item.isPicked
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: item.isPicked ? K.positive : K.muted,
            ),
          ),
          Expanded(
            child: InkWell(
              onTap: onEdit,
              borderRadius: BorderRadius.circular(K.rSm),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: K.s2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: K.bodyStrong.copyWith(
                        decoration: item.isPicked
                            ? TextDecoration.lineThrough
                            : null,
                        color: item.isPicked || item.isNotFound
                            ? K.muted
                            : K.text,
                      ),
                    ),
                    if (item.isNotFound) ...[
                      const SizedBox(height: K.s1),
                      KBadge('Not found', tone: K.badgeAmber),
                    ],
                    const SizedBox(height: K.s1),
                    Text(details.join(' · '), style: K.small),
                  ],
                ),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Item options',
            onSelected: (action) {
              if (action == 'edit') onEdit();
              if (action == 'availability') onToggleNotFound();
              if (action == 'remove') onDelete();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Edit item')),
              PopupMenuItem(
                value: 'availability',
                child: Text(
                  item.isNotFound ? 'Clear not found' : 'Mark not found',
                ),
              ),
              const PopupMenuItem(value: 'remove', child: Text('Remove item')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShoppingFooter extends StatelessWidget {
  const _ShoppingFooter({
    required this.list,
    required this.pickedEstText,
    required this.plannedEstText,
    required this.billTotalText,
    required this.gapPaise,
    required this.gapText,
    required this.unfoundCount,
    required this.hasItems,
    required this.onEditBill,
    required this.onSaveExpense,
    required this.onRollOver,
  });

  final AppList list;
  final String pickedEstText;
  final String plannedEstText;
  final String? billTotalText;
  final int? gapPaise;
  final String? gapText;
  final int unfoundCount;
  final bool hasItems;
  final VoidCallback onEditBill;
  final VoidCallback onSaveExpense;
  final VoidCallback onRollOver;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: K.surface,
      border: Border(top: BorderSide(color: K.divider)),
    ),
    padding: const EdgeInsets.fromLTRB(K.s4, K.s3, K.s4, K.s4),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: K.s3,
            runSpacing: K.s1,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Picked est. $pickedEstText', style: K.small),
                  Text('Planned $plannedEstText', style: K.label),
                ],
              ),
              TextButton(
                onPressed: list.hasLinkedPurchase ? null : onEditBill,
                child: Text(
                  billTotalText == null
                      ? 'Add bill total'
                      : 'Bill $billTotalText',
                ),
              ),
            ],
          ),
          if (gapText != null && gapPaise != null) ...[
            const SizedBox(height: K.s1),
            Align(
              alignment: Alignment.centerLeft,
              child: KBadge(
                gapText!,
                tone: gapPaise! > 0 ? K.badgeAmber : K.badgeGreen,
              ),
            ),
          ],
          if (unfoundCount > 0) ...[
            const SizedBox(height: K.s2),
            OutlinedButton.icon(
              onPressed: onRollOver,
              icon: const Icon(Icons.move_down_rounded, size: 18),
              label: Text('Roll over $unfoundCount unfound'),
            ),
          ],
          const SizedBox(height: K.s2),
          if (list.hasLinkedPurchase)
            Notice(
              list.linkedTransactionIds.length > 1
                  ? 'Saved as 2 split expenses · ${billTotalText ?? ''}'
                  : 'Saved as expense · ${billTotalText ?? ''}',
              tone: K.badgeGreen,
            )
          else
            FilledButton(
              onPressed: hasItems || list.billTotalPaise != null
                  ? onSaveExpense
                  : null,
              child: const Text('Save as expense'),
            ),
        ],
      ),
    ),
  );
}

String _paiseToEditable(int paise) {
  final rupees = paise ~/ 100;
  final rem = paise % 100;
  return rem == 0 ? '$rupees' : '$rupees.${rem.toString().padLeft(2, '0')}';
}

class _ItemFormSheet extends StatefulWidget {
  const _ItemFormSheet({
    required this.app,
    required this.listId,
    this.existing,
  });

  final AppController app;
  final String listId;
  final ListItem? existing;

  @override
  State<_ItemFormSheet> createState() => _ItemFormSheetState();
}

class _ItemFormSheetState extends State<_ItemFormSheet> {
  static const _unitChips = ['pcs', 'kg', 'g', 'L', 'ml', 'pack'];

  late final TextEditingController _name;
  late final TextEditingController _qty;
  late final TextEditingController _unit;
  late final TextEditingController _estimate;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _name = TextEditingController(text: existing?.name ?? '');
    _qty = TextEditingController(
      text: existing == null ? '1' : existing.quantityDisplay,
    );
    _unit = TextEditingController(text: existing?.unit ?? '');
    _estimate = TextEditingController(
      text: existing != null && existing.estimatedPaise > 0
          ? _paiseToEditable(existing.estimatedPaise)
          : '',
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _unit.dispose();
    _estimate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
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
                Text(existing == null ? 'Add item' : 'Edit item', style: K.h2),
                const SizedBox(height: K.s4),
                TextFormField(
                  controller: _name,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Item',
                    hintText: 'Tomatoes, Milk, Filter coffee...',
                  ),
                  validator: (v) =>
                      (v ?? '').trim().isEmpty ? 'Enter an item name' : null,
                ),
                const SizedBox(height: K.s3),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _qty,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Quantity',
                        ),
                        validator: (v) =>
                            ListItem.parseQuantityMilli(v ?? '') == null
                            ? 'Positive number'
                            : null,
                      ),
                    ),
                    const SizedBox(width: K.s3),
                    Expanded(
                      child: TextFormField(
                        controller: _unit,
                        decoration: const InputDecoration(
                          labelText: 'Unit (optional)',
                          hintText: 'kg, g, pcs',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: K.s2),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final u in _unitChips)
                        Padding(
                          padding: const EdgeInsets.only(right: K.s1),
                          child: ActionChip(
                            label: Text(u),
                            onPressed: () => setState(() => _unit.text = u),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: K.s3),
                AmountField(
                  controller: _estimate,
                  labelText: 'MRP / Estimate (optional)',
                  validator: (v) {
                    final raw = (v ?? '').trim();
                    if (raw.isEmpty) return null;
                    return parseRupees(raw, allowZero: true) == null
                        ? 'Enter a valid amount'
                        : null;
                  },
                ),
                const SizedBox(height: K.s5),
                FilledButton(
                  onPressed: () {
                    if (!(_formKey.currentState?.validate() ?? false)) return;
                    final parsedQty =
                        ListItem.parseQuantityMilli(_qty.text) ?? 1000;
                    final estRaw = _estimate.text.trim();
                    final estPaise = estRaw.isEmpty
                        ? 0
                        : (parseRupees(estRaw, allowZero: true) ?? 0);
                    if (existing == null) {
                      widget.app.addShoppingItem(
                        listId: widget.listId,
                        name: _name.text,
                        quantityMilli: parsedQty,
                        unit: _unit.text,
                        estimatedPaise: estPaise,
                      );
                    } else {
                      widget.app.saveListItem(
                        existing.copyWith(
                          name: _name.text.trim(),
                          quantityMilli: parsedQty,
                          unit: _unit.text.trim(),
                          estimatedPaise: estPaise,
                          updatedAt: DateTime.now(),
                        ),
                      );
                    }
                    Navigator.pop(context);
                  },
                  child: Text(existing == null ? 'Add to list' : 'Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BillTotalSheet extends StatefulWidget {
  const _BillTotalSheet({
    required this.app,
    required this.list,
    required this.pickedEst,
  });

  final AppController app;
  final AppList list;
  final int pickedEst;

  @override
  State<_BillTotalSheet> createState() => _BillTotalSheetState();
}

class _BillTotalSheetState extends State<_BillTotalSheet> {
  late final TextEditingController _controller;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final initial = widget.list.billTotalPaise ?? widget.pickedEst;
    _controller = TextEditingController(
      text: initial > 0 ? _paiseToEditable(initial) : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.only(
        left: K.s5,
        right: K.s5,
        bottom: MediaQuery.viewInsetsOf(context).bottom + K.s5,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Bill total', style: K.h2),
            const SizedBox(height: K.s2),
            if (widget.pickedEst > 0)
              Text(
                'Picked estimate: ${money(widget.pickedEst)}',
                style: K.small,
              ),
            const SizedBox(height: K.s4),
            AmountField(
              controller: _controller,
              labelText: 'Actual bill total',
              autofocus: true,
              validator: (v) {
                final raw = (v ?? '').trim();
                if (raw.isEmpty) return null;
                return parseRupees(raw, allowZero: true) == null
                    ? 'Enter a valid amount'
                    : null;
              },
            ),
            const SizedBox(height: K.s5),
            FilledButton(
              onPressed: () {
                if (!(_formKey.currentState?.validate() ?? false)) return;
                final raw = _controller.text.trim();
                final paise = raw.isEmpty
                    ? null
                    : parseRupees(raw, allowZero: true);
                widget.app.updateShoppingBillTotal(widget.list.id, paise);
                Navigator.pop(context);
              },
              child: const Text('Update bill total'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SaveExpenseSheet extends StatefulWidget {
  const _SaveExpenseSheet({
    required this.app,
    required this.list,
    required this.items,
  });

  final AppController app;
  final AppList list;
  final List<ListItem> items;

  @override
  State<_SaveExpenseSheet> createState() => _SaveExpenseSheetState();
}

class _SaveExpenseSheetState extends State<_SaveExpenseSheet> {
  static const _categories = [
    'Groceries',
    'Home',
    'Dining out',
    'Health',
    'Other',
  ];

  var _splitMode = false;
  var _date = DateTime.now();
  var _category = _categories.first;
  late String _firstAccountId;
  late String _secondAccountId;
  late final TextEditingController _totalController;
  late final TextEditingController _partOneController;
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    final accounts = widget.app
        .paymentAccountsFor(widget.list.workspaceId, paying: true)
        .toList();
    _firstAccountId = accounts.first.id;
    _secondAccountId = accounts.length > 1 ? accounts[1].id : accounts.first.id;
    final defaultTotal =
        widget.list.billTotalPaise ??
        (shoppingEstimatedPickedTotal(widget.items) > 0
            ? shoppingEstimatedPickedTotal(widget.items)
            : shoppingEstimatedPlannedTotal(widget.items));
    _totalController = TextEditingController(
      text: defaultTotal > 0 ? _paiseToEditable(defaultTotal) : '',
    );
    _partOneController = TextEditingController(
      text: defaultTotal > 100 ? _paiseToEditable(defaultTotal ~/ 2) : '',
    );
  }

  @override
  void dispose() {
    _totalController.dispose();
    _partOneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accounts = widget.app
        .paymentAccountsFor(widget.list.workspaceId, paying: true)
        .toList();
    final totalPaise = parseRupees(_totalController.text) ?? 0;
    final partOnePaise = parseRupees(_partOneController.text) ?? 0;
    final partTwoPaise = totalPaise - partOnePaise;
    final canSplitMethods = accounts.length >= 2;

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
                Text('Save as expense', style: K.h2),
                const SizedBox(height: K.s3),
                PillChoices(
                  options: [
                    'One expense',
                    if (canSplitMethods) 'Split payment',
                  ],
                  selected: _splitMode ? 'Split payment' : 'One expense',
                  onSelected: (choice) => setState(() {
                    _splitMode = choice == 'Split payment';
                    if (_splitMode && _firstAccountId == _secondAccountId) {
                      _secondAccountId = accounts
                          .firstWhere((a) => a.id != _firstAccountId)
                          .id;
                    }
                  }),
                ),
                const SizedBox(height: K.s4),
                AmountField(
                  controller: _totalController,
                  labelText: 'Total bill',
                  onChanged: (_) => setState(() {}),
                  validator: positiveRupees('Enter the bill total'),
                ),
                const SizedBox(height: K.s3),
                if (!_splitMode)
                  SheetSelectField<String>(
                    value: _firstAccountId,
                    labelText: 'Paid from',
                    options: [
                      for (final a in accounts)
                        SheetSelectOption(
                          value: a.id,
                          label: a.name,
                          child: AccountLabel(a),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _firstAccountId = v);
                    },
                  )
                else ...[
                  SheetSelectField<String>(
                    value: _firstAccountId,
                    labelText: 'First payment method',
                    options: [
                      for (final a in accounts)
                        if (a.id != _secondAccountId)
                          SheetSelectOption(
                            value: a.id,
                            label: a.name,
                            child: AccountLabel(a),
                          ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _firstAccountId = v);
                    },
                  ),
                  const SizedBox(height: K.s3),
                  AmountField(
                    controller: _partOneController,
                    labelText: 'First method amount',
                    onChanged: (_) => setState(() {}),
                    validator: (v) {
                      final p = parseRupees(v ?? '');
                      if (p == null) return 'Enter a positive amount';
                      if (totalPaise > 0 && p >= totalPaise) {
                        return 'Must be less than total bill';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: K.s3),
                  SheetSelectField<String>(
                    value: _secondAccountId,
                    labelText: 'Second payment method',
                    options: [
                      for (final a in accounts)
                        if (a.id != _firstAccountId)
                          SheetSelectOption(
                            value: a.id,
                            label: a.name,
                            child: AccountLabel(a),
                          ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _secondAccountId = v);
                    },
                  ),
                  const SizedBox(height: K.s2),
                  Notice(
                    partTwoPaise > 0
                        ? 'Second payment amount: ${money(partTwoPaise)}'
                        : 'Second payment amount must be positive.',
                    tone: partTwoPaise > 0 ? K.notice : K.noticeWarn,
                  ),
                ],
                const SizedBox(height: K.s3),
                SheetSelectField<String>(
                  value: _category,
                  labelText: 'Category',
                  options: [
                    for (final c in _categories)
                      SheetSelectOption(value: c, label: c),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _category = v);
                  },
                ),
                const SizedBox(height: K.s3),
                CalendarDateField(
                  label: 'Date',
                  value: _date,
                  onSelected: (picked) => setState(() => _date = picked),
                ),
                const SizedBox(height: K.s5),
                FilledButton(
                  onPressed: () {
                    if (!(_formKey.currentState?.validate() ?? false)) return;
                    final total = parseRupees(_totalController.text);
                    if (total == null) return;
                    final ok = _splitMode
                        ? () {
                            final first = parseRupees(_partOneController.text);
                            if (first == null || first >= total) {
                              return false;
                            }
                            final split = splitShoppingBill(
                              totalPaise: total,
                              firstMethodPaise: first,
                            );
                            return widget.app.saveShoppingAsSplitPurchase(
                              listId: widget.list.id,
                              firstAccountId: _firstAccountId,
                              firstPaise: split.firstPaise,
                              secondAccountId: _secondAccountId,
                              secondPaise: split.secondPaise,
                              category: _category,
                              date: _date,
                            );
                          }()
                        : widget.app.saveShoppingAsSingleExpense(
                            listId: widget.list.id,
                            accountId: _firstAccountId,
                            amountPaise: total,
                            category: _category,
                            date: _date,
                          );
                    if (ok) Navigator.pop(context, _splitMode);
                  },
                  child: Text(
                    _splitMode ? 'Save 2 split expenses' : 'Save expense',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RenameListDialog extends StatefulWidget {
  const _RenameListDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameListDialog> createState() => _RenameListDialogState();
}

class _RenameListDialogState extends State<_RenameListDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename list'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'List name'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final next = _controller.text.trim();
          if (next.isNotEmpty) Navigator.pop(context, next);
        },
        child: const Text('Save'),
      ),
    ],
  );
}
