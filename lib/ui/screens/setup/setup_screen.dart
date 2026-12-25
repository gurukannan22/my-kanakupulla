import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/account_credit.dart';
import '../../../domain/bank_details.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/first_setup.dart';
import '../../../domain/ledger.dart';
import '../../common/amount_field.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/chosen_account.dart';
import '../../common/creation_fields.dart';
import '../../common/form_page.dart';
import '../../common/glass_press.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/row_inset.dart';
import '../../common/section_title.dart';
import '../../common/soft_button.dart';
import '../../common/sub_page.dart';
import '../../common/tick_mark.dart';
import '../../theme.dart';
import '../payment_popup/payment_popup_screen.dart';
import 'add_records_sheet.dart';

enum _Step { banks, cards, balances, records }

/// Sets up a new book: tick banks, tick cards, type what each one holds.
/// Nothing is saved until the balances step, and every step can be skipped.
class SetupScreen extends ConsumerStatefulWidget {
  const SetupScreen({super.key});

  @override
  ConsumerState<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends ConsumerState<SetupScreen> {
  final _form = GlobalKey<FormState>();
  final _query = TextEditingController();
  final _banks = <String>{};
  final _cards = <String, CatalogueCard>{};
  final _amounts = <String, TextEditingController>{};
  _Step _step = _Step.banks;
  int _saved = 0;

  bool get _hasTicks => _banks.isNotEmpty || _cards.isNotEmpty;

  @override
  void dispose() {
    _query.dispose();
    for (final amount in _amounts.values) {
      amount.dispose();
    }
    super.dispose();
  }

  void _go(_Step step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _query.clear();
      _step = step;
    });
  }

  void _next() => _go(switch (_step) {
    _Step.banks => _Step.cards,
    _Step.cards => _hasTicks ? _Step.balances : _Step.records,
    _ => _Step.records,
  });

  /// Skipping leaves out what this step ticked.
  void _skip() {
    if (_step == _Step.banks) _banks.clear();
    if (_step == _Step.cards) _cards.clear();
    _next();
  }

  Future<void> _back() async {
    if (_step == _Step.cards) return _go(_Step.banks);
    if (_step == _Step.balances) return _go(_Step.cards);
    if (_step == _Step.banks && _hasTicks && !await confirmDiscard(context)) {
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  TextEditingController _amount(String key) =>
      _amounts.putIfAbsent(key, TextEditingController.new);

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final app = ref.read(bookControllerProvider);
    int paise(String key) => optionalRupees(_amount(key).text) ?? 0;
    var added = 0;
    for (final bank in _banks) {
      final saved = app.addAccount(
        LedgerAccount(
          id: newFormId('a'),
          name: bank,
          kind: AccountKind.asset,
          ownerId: 'me',
          visibility: Visibility.private,
          openingPaise: paise('bank:$bank'),
          icon: 'bank',
          bankDetails: BankDetails(bankName: bank),
        ),
      );
      if (saved) added++;
    }
    for (final MapEntry(:key, value: card) in _cards.entries) {
      final saved = app.addAccount(
        LedgerAccount(
          id: newFormId('a'),
          name: card.name,
          kind: AccountKind.liability,
          ownerId: 'me',
          visibility: Visibility.private,
          openingPaise: -paise('card:$key'),
          icon: 'card',
          cardDetails: CardDetails(
            providerBank: card.bank,
            catalogueCard: card.name == '${card.bank} card' ? null : card.name,
            coBrand: inferCardCoBrand(card.name),
          ),
        ),
      );
      if (saved) added++;
    }
    _banks.clear();
    _cards.clear();
    _saved = added;
    _go(_Step.records);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == _Step.records || (_step == _Step.banks && !_hasTicks),
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _back();
    },
    child: KeyedSubtree(
      key: ValueKey(_step),
      child: switch (_step) {
        _Step.banks => _pickBanks(),
        _Step.cards => _pickCards(),
        _Step.balances => _balances(),
        _Step.records => _records(),
      },
    ),
  );

  Widget _buttons({required VoidCallback onNext, String next = 'Next'}) => Row(
    children: [
      Expanded(
        flex: 2,
        child: SoftButton(onPressed: _skip, label: 'Skip'),
      ),
      const SizedBox(width: K.s2),
      Expanded(
        flex: 3,
        child: FilledButton(onPressed: onNext, child: Text(next)),
      ),
    ],
  );

  Widget _search(String hint) => Padding(
    padding: const EdgeInsets.only(bottom: K.s3),
    child: TextField(
      controller: _query,
      onChanged: (_) => setState(() {}),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: const Icon(Icons.search_rounded),
      ),
    ),
  );

  String _count(int count, String one, String many) =>
      count == 0 ? 'Next' : 'Next · $count ${count == 1 ? one : many}';

  Widget _pickBanks() {
    final app = ref.watch(bookStateProvider).controller;
    final had = {
      for (final a in app.activeAccounts)
        if (a.icon == 'bank') a.bankDetails?.bankName ?? a.name,
    };
    final banks = setupBanks(_query.text.trim());
    return SubPage(
      title: 'Your banks',
      subtitle: 'Step 1 of 3. Tick the banks you use.',
      bottom: _buttons(
        onNext: _next,
        next: _count(_banks.length, 'bank', 'banks'),
      ),
      children: [
        _search('Search banks'),
        if (banks.isEmpty) const _NothingFound('Add it later from Accounts.'),
        for (final bank in banks)
          _TickRow(
            key: ValueKey(bank),
            leading: BankLogo(bank, size: 40),
            title: bank,
            ticked: _banks.contains(bank),
            added: had.contains(bank),
            onTap: () => setState(() {
              if (!_banks.remove(bank)) _banks.add(bank);
            }),
          ),
      ],
    );
  }

  Widget _pickCards() {
    final app = ref.watch(bookStateProvider).controller;
    final had = {
      for (final a in app.activeAccounts)
        if (isCreditCardAccount(a)) a.cardDetails?.catalogueCard ?? a.name,
    };
    final mine = {
      ..._banks,
      for (final a in app.activeAccounts)
        if (a.icon == 'bank') ?a.bankDetails?.bankName,
    };
    final cards = setupCards(
      ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty,
      mine,
      _query.text.trim(),
    );
    return SubPage(
      title: 'Your credit cards',
      subtitle: 'Step 2 of 3. Tick the cards you use.',
      bottom: _buttons(
        onNext: _next,
        next: _count(_cards.length, 'card', 'cards'),
      ),
      children: [
        _search('Search cards'),
        if (cards.isEmpty) const _NothingFound('Add it later from Accounts.'),
        for (final card in cards)
          _TickRow(
            key: ValueKey('${card.bank} ${card.name}'),
            leading: CardArtwork(
              card,
              width: 56,
              fallback: BankLogo(card.bank, size: 36),
            ),
            title: card.name,
            subtitle: card.name == '${card.bank} card'
                ? 'If yours is not in the list'
                : card.bank,
            ticked: _cards.containsKey('${card.bank} ${card.name}'),
            added: had.contains(card.name),
            onTap: () => setState(() {
              final key = '${card.bank} ${card.name}';
              if (_cards.remove(key) == null) _cards[key] = card;
            }),
          ),
      ],
    );
  }

  Widget _balances() {
    Widget field(String key, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AmountField(
        key: ValueKey(key),
        controller: _amount(key),
        labelText: label,
        validator: (v) => optionalRupees(v ?? '') == null
            ? 'Enter an amount like 2500 or 99.50'
            : null,
      ),
    );
    final count = _banks.length + _cards.length;
    return Form(
      key: _form,
      child: SubPage(
        title: 'What they hold now',
        subtitle: 'Step 3 of 3. Leave one empty to start at ₹0.',
        bottom: FilledButton(
          onPressed: _save,
          child: Text(count == 1 ? 'Add 1 account' : 'Add $count accounts'),
        ),
        children: [
          if (_banks.isNotEmpty) ...[
            const SectionTitle('Balance in the bank'),
            const SizedBox(height: K.s2),
            for (final bank in _banks) field('bank:$bank', bank),
          ],
          if (_cards.isNotEmpty) ...[
            const SectionTitle('Owed on each card'),
            const SizedBox(height: K.s2),
            for (final MapEntry(:key, value: card) in _cards.entries)
              field('card:$key', card.name),
          ],
        ],
      ),
    );
  }

  Widget _records() => SubPage(
    title: _saved == 0 ? 'Add your records' : 'Accounts added',
    subtitle: _saved == 0
        ? 'Bring in what you already have, or start fresh.'
        : '$_saved account${_saved == 1 ? '' : 's'} added. '
              'Bring in earlier records, or start fresh.',
    bottom: FilledButton(
      onPressed: () => Navigator.pop(context),
      child: const Text('Done'),
    ),
    children: [
      const AddRecordsRows(),
      MenuRow(
        icon: Icons.bolt_rounded,
        color: const Color(0xffb26a1f),
        title: 'Payment pop-up',
        subtitle: 'Asks for the category right after you pay',
        onTap: () => pushPage(context, const PaymentPopupScreen()),
      ),
    ],
  );
}

class _NothingFound extends StatelessWidget {
  const _NothingFound(this.hint);
  final String hint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: K.rowPad, vertical: K.s4),
    child: Text('Nothing found. $hint', style: K.body),
  );
}

/// One bank or card to tick.
class _TickRow extends StatelessWidget {
  const _TickRow({
    super.key,
    required this.leading,
    required this.title,
    required this.ticked,
    required this.added,
    required this.onTap,
    this.subtitle,
  });
  final Widget leading;
  final String title;
  final String? subtitle;
  final bool ticked, added;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final note = added ? 'Already added' : subtitle;
    return MergeSemantics(
      child: Semantics(
        checked: ticked || added,
        enabled: !added,
        child: GlassPress(
          onTap: added ? null : onTap,
          haptic: true,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: RowInset.of(context),
                vertical: K.s2,
              ),
              child: Row(
                children: [
                  SizedBox(width: 56, child: Center(child: leading)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: K.title),
                        if (note != null) Text(note, style: K.small),
                      ],
                    ),
                  ),
                  const SizedBox(width: K.s2),
                  TickMark(
                    ticked: ticked || added,
                    color: added ? K.muted : null,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
