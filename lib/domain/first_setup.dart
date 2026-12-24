import 'bank_details.dart';
import 'card_catalogue.dart';
import 'ledger.dart';

/// Banks most people have, shown first when setting up.
const commonBanks = [
  'State Bank of India',
  'HDFC Bank',
  'ICICI Bank',
  'Axis Bank',
  'Kotak Mahindra Bank',
  'Punjab National Bank',
  'Bank of Baroda',
  'Canara Bank',
  'Union Bank of India',
  'Indian Bank',
  'IndusInd Bank',
  'IDFC FIRST Bank',
];

/// Every bank with the common ones first, or those matching [query].
List<String> setupBanks([String query = '']) {
  final words = query.toLowerCase().split(' ')..removeWhere((w) => w.isEmpty);
  bool fits(String bank) {
    final initials = bank
        .split(' ')
        .map((w) => w.isEmpty ? '' : w[0])
        .join()
        .toLowerCase();
    // "SBI" finds State Bank of India.
    final short = initials.replaceAll('o', '');
    return words.every(
      (w) =>
          bank.toLowerCase().contains(w) ||
          initials.startsWith(w) ||
          short.startsWith(w),
    );
  }

  return {
    ...commonBanks,
    for (final group in indianBanks.values) ...group,
  }.where(fits).toList();
}

/// Cards to offer: those of the [banks] the owner ticked come first, each
/// followed by a plain card of that bank for one that is not in the list.
List<CatalogueCard> setupCards(
  CardCatalogue catalogue,
  Iterable<String> banks, [
  String query = '',
]) {
  final mine = banks.toSet();
  final words = query.toLowerCase().split(' ')..removeWhere((w) => w.isEmpty);
  return [
    for (final bank in mine) ...[
      ...catalogue.search(query, bank: bank),
      if (words.every('$bank card'.toLowerCase().contains))
        CatalogueCard(bank: bank, name: '$bank card'),
    ],
    for (final card in catalogue.search(query))
      if (!mine.contains(card.bank)) card,
  ];
}

/// What a new book still needs before it is useful.
typedef FirstSteps = ({bool bank, bool card, bool record});

FirstSteps firstSteps(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> records,
) => (
  bank: accounts.any((a) => a.icon == 'bank'),
  card: accounts.any(
    (a) => a.kind == AccountKind.liability && a.icon == 'card',
  ),
  record: records.isNotEmpty,
);

/// A book with this many records no longer needs a start guide.
const settledRecordCount = 10;

/// Whether Home should still show the first steps.
bool needsFirstSteps(FirstSteps steps, int recordCount) =>
    recordCount < settledRecordCount &&
    !(steps.bank && steps.card && steps.record);
