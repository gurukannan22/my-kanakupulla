import '../domain/finance_providers.dart';

/// Banks, lenders, gold platforms and cards that people add for everyone.
abstract interface class ProviderDirectory {
  /// Approved providers, plus the signed-in person's own pending ones.
  Future<List<SharedProvider>> load();

  /// Whether [suggest] can send; suggestions need a signed-in account.
  bool get canSuggest;

  /// Sends a suggestion for review. Throws [ProviderSuggestionError].
  Future<void> suggest(SharedProvider provider);
}

class ProviderSuggestionError implements Exception {
  const ProviderSuggestionError(this.message);
  final String message;
  @override
  String toString() => message;
}
