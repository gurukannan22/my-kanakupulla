import 'package:flutter/material.dart';

import '../../domain/account_credit.dart';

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

/// Crisp brand mark for co-branded credit cards (e.g. Amazon Pay, Flipkart).
class CoBrandLogo extends StatelessWidget {
  const CoBrandLogo(this.brand, {super.key, this.size = 36, this.radius});

  final String brand;
  final double size;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius ?? size * .3);
    if (brand.trim().toLowerCase() == 'amazon pay') {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: Colors.white, borderRadius: r),
        child: Semantics(
          label: '$brand logo',
          excludeSemantics: true,
          child: Padding(
            padding: EdgeInsets.all(size * .1),
            child: CustomPaint(painter: _AmazonPayMarkPainter()),
          ),
        ),
      );
    }

    final letters = coBrandMonogram(brand);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: coBrandColor(brand), borderRadius: r),
      child: Semantics(
        label: brand,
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

class _AmazonPayMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final tp = TextPainter(
      text: TextSpan(
        text: 'pay',
        style: TextStyle(
          color: const Color(0xFF232F3E),
          fontSize: h * .44,
          fontWeight: FontWeight.w800,
          letterSpacing: -.4,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((w - tp.width) / 2, h * .08));

    final arcPaint = Paint()
      ..color = const Color(0xFFFF9900)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (h * .11).clamp(1.6, 4.0)
      ..strokeCap = StrokeCap.round;

    final smile = Path()
      ..moveTo(w * .14, h * .68)
      ..quadraticBezierTo(w * .48, h * .92, w * .84, h * .66);
    canvas.drawPath(smile, arcPaint);

    final head = Path()
      ..moveTo(w * .74, h * .61)
      ..lineTo(w * .87, h * .65)
      ..lineTo(w * .81, h * .77);
    canvas.drawPath(head, arcPaint..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
