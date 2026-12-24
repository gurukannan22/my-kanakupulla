import 'package:flutter/material.dart';

import '../theme.dart';
import 'page_tint.dart';
import 'adaptive_pair.dart';
import 'glass_press.dart';
import 'row_inset.dart';

/// Deepens [fill] until white on it has the [contrast] asked for: 3:1 for an
/// icon or large text, 4.5:1 for small text. Dark mode's tones are pale, so
/// they cannot carry white as they are.
Color menuTileFill(Color fill, {double contrast = 3}) {
  final hsl = HSLColor.fromColor(fill);
  for (var light = hsl.lightness; light > 0; light -= .02) {
    final shade = hsl.withLightness(light).toColor();
    if (1.05 / (shade.computeLuminance() + .05) >= contrast) return shade;
  }
  return Colors.black;
}

/// One row in a grouped menu card.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.tone,
    this.color,
    this.trailing,
    this.value,
    this.onTap,
    this.leading,
  });
  final IconData icon;

  /// Replaces the icon tile, e.g. with a bank's logo.
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Tone? tone;

  /// Solid fill for the icon tile; the page's colour when null.
  final Color? color;
  final Widget? trailing, value;
  final VoidCallback? onTap;

  Widget _labels() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: K.title),
      if (subtitle != null) ...[
        const SizedBox(height: 2),
        Text(subtitle!, style: K.small),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: RowInset.of(context),
        vertical: 11,
      ),
      child: Row(
        children: [
          leading ??
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: menuTileFill(
                    color ??
                        (tone == null
                            ? context.tint
                            : Color.lerp(tone!.fg, Colors.black, 0.28)!),
                  ),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 22, color: Colors.white),
              ),
          const SizedBox(width: 13),
          Expanded(
            child: value == null
                ? _labels()
                : AdaptivePair(primary: _labels(), secondary: value!),
          ),
          trailing ??
              (onTap == null || value != null
                  ? const SizedBox()
                  : Icon(Icons.chevron_right_rounded, color: K.faint)),
        ],
      ),
    );
    if (onTap == null) return content;
    return GlassPress(onTap: onTap, haptic: true, child: content);
  }
}
