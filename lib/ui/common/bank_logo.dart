import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../application/device_services.dart';
import '../../domain/bank_details.dart';
import '../../domain/investment_product.dart';
import '../../domain/ledger.dart';
import 'app_services.dart';

/// Stable key for a bank in the logo catalog, e.g. "hdfc-bank".
String bankSlug(String bank) {
  final slug = bank
      .toLowerCase()
      .replaceAll('&', 'and')
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  if (slug == 'tamilnadu-grama-bank') return 'tamil-nadu-grama-bank';
  return slug.replaceFirst(RegExp(r'^citi-union(?=-|$)'), 'city-union');
}

final _catalogBanksBySlug = {
  for (final banks in indianBanks.values)
    for (final bank in banks) bankSlug(bank): bank,
};

String? _catalogBankName(String name) {
  final slug = bankSlug(name);
  return _catalogBanksBySlug[slug] ??
      switch (slug) {
        'hdfc' => 'HDFC Bank',
        'icici' => 'ICICI Bank',
        'sbi' => 'State Bank of India',
        _ => null,
      };
}

/// Prefer saved bank details, then recognize the exact names or aliases used
/// for accounts that were created without bank details.
String? bankNameForAccount(LedgerAccount account) {
  for (final name in [
    account.bankDetails?.bankName,
    account.cardDetails?.providerBank,
  ]) {
    if (name != null && name.trim().isNotEmpty) {
      return _catalogBankName(name) ?? name.trim();
    }
  }
  if (account.investmentProduct
      case InvestmentProduct.ppf ||
          InvestmentProduct.sukanya ||
          InvestmentProduct.scss) {
    final description = account.bankDetails?.investmentDescription?.trim();
    if (description != null && description.isNotEmpty) {
      final bank = _catalogBankName(description);
      if (bank != null) return bank;
    }
  }
  if (account.icon != 'bank' && account.icon != 'card') return null;
  return _catalogBankName(account.name);
}

/// Brand colours for the monogram when no logo file is bundled.
const _brandColors = <String, int>{
  'State Bank of India': 0xFF1A5DAB,
  'Bank of Baroda': 0xFFF15A22,
  'Bank of India': 0xFF0E4C92,
  'Bank of Maharashtra': 0xFF1B3C8F,
  'Canara Bank': 0xFF0091D5,
  'Central Bank of India': 0xFFD71920,
  'Indian Bank': 0xFF1C3F94,
  'Indian Overseas Bank': 0xFF00539F,
  'Punjab & Sind Bank': 0xFF00843D,
  'Punjab National Bank': 0xFFA20A3A,
  'UCO Bank': 0xFF0066B3,
  'Union Bank of India': 0xFFE31E24,
  'Axis Bank': 0xFF97144D,
  'Bandhan Bank': 0xFFE2231A,
  'City Union Bank': 0xFF1B4F9C,
  'CSB Bank': 0xFF00A859,
  'DCB Bank': 0xFF2E3192,
  'Dhanlaxmi Bank': 0xFF1E5AA8,
  'Federal Bank': 0xFF0B4DA2,
  'HDFC Bank': 0xFF004C8F,
  'ICICI Bank': 0xFFAE282E,
  'IDBI Bank': 0xFF00836C,
  'IDFC FIRST Bank': 0xFF9C1D26,
  'IndusInd Bank': 0xFF8A1538,
  'Jammu & Kashmir Bank': 0xFFC8102E,
  'Karnataka Bank': 0xFF6A1B9A,
  'Karur Vysya Bank': 0xFF006838,
  'Kotak Mahindra Bank': 0xFFED1C24,
  'RBL Bank': 0xFF21409A,
  'South Indian Bank': 0xFFA6192E,
  'Tamil Nadu Grama Bank': 0xFF164F80,
  'Tamilnad Mercantile Bank': 0xFF003F87,
  'YES Bank': 0xFF0A3F8F,
  'AU Small Finance Bank': 0xFFEF6C00,
  'Equitas Small Finance Bank': 0xFF0B7A3E,
  'Ujjivan Small Finance Bank': 0xFF00539B,
  'Airtel Payments Bank': 0xFFE40000,
  'India Post Payments Bank': 0xFFD4202C,
  'Paytm Payments Bank': 0xFF00BAF2,
  'Jio Payments Bank': 0xFF0F3CC9,
  'Citibank': 0xFF056DAE,
  'DBS Bank India': 0xFFE2231A,
  'HSBC': 0xFFDB0011,
  'Standard Chartered': 0xFF0072AA,
  'Deutsche Bank': 0xFF0018A8,
  'American Express': 0xFF006FCF,
  'SBM Bank India': 0xFF00205B,
};

Color bankColor(String bank) {
  if (_brandColors[bank] case final c?) return Color(c);
  const fallback = [
    0xFF3949AB,
    0xFF00897B,
    0xFF6D4C41,
    0xFF5E35B1,
    0xFF00838F,
    0xFFC0CA33,
    0xFFD81B60,
  ];
  return Color(fallback[bank.hashCode.abs() % fallback.length]);
}

/// Short letters for a bank, e.g. "SBI", "HDFC", "PNB".
String bankMonogram(String bank) {
  const known = {
    'State Bank of India': 'SBI',
    'Punjab National Bank': 'PNB',
    'Punjab & Sind Bank': 'PSB',
    'Indian Overseas Bank': 'IOB',
    'Bank of Baroda': 'BOB',
    'Bank of India': 'BOI',
    'Bank of Maharashtra': 'BOM',
    'Central Bank of India': 'CBI',
    'Union Bank of India': 'UBI',
    'Jammu & Kashmir Bank': 'J&K',
    'Kotak Mahindra Bank': 'KMB',
    'India Post Payments Bank': 'IPPB',
    'City Union Bank': 'CUB',
    'IndusInd Bank': 'IIB',
    'Tamil Nadu Grama Bank': 'TNGB',
    'American Express': 'AMEX',
    'SBM Bank India': 'SBM',
  };
  if (known[bank] case final m?) return m;
  final first = bank.split(' ').first;
  if (first.length <= 4 && first == first.toUpperCase()) return first;
  final words = bank
      .split(RegExp(r'[\s&-]+'))
      .where(
        (w) =>
            w.isNotEmpty &&
            !{'of', 'and', 'Bank', 'Co', 'op', 'India'}.contains(w),
      )
      .toList();
  if (words.isEmpty) return bank.substring(0, 1).toUpperCase();
  return words.take(2).map((w) => w[0].toUpperCase()).join();
}

/// A bank's logo on a white tile once it is cached, otherwise its monogram
/// in the bank's colour.
class BankLogo extends ConsumerStatefulWidget {
  const BankLogo(this.bank, {super.key, this.size = 36, this.radius});
  final String bank;
  final double size;
  final double? radius;

  @override
  ConsumerState<BankLogo> createState() => _BankLogoState();
}

class _BankLogoState extends ConsumerState<BankLogo> {
  Uint8List? _bytes;
  BankLogoSource? _source;
  int _request = 0;

  @override
  void didUpdateWidget(BankLogo old) {
    super.didUpdateWidget(old);
    if (old.bank != widget.bank) _load();
  }

  void _load() {
    final cache = _source;
    final request = ++_request;
    final slug = bankSlug(widget.bank);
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
        return _tile(
          r,
          Image.memory(
            bytes,
            fit: BoxFit.contain,
            cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).ceil(),
            gaplessPlayback: true,
            semanticLabel: '${widget.bank} logo',
            errorBuilder: (_, _, _) => _monogram(r),
          ),
        );
      }
      return SvgPicture.memory(
        bytes,
        width: size,
        height: size,
        semanticsLabel: '${widget.bank} logo',
        placeholderBuilder: (_) => _monogram(r),
        errorBuilder: (_, _, _) => _monogram(r),
        imageBuilder: (_, child) => _tile(r, child),
      );
    }
    return _monogram(r);
  }

  Widget _tile(BorderRadius radius, Widget child) => Container(
    width: widget.size,
    height: widget.size,
    padding: EdgeInsets.all(widget.size * .12),
    decoration: BoxDecoration(color: Colors.white, borderRadius: radius),
    child: child,
  );

  Widget _monogram(BorderRadius r) {
    final size = widget.size;
    final letters = bankMonogram(widget.bank);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      // The thin edge keeps it apart from a row in the bank's own colour.
      decoration: BoxDecoration(
        color: bankColor(widget.bank),
        borderRadius: r,
        border: Border.all(color: Colors.white.withValues(alpha: .5)),
      ),
      child: Semantics(
        label: widget.bank,
        excludeSemantics: true,
        child: Padding(
          padding: EdgeInsets.all(size * .1),
          child: FittedBox(
            child: Text(
              letters,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w800,
                fontSize: size * (letters.length > 3 ? .3 : .38),
                letterSpacing: -.3,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// PNG, JPEG, GIF or WebP bytes, drawn as an image rather than as SVG.
bool isRasterLogo(List<int> bytes) {
  bool starts(List<int> magic, [int at = 0]) =>
      bytes.length >= at + magic.length &&
      [for (var i = 0; i < magic.length; i++) bytes[at + i] == magic[i]]
          .every((same) => same);
  return starts(const [0x89, 0x50, 0x4e, 0x47]) ||
      starts(const [0xff, 0xd8, 0xff]) ||
      starts(const [0x47, 0x49, 0x46, 0x38]) ||
      (starts(const [0x52, 0x49, 0x46, 0x46]) &&
          starts(const [0x57, 0x45, 0x42, 0x50], 8));
}
