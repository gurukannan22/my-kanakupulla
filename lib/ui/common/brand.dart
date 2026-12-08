import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Bundled Kanakupulla logo assets and brand palette from `assets/brand/`.
abstract final class BrandAssets {
  static const logo = 'assets/brand/logo.png';
  static const logoSvg = 'assets/brand/logo.svg';
  static const logoMark = 'assets/brand/logo_mark.png';
  static const logoMarkSvg = 'assets/brand/logo_mark.svg';
  static const logoForeground = 'assets/brand/logo_foreground.png';
  static const logoForegroundSvg = 'assets/brand/logo_foreground.svg';
  static const logoLockup = 'assets/brand/logo_lockup.png';
  static const logoSquare = 'assets/brand/logo_square.png';

  static const tileColor = Color(0xff245c43);
  static const wordLight = Color(0xff245c43);
  static const wordDark = Color(0xffeaf0e3);
  static const dotLight = Color(0xff92aa70);
  static const dotDark = Color(0xffa8c98c);
}

/// Renders the bundled Kanakupulla emblem (`logo.svg` tile or standalone mark).
class BrandIcon extends StatelessWidget {
  const BrandIcon({super.key, this.size = 36, this.tile = true});

  final double size;
  final bool tile;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final svgPath = tile
        ? BrandAssets.logoSvg
        : light
        ? BrandAssets.logoMarkSvg
        : BrandAssets.logoForegroundSvg;
    final pngPath = tile
        ? BrandAssets.logo
        : light
        ? BrandAssets.logoMark
        : BrandAssets.logoForeground;

    Widget fallback() => Image.asset(
      pngPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticLabel: 'Kanakupulla',
      errorBuilder: (_, _, _) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: tile ? BrandAssets.tileColor : Colors.transparent,
          borderRadius: BorderRadius.circular(size * .226),
        ),
      ),
    );

    return SvgPicture.asset(
      svgPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      semanticsLabel: 'Kanakupulla',
      placeholderBuilder: (_) => fallback(),
      errorBuilder: (_, _, _) => fallback(),
    );
  }
}

/// The Kanakupulla emblem and wordmark lockup using bundled brand assets.
class Brand extends StatelessWidget {
  const Brand({
    super.key,
    this.iconSize = 28,
    this.fontSize,
    this.tile = true,
    this.centered = false,
  });

  final double iconSize;
  final double? fontSize;
  final bool tile;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    final wordColor = light ? BrandAssets.wordLight : BrandAssets.wordDark;
    final dotColor = light ? BrandAssets.dotLight : BrandAssets.dotDark;
    final textSize = fontSize ?? (iconSize * .74).clamp(16.0, 32.0);
    return Semantics(
      label: 'Kanakupulla',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: centered ? Alignment.center : Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandIcon(size: iconSize, tile: tile),
            SizedBox(width: iconSize * .32),
            Text.rich(
              TextSpan(
                text: 'kanakupulla',
                children: [
                  TextSpan(
                    text: '.',
                    style: TextStyle(color: dotColor),
                  ),
                ],
              ),
              style: TextStyle(
                fontSize: textSize,
                height: 1.1,
                color: wordColor,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.7,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
