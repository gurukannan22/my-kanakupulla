part of 'bank_fields.dart';

/// Whether [name] is listed, rather than typed by the owner.
bool isKnownBank(String name) => _allBanks.contains(name);

final _allBanks = {
  for (final group in indianBanks.values) ...group,
  ...loanLenders,
  for (final platform in digitalGoldPlatforms) platform.name,
};

/// Starts the value [showBankPicker] returns when the owner wants to type a
/// bank's name; any search text follows it.
const otherBank = '\u0000other';

const _addedByPeople = 'Added by people';
const _allSections = 'All';

/// The kinds of shared provider a picker [product] lists.
Set<ProviderKind> _sharedKinds(String product) => switch (product) {
  'digital-gold' => {ProviderKind.digitalGold},
  'loan' || 'gold' => {ProviderKind.bank, ProviderKind.lender},
  _ => {ProviderKind.bank},
};

Future<String?> showBankPicker(
  BuildContext context, {
  String? selected,
  bool lenders = false,
  String product = 'bank',
}) => showModalBottomSheet<String>(
  context: context,
  sheetAnimationStyle: sheetStyleOf(context),
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _BankPicker(
    selected: selected,
    lenders: lenders,
    product: lenders ? 'gold' : product,
  ),
);

class _BankPicker extends ConsumerStatefulWidget {
  const _BankPicker({
    this.selected,
    required this.lenders,
    required this.product,
  });
  final String product;
  final bool lenders;
  final String? selected;
  @override
  ConsumerState<_BankPicker> createState() => _BankPickerState();
}

class _BankPickerState extends ConsumerState<_BankPicker> {
  String _query = '';
  String _section = _allSections;

  @override
  Widget build(BuildContext context) {
    final q = bankSlug(_query).replaceAll('-', '');
    final gold = widget.product == 'digital-gold';
    final providers = gold
        ? groupProviders(digitalGoldPlatforms)
        : widget.lenders
        ? {'Gold loan lenders': goldLoanLenders}
        : widget.product == 'loan'
        ? groupProviders(privateLenders)
        : const <String, List<FinanceProvider>>{};
    final shared = newSharedProviders(
      ref.watch(sharedProvidersProvider).value ?? const [],
      _sharedKinds(widget.product),
      {..._allBanks},
    );
    final all = <String, List<String>>{
      if (!gold) ...indianBanks,
      for (final MapEntry(key: group, value: list) in providers.entries)
        group: [for (final provider in list) provider.name],
    };
    for (final provider in shared) {
      final group = switch (provider.category) {
        final category? when all.containsKey(category) => category,
        _ => _addedByPeople,
      };
      all[group] = [...?all[group], provider.name];
    }
    final pending = {
      for (final provider in shared)
        if (provider.pending) provider.name,
    };
    // Loans mix banks with other lenders, so all banks share one chip there.
    final mixed = providers.isNotEmpty && !gold;
    String section(String group) => mixed && indianBanks.containsKey(group)
        ? 'Banks'
        : providerSection(group);
    final sections = [
      _allSections,
      ...{for (final group in all.keys) section(group)},
    ];
    final chosen = sections.contains(_section) ? _section : _allSections;
    final groups = [
      for (final MapEntry(key: group, value: banks) in all.entries)
        if (chosen == _allSections || section(group) == chosen)
          (
            group,
            [
              for (final bank in banks)
                if (bankSlug(bank).replaceAll('-', '').contains(q)) bank,
            ],
          ),
    ].where((group) => group.$2.isNotEmpty);
    return PickerSheetScaffold(
      heightFactor: 0.85,
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: K.s3),
        children: [
          for (final (group, banks) in groups) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                group,
                style: K.small.copyWith(
                  color: K.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            for (final bank in banks)
              ListTile(
                leading: ProductBadge.forType(
                  widget.product,
                  bank: bank,
                  size: 36,
                  cornerMarker: false,
                ),
                title: Text(bank),
                subtitle: switch (pending.contains(bank)
                    ? 'Waiting for review · only you see it'
                    : financeProviderNote(bank)) {
                  final note? when note.isNotEmpty => Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.small.copyWith(color: K.muted),
                  ),
                  _ => null,
                },
                // The type sits at the right end, with the check in
                // its own fixed column so rows line up.
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TypeMarker(widget.product),
                    const SizedBox(width: K.s2),
                    SizedBox.square(
                      dimension: 20,
                      child: bank == widget.selected
                          ? Icon(
                              Icons.check_rounded,
                              color: K.positive,
                              size: 20,
                            )
                          : null,
                    ),
                  ],
                ),
                onTap: () => Navigator.pop(context, bank),
              ),
          ],
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                _query.trim().isEmpty
                    ? 'Nothing listed here yet.'
                    : gold
                    ? 'No platform matches "${_query.trim()}".'
                    : 'No bank matches "${_query.trim()}".',
                style: K.body.copyWith(color: K.muted),
              ),
            ),
          const Divider(height: 24),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(
              gold
                  ? 'Other platform'
                  : widget.lenders || widget.product == 'loan'
                  ? 'Other lender'
                  : 'Other bank',
            ),
            subtitle: Text(
              _query.trim().isEmpty
                  ? (gold
                        ? 'Type the platform’s name'
                        : widget.lenders || widget.product == 'loan'
                        ? 'Type the lender’s name'
                        : 'Type your bank’s name')
                  : 'Use "${_query.trim()}"',
            ),
            onTap: () => Navigator.pop(context, '$otherBank$_query'),
          ),
        ],
      ),
      bottomDock: PickerBottomDock(
        chips: sections.length > 2
            ? PickerCategoryChips(
                key: const ValueKey('provider-sections'),
                sections: sections,
                selected: chosen,
                onSelected: (value) => setState(() => _section = value),
              )
            : null,
        searchField: PickerSearchField(
          key: const ValueKey('bank-picker-search'),
          hintText: gold
              ? 'Search gold platforms'
              : widget.lenders || widget.product == 'loan'
              ? 'Search banks and lenders'
              : 'Search banks',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
    );
  }
}
