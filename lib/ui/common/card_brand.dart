import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../application/device_services.dart';
import '../../domain/account_credit.dart';
import '../theme.dart';
import 'app_services.dart';
import 'bank_logo.dart';

String coBrandSlug(String brand) => 'cobrand:${bankSlug(brand)}';

const _coBrandColors = <String, int>{
  'amazon pay': 0xFF232F3E,
  'flipkart': 0xFF1D5BC6,
  'swiggy': 0xFFC2540A,
  'tata neu': 0xFF4A148C,
  'airtel': 0xFFB71C1C,
  'zomato': 0xFFC62828,
  'makemytrip': 0xFFB71C1C,
  'ixigo': 0xFFC94A1A,
  'myntra': 0xFFC2185B,
  'irctc': 0xFF1E4D8C,
  'bpcl': 0xFF005BAA,
  'indianoil': 0xFFC25410,
  'phonepe': 0xFF5F259F,
  'paytm': 0xFF0077A8,
  'pixel': 0xFF00695C,
};

/// Co-brands offered in the card co-brand picker. Keep in step with [_coBrandColors].
const knownCoBrands = <String>[
  'Amazon Pay',
  'Flipkart',
  'Swiggy',
  'Tata Neu',
  'Airtel',
  'Zomato',
  'MakeMyTrip',
  'ixigo',
  'Myntra',
  'IRCTC',
  'BPCL',
  'IndianOil',
  'PhonePe',
  'Paytm',
  'Pixel',
];

Color coBrandColor(String brand) {
  final key = brand.trim().toLowerCase();
  if (_coBrandColors[key] case final c?) return Color(c);
  const fallback = [
    0xFF232F3E,
    0xFF3949AB,
    0xFF0E7C86,
    0xFF5B3A9E,
    0xFF881337,
    0xFF1F6E58,
  ];
  return Color(fallback[key.hashCode.abs() % fallback.length]);
}

String coBrandMonogram(String brand) {
  switch (brand.trim().toLowerCase()) {
    case 'amazon pay':
      return 'pay';
    case 'flipkart':
      return 'FK';
    case 'swiggy':
      return 'SW';
    case 'tata neu':
      return 'NEU';
    case 'airtel':
      return 'air';
    case 'zomato':
      return 'Z';
    case 'makemytrip':
      return 'MMT';
    case 'ixigo':
      return 'ixi';
    case 'myntra':
      return 'M';
    case 'irctc':
      return 'IR';
    case 'bpcl':
      return 'BP';
    case 'indianoil':
      return 'IO';
    case 'phonepe':
      return 'Pe';
    case 'paytm':
      return 'Pay';
    case 'pixel':
      return 'Px';
  }
  final words = brand
      .trim()
      .split(RegExp(r'[\s&-]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return 'CC';
  if (words.length == 1) {
    final w = words.first;
    return w.length <= 3 ? w.toUpperCase() : w.substring(0, 2).toUpperCase();
  }
  return words.take(2).map((w) => w[0].toUpperCase()).join();
}

const cardSwatchColors = <(Color color, String label)>[
  (Color(0xFF232F3E), 'Charcoal'),
  (Color(0xFFC64B32), 'Coral'),
  (Color(0xFF1D4ED8), 'Sapphire'),
  (Color(0xFF0E7C86), 'Teal'),
  (Color(0xFF1F6E58), 'Emerald'),
  (Color(0xFF5B3A9E), 'Plum'),
  (Color(0xFF9A6B16), 'Gold'),
  (Color(0xFF881337), 'Burgundy'),
];

String? cardTileTag(CardDetails? card) {
  if (card == null) return null;
  final net = card.network;
  final last = card.lastFour;
  if (net == null && last == null) return null;
  if (net != null && last != null) {
    return '${cardNetworkShortLabel(net)} · $last';
  }
  if (net != null) return cardNetworkShortLabel(net);
  return '••$last';
}

String? cardMetaSubtitle(CardDetails? card, {bool compact = false}) {
  if (card == null) return null;
  final parts = <String>[
    if (card.providerBank case final b? when b.isNotEmpty) b,
    if (card.coBrand case final c? when c.isNotEmpty) c,
    if (card.network case final n? when n.isNotEmpty) n,
    if (card.lastFour case final l? when l.isNotEmpty)
      compact ? '••$l' : '•••• $l',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

/// Brand mark for co-branded credit cards (e.g. Amazon Pay, Flipkart, Swiggy).
/// Loads and caches the brand icon when available; falls back to its monogram.
class CoBrandLogo extends ConsumerStatefulWidget {
  const CoBrandLogo(this.brand, {super.key, this.size = 36, this.radius});

  final String brand;
  final double size;
  final double? radius;

  @override
  ConsumerState<CoBrandLogo> createState() => _CoBrandLogoState();
}

class _CoBrandLogoState extends ConsumerState<CoBrandLogo> {
  Uint8List? _bytes;
  BankLogoSource? _source;
  int _request = 0;

  @override
  void didUpdateWidget(CoBrandLogo old) {
    super.didUpdateWidget(old);
    if (old.brand != widget.brand) _load();
  }

  void _load() {
    final cache = _source;
    final request = ++_request;
    final slug = coBrandSlug(widget.brand);
    _bytes = cache?.peek(slug);
    if (cache == null || _bytes != null) return;
    cache.load(slug).then((bytes) {
      if (mounted && bytes != null && request == _request) {
        setState(() => _bytes = bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(bankLogoSourceProvider);
    if (!identical(source, _source)) {
      _source = source;
      _load();
    }
    final size = widget.size;
    final r = BorderRadius.circular(widget.radius ?? size * .3);
    if (_bytes case final bytes?) {
      if (isRasterLogo(bytes)) {
        return ClipRRect(
          borderRadius: r,
          child: Image.memory(
            bytes,
            width: size,
            height: size,
            fit: BoxFit.cover,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
            gaplessPlayback: true,
            semanticLabel: '${widget.brand} logo',
            errorBuilder: (_, _, _) => _monogram(r),
          ),
        );
      }
      return SvgPicture.memory(
        bytes,
        width: size,
        height: size,
        semanticsLabel: '${widget.brand} logo',
        placeholderBuilder: (_) => _monogram(r),
        errorBuilder: (_, _, _) => _monogram(r),
        imageBuilder: (_, child) => Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(size * .1),
          decoration: BoxDecoration(color: Colors.white, borderRadius: r),
          child: child,
        ),
      );
    }
    return _monogram(r);
  }

  Widget _monogram(BorderRadius r) {
    final size = widget.size;
    final letters = coBrandMonogram(widget.brand);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: coBrandColor(widget.brand),
        borderRadius: r,
      ),
      child: Semantics(
        label: widget.brand,
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.all(size * .1),
          child: FittedBox(
            child: Text(
              letters,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: size * (letters.length > 2 ? .32 : .42),
                letterSpacing: -.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A card network or UPI mark in a 3:2 card-shaped frame, as printed on the
/// card. Falls back to the network's short name while the logo loads or when
/// it is unavailable.
class PaymentNetworkLogo extends ConsumerStatefulWidget {
  const PaymentNetworkLogo(
    this.network, {
    super.key,
    this.height = 20,
    this.placeholder,
  });

  final String network;
  final double height;

  /// Shown instead of the short name when the logo is unavailable, for spots
  /// that already print the network's name beside it.
  final Widget? placeholder;

  @override
  ConsumerState<PaymentNetworkLogo> createState() => _PaymentNetworkLogoState();
}

class _PaymentNetworkLogoState extends ConsumerState<PaymentNetworkLogo> {
  Uint8List? _bytes;
  BankLogoSource? _source;
  String? _slug;
  int _request = 0;

  /// The brand-colour version reads better on dark surfaces.
  String? _slugFor(String? key) {
    if (key == null) return null;
    final alt = '$key-alt';
    final useAlt =
        !K.light && key != 'upi' && _source?.hasLogo('network:$alt') == true;
    return 'network:${useAlt ? alt : key}';
  }

  void _load() {
    final cache = _source;
    final slug = _slugFor(paymentNetworkKey(widget.network));
    final request = ++_request;
    _slug = slug;
    _bytes = slug == null ? null : cache?.peek(slug);
    if (cache == null || slug == null || _bytes != null) return;
    cache.load(slug).then((bytes) {
      if (mounted && bytes != null && request == _request) {
        setState(() => _bytes = bytes);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final source = ref.watch(bankLogoSourceProvider);
    if (!identical(source, _source) ||
        _slug != _slugFor(paymentNetworkKey(widget.network))) {
      _source = source;
      _load();
    }
    final h = widget.height;
    final w = h * 1.5;
    final r = BorderRadius.circular(h * .18);
    final fallback = switch (widget.placeholder) {
      final p? => SizedBox(
        width: w,
        height: h,
        child: Center(child: p),
      ),
      null => _label(w, h, r),
    };
    final bytes = _bytes;
    if (bytes == null) return fallback;
    final logo = SvgPicture.memory(
      bytes,
      width: w,
      height: h,
      fit: BoxFit.contain,
      placeholderBuilder: (_) => fallback,
      errorBuilder: (_, _, _) => fallback,
    );
    final framed = paymentNetworkKey(widget.network) == 'upi'
        // The UPI mark has no card frame of its own.
        ? Container(
            width: w,
            height: h,
            padding: EdgeInsets.symmetric(horizontal: h * .12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: r),
            child: logo,
          )
        : ClipRRect(
            borderRadius: r,
            child: SizedBox(width: w, height: h, child: logo),
          );
    return Semantics(
      label: widget.network,
      excludeSemantics: true,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: r,
          border: Border.all(color: K.border, width: .5),
        ),
        child: framed,
      ),
    );
  }

  Widget _label(double w, double h, BorderRadius r) => Container(
    width: w,
    height: h,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: K.surface,
      borderRadius: r,
      border: Border.all(color: K.border),
    ),
    child: Semantics(
      label: widget.network,
      excludeSemantics: true,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: h * .12),
        child: FittedBox(
          child: Text(
            cardNetworkShortLabel(widget.network),
            style: TextStyle(
              color: K.text,
              fontWeight: FontWeight.w800,
              fontSize: h * .5,
              letterSpacing: -.2,
            ),
          ),
        ),
      ),
    ),
  );
}
