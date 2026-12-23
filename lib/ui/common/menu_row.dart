import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptive_pair.dart';
import 'glass_press.dart';

/// Deepens [fill] until a white icon on it has at least 3:1 contrast. Dark
/// mode's tones are pale, so they cannot carry a white icon as they are.
Color menuTileFill(Color fill) {
  final hsl = HSLColor.fromColor(fill);
  for (var light = hsl.lightness; light > 0; light -= .02) {
    final shade = hsl.withLightness(light).toColor();
    if (1.05 / (shade.computeLuminance() + .05) >= 3) return shade;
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
  Tone get _tone => tone ?? K.sage;

  /// Solid fill for the icon tile; defaults to a deepened tone colour.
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
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          leading ??
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: menuTileFill(
                    color ?? Color.lerp(_tone.fg, Colors.black, 0.28)!,
                  ),
                  borderRadius: BorderRadius.circular(K.rSm),
                ),
                child: Icon(icon, size: 19, color: Colors.white),
              ),
          const SizedBox(width: 13),
          Expanded(
            child: value == null
                ? _labels()
                : AdaptivePair(primary: _labels(), secondary: value!),
          ),
          trailing ??
              (onTap == null
                  ? const SizedBox()
                  : Icon(Icons.chevron_right_rounded, color: K.faint)),
        ],
      ),
    );
    if (onTap == null) return content;
    return GlassPress(onTap: onTap, haptic: true, child: content);
  }
}
