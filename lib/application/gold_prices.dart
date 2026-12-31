import '../domain/gold_price.dart';

/// Reads today's price of gold. The request carries nothing about the owner.
abstract interface class GoldPrices {
  /// Throws when no usable price can be read, for example with no internet.
  Future<GoldPrice> latest();
}
