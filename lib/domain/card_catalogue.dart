import 'dart:convert';

/// A known credit card: the issuing bank, its name and its face artwork.
class CatalogueCard {
  const CatalogueCard({
    required this.bank,
    required this.name,
    this.artworkUrl,
  });

  /// The bank's name as it appears in [indianBanks].
  final String bank;
  final String name;
  final String? artworkUrl;
}

/// The bundled list of credit cards offered when adding a card.
class CardCatalogue {
  const CardCatalogue(this.cards);

  /// Parses `assets/catalogue/credit_cards.json`; skips incomplete rows.
  factory CardCatalogue.parse(String source) {
    final json = jsonDecode(source);
    final rows = json is Map<String, Object?> ? json['cards'] : null;
    return CardCatalogue([
      if (rows is List)
        for (final row in rows)
          if (row case {'bank': final String bank, 'name': final String name}
              when bank.trim().isNotEmpty && name.trim().isNotEmpty)
            CatalogueCard(
              bank: bank.trim(),
              name: name.trim(),
              artworkUrl: switch (row['artwork']) {
                final String url when url.startsWith('https://') => url,
                _ => null,
              },
            ),
    ]);
  }

  static const empty = CardCatalogue([]);

  final List<CatalogueCard> cards;

  /// Cards matching [query] by name or bank, sorted by bank then name.
  ///
  /// A non-empty [bank] keeps only that bank's cards.
  List<CatalogueCard> search(String query, {String? bank}) {
    final words = query.toLowerCase().split(RegExp(r'\s+'))
      ..removeWhere((w) => w.isEmpty);
    final selected = bank?.trim().toLowerCase() ?? '';
    final matches = [
      for (final card in cards)
        if ((selected.isEmpty || card.bank.toLowerCase() == selected) &&
            words.every(
              (w) => '${card.name} ${card.bank}'.toLowerCase().contains(w),
            ))
          card,
    ];
    matches.sort((a, b) {
      final byIssuer = a.bank.compareTo(b.bank);
      return byIssuer != 0 ? byIssuer : a.name.compareTo(b.name);
    });
    return matches;
  }

  /// The catalogue card with exactly this [name], ignoring case.
  CatalogueCard? named(String name) {
    final key = name.trim().toLowerCase();
    if (key.isEmpty) return null;
    for (final card in cards) {
      if (card.name.toLowerCase() == key) return card;
    }
    return null;
  }

  /// Best-effort lookup for a card by saved [catalogueCard], exact [name], or
  /// an unambiguous single match under [bank] (or across all banks when the
  /// bank is missing or not in the list).
  CatalogueCard? match({
    required String name,
    String? bank,
    String? coBrand,
    String? catalogueCard,
  }) {
    if (catalogueCard != null) {
      if (named(catalogueCard) case final exact?) return exact;
    }
    if (named(name) case final exact?) return exact;

    // Narrow to the card's bank when it is known ("ICICI" finds "ICICI
    // Bank"); otherwise the name or co-brand must single out one card.
    final selectedBank = bank?.trim().toLowerCase() ?? '';
    final ofBank = selectedBank.isEmpty
        ? const <CatalogueCard>[]
        : cards.where((c) {
            final issuer = c.bank.toLowerCase();
            return issuer == selectedBank ||
                issuer.startsWith('$selectedBank ') ||
                selectedBank.startsWith('$issuer ');
          }).toList();
    final bankCards = ofBank.isEmpty ? cards : ofBank;
    if (bankCards.isEmpty) return null;

    const ignored = {'credit', 'card', 'bank'};
    List<String> wordsOf(String text) => text
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .split(' ')
        .where((w) => w.isNotEmpty && !ignored.contains(w))
        .toList();

    final queryWords = wordsOf(name);
    if (queryWords.isNotEmpty) {
      final joined = queryWords.join(' ');
      final exactCore = [
        for (final c in bankCards)
          if (wordsOf(c.name).join(' ') == joined) c,
      ];
      if (exactCore.length == 1) return exactCore.single;

      final matches = [
        for (final c in bankCards)
          if (queryWords.every(
            (w) => '${c.name} ${c.bank}'.toLowerCase().contains(w),
          ))
            c,
      ];
      if (matches.length == 1) return matches.single;
    }

    final brandWords = wordsOf(coBrand ?? '');
    if (brandWords.isNotEmpty) {
      final matches = [
        for (final c in bankCards)
          if (brandWords.every((w) => c.name.toLowerCase().contains(w))) c,
      ];
      if (matches.length == 1) return matches.single;
    }
    return null;
  }
}
