import 'package:flutter/material.dart';

import '../theme.dart';

/// The colour a page opens in: its header, main buttons, links and chosen
/// tabs. An account's page uses that account's colour, each feature keeps its
/// own, Together is plum and everything else is slate.
class PageTint extends InheritedTheme {
  const PageTint._({required this.color, required super.child});

  /// Deep enough for small white text.
  final Color color;

  static const slate = Color(0xff27364a);

  /// Behind an icon that is off or stands for no feature.
  static const quiet = Color(0xff5a6675);
  static const together = Color(0xff7a2e5c);

  /// Gives everything under [child] the colour, including its buttons,
  /// switches and app bar.
  static Widget scope({required Color color, required Widget child, Key? key}) {
    final tint = deepTint(color);
    return Theme(
      key: key,
      data: tintedTheme(K.light ? Brightness.light : Brightness.dark, tint),
      child: PageTint._(color: tint, child: child),
    );
  }

  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PageTint>()?.color ?? slate;

  /// Reads the colour without listening, for a page about to open.
  static Color? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<PageTint>()?.color;

  @override
  Widget wrap(BuildContext context, Widget child) =>
      PageTint._(color: color, child: child);

  @override
  bool updateShouldNotify(PageTint old) => old.color != color;
}

/// A page that always opens in its own colour. Any other page keeps the colour
/// of the page that opened it.
abstract interface class TintedPage {
  Color pageTint(BuildContext context);
}

extension PageTintColors on BuildContext {
  /// Fill for buttons and the header, with white on it.
  Color get tint => PageTint.of(this);

  /// The same colour for text, icons and lines on the page itself.
  Color get tintInk => K.light ? tint : paleTint(tint);
}

final _deep = <Color, Color>{};
final _pale = <Color, Color>{};

/// Darkens [color] until white text on it reaches 5:1.
Color deepTint(Color color) => _deep[color] ??= () {
  var c = color.withValues(alpha: 1);
  while (1.05 / (c.computeLuminance() + .05) < 5) {
    c = Color.lerp(c, Colors.black, .05)!;
  }
  return c;
}();

/// Lightens [color] until it reads as text on a dark page.
/// Slate has no colour to keep, so it becomes plain text.
Color paleTint(Color color) => _pale[color] ??= () {
  if (color == PageTint.slate) return const Color(0xffe8edf3);
  var c = color.withValues(alpha: 1);
  while ((c.computeLuminance() + .05) / .062 < 7) {
    c = Color.lerp(c, Colors.white, .08)!;
  }
  return c;
}();
