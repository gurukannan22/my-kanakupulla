import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../application/gold_prices.dart';
import '../domain/gold_price.dart';

/// The public buy and sell price of OroPocket, an Indian digital gold seller.
///
/// It is free, needs no key and is offered for showing in other apps:
/// https://blog.oropocket.com/free-gold-silver-price-api-india/ (read on
/// 31 December 2026). It allows ten requests a minute, asks to be named as a
/// buy or sell price and not as a market price, and promises no uptime.
class OroPocketGoldPrices implements GoldPrices {
  OroPocketGoldPrices({
    @visibleForTesting Future<String> Function()? read,
    @visibleForTesting DateTime Function()? now,
  }) : _read = read ?? _download,
       _now = now ?? DateTime.now;

  final Future<String> Function() _read;
  final DateTime Function() _now;

  static final _address = Uri.https('api.oropocket.com', '/public/prices');
  static const _maxBytes = 16 * 1024;
  static const _keep = Duration(minutes: 5);

  GoldPrice? _last;
  DateTime? _readAt;
  Future<GoldPrice>? _running;

  @override
  Future<GoldPrice> latest() {
    final last = _last, readAt = _readAt;
    if (last != null && readAt != null) {
      final age = _now().difference(readAt);
      if (!age.isNegative && age < _keep) return Future.value(last);
    }
    return _running ??= _fetch().whenComplete(() => _running = null);
  }

  Future<GoldPrice> _fetch() async {
    final price = goldPriceFrom(await _read(), _now());
    if (price == null) throw const FormatException('Unusable gold price');
    _last = price;
    _readAt = _now();
    return price;
  }

  static Future<String> _download() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await () async {
        final request = await client.getUrl(_address);
        // Any redirect would be to an address nobody checked.
        request.followRedirects = false;
        final response = await request.close();
        if (response.statusCode != 200) {
          throw HttpException('Gold price answered ${response.statusCode}');
        }
        final bytes = BytesBuilder(copy: false);
        await for (final part in response) {
          bytes.add(part);
          if (bytes.length > _maxBytes) {
            throw const HttpException('Gold price answer is too long');
          }
        }
        return utf8.decode(bytes.takeBytes());
      }().timeout(const Duration(seconds: 12));
    } finally {
      client.close(force: true);
    }
  }
}

/// Null unless [text] is a recent rupee price for a gram that makes sense.
@visibleForTesting
GoldPrice? goldPriceFrom(String text, DateTime now) {
  final Object? answer;
  try {
    answer = jsonDecode(text);
  } on FormatException {
    return null;
  }
  if (answer case {
    'data': {
      'gold': {
        'buy': final num buy,
        'sell': final num sell,
        'currency': 'INR',
        'unit': 'gram',
      },
      'timestamp': final String stamp,
    },
  }) {
    final at = DateTime.tryParse(stamp);
    if (at == null ||
        now.difference(at).abs() > const Duration(days: 1) ||
        sell < 1000 ||
        buy < sell ||
        buy > 100000) {
      return null;
    }
    return GoldPrice(
      buyPaise: (buy * 100).round(),
      sellPaise: (sell * 100).round(),
      at: at.toLocal(),
      source: 'OroPocket',
    );
  }
  return null;
}
