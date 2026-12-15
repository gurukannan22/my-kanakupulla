part of 'bank_fields.dart';

final _allBanks = {for (final group in indianBanks.values) ...group};

/// Starts the value [showBankPicker] returns when the owner wants to type a
/// bank's name; any search text follows it.
const otherBank = '\u0000other';

Future<String?> showBankPicker(
  BuildContext context, {
  String? selected,
  bool lenders = false,
  String product = 'bank',
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _BankPicker(
    selected: selected,
    lenders: lenders,
    product: lenders ? 'gold' : product,
  ),
);

class _BankPicker extends StatefulWidget {
  const _BankPicker({
    this.selected,
    required this.lenders,
    required this.product,
  });
  final String product;
  final bool lenders;
  final String? selected;
  @override
  State<_BankPicker> createState() => _BankPickerState();
}

class _BankPickerState extends State<_BankPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = bankSlug(_query).replaceAll('-', '');
    final groups = [
      for (final MapEntry(key: group, value: banks) in {
        ...indianBanks,
        if (widget.lenders)
          'Gold loan lenders': [
            'Muthoot FinCorp',
            'Muthoot Finance',
            'Manappuram Finance',
          ],
      }.entries)
        (
          group,
          [
            for (final bank in banks)
              if (bankSlug(bank).replaceAll('-', '').contains(q)) bank,
          ],
        ),
    ].where((group) => group.$2.isNotEmpty);
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: InputDecoration(
                hintText: widget.lenders
                    ? 'Search banks and lenders'
                    : 'Search banks',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
              ),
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
                      ),
                      title: Text(bank),
                      trailing: bank == widget.selected
                          ? Icon(Icons.check, color: K.positive)
                          : null,
                      onTap: () => Navigator.pop(context, bank),
                    ),
                ],
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No bank matches "${_query.trim()}".',
                      style: K.body.copyWith(color: K.muted),
                    ),
                  ),
                const Divider(height: 24),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: Text(widget.lenders ? 'Other lender' : 'Other bank'),
                  subtitle: Text(
                    _query.trim().isEmpty
                        ? (widget.lenders
                              ? 'Type the lender’s name'
                              : 'Type your bank’s name')
                        : 'Use "${_query.trim()}"',
                  ),
                  onTap: () => Navigator.pop(context, '$otherBank$_query'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
