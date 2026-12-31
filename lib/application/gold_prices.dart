import '../domain/gold_price.dart';

/// How long a price is good enough before a new one is read.
const goldPriceAge = Duration(hours: 1);

/// Reads today's price of gold. The request carries nothing about the owner.
abstract interface class GoldPrices {
  /// Throws when no usable price can be read, for example with no internet.
  Future<GoldPrice> latest();
}
