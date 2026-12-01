import 'dart:ui';

import '../app_state.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/ledger.dart';
import 'theme.dart';

/// Atmospheric Apple Liquid Glass canvas backdrop so translucent cards and bars
/// subtly refract soft pearl, mint, and sky tones.
class LiquidBackdrop extends StatelessWidget {
  const LiquidBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xffeaf4ee),
          Color(0xfff4f7f5),
          Color(0xffeef3f7),
        ],
      ),
    ),
    child: Stack(
      fit: StackFit.passthrough,
      children: [
        Positioned(
          top: -80,
          right: -60,
          child: IgnorePointer(
            child: Container(
              width: 260,
              height: 260,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xff9cd6b5).withValues(alpha: 0.24),
                    const Color(0xff9cd6b5).withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 220,
          left: -90,
          child: IgnorePointer(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xffa9c8e8).withValues(alpha: 0.20),
                    const Color(0xffa9c8e8).withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    ),
  );
}

/// Instant Apple-style pointer-down press feedback (0.97 scale, reduced-motion safe).
class GlassPress extends StatefulWidget {
  const GlassPress({
    super.key,
    required this.child,
    this.onTap,
    this.haptic = false,
  });
  final Widget child;
  final VoidCallback? onTap;
  final bool haptic;

  @override
  State<GlassPress> createState() => _GlassPressState();
}

class _GlassPressState extends State<GlassPress> {
  bool _pressed = false;

  void _setPressed(bool v) {
    if (widget.onTap == null || _pressed == v) return;
    setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (widget.haptic) HapticFeedback.selectionClick();
          widget.onTap?.call();
        },
        child: AnimatedScale(
          scale: _pressed && !reduced ? 0.97 : 1.0,
          duration: reduced
              ? Duration.zero
              : const Duration(milliseconds: 100),
          curve: Curves.easeOutCubic,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Shared frosted Liquid Glass AppBar with dark status icons and soft scroll-edge blur.
PreferredSizeWidget glassAppBar({
  Widget? title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double titleSpacing = NavigationToolbar.kMiddleSpacing,
}) => AppBar(
  backgroundColor: Colors.transparent,
  surfaceTintColor: Colors.transparent,
  systemOverlayStyle: SystemUiOverlayStyle.dark,
  titleSpacing: titleSpacing,
  title: title,
  actions: actions,
  bottom: bottom,
  flexibleSpace: ClipRect(
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              K.canvas.withValues(alpha: 0.78),
              K.canvas.withValues(alpha: 0.56),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// Apple Liquid Glass surface: frosted blur, luminous gradient tint, specular rim,
/// high-contrast adaptation, and soft ambient lift.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.pad),
    this.color = K.surface,
    this.borderColor = K.border,
    this.radius = K.radius,
    this.blur = 22,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color, borderColor;
  final double radius, blur;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final isBaseSurface = color == K.surface;
    final topTint = highContrast
        ? color
        : (isBaseSurface
              ? Colors.white.withValues(alpha: 0.84)
              : color.withValues(alpha: 0.88));
    final bottomTint = highContrast
        ? color
        : (isBaseSurface
              ? Colors.white.withValues(alpha: 0.68)
              : color.withValues(alpha: 0.76));
    final rimColor = highContrast
        ? K.border
        : (isBaseSurface
              ? Colors.white.withValues(alpha: 0.92)
              : borderColor.withValues(alpha: 0.9));
    final surface = Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [topTint, bottomTint],
          ),
          border: Border.all(
            color: rimColor,
            width: highContrast ? 1.4 : 1.1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
    return GlassPress(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0b12241b),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
            BoxShadow(
              color: Color(0x0612241b),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: highContrast
              ? surface
              : BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                  child: surface,
                ),
        ),
      ),
    );
  }
}

/// Luminous Liquid Glass card surface.
class KCard extends StatelessWidget {
  const KCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.pad),
    this.color = K.surface,
    this.borderColor = K.border,
    this.radius = K.radius,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color, borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => LiquidGlass(
    padding: padding,
    color: color,
    borderColor: borderColor,
    radius: radius,
    onTap: onTap,
    child: child,
  );
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: color == null ? K.eyebrow : K.eyebrow.copyWith(color: color),
  );
}

/// Eyebrow + large heading (ending in an accent dot) + supporting line.
class PageHeading extends StatelessWidget {
  const PageHeading({
    super.key,
    this.eyebrow,
    required this.title,
    this.subtitle,
  });
  final String? eyebrow;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final dot = title.endsWith('.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (eyebrow != null) ...[Eyebrow(eyebrow!), const SizedBox(height: 10)],
        Semantics(
          header: true,
          child: Text.rich(
            TextSpan(
              text: dot ? title.substring(0, title.length - 1) : title,
              children: [
                if (dot)
                  const TextSpan(
                    text: '.',
                    style: TextStyle(color: K.accentDot),
                  ),
              ],
            ),
            style: K.h1,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, style: K.body),
        ],
      ],
    );
  }
}

/// Section title with an optional subtitle and trailing text action.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onAction,
  });
  final String title;
  final String? subtitle, action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final heading = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(title, style: K.h2)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: K.small.copyWith(fontSize: 12.5)),
        ],
      ],
    );
    if (action == null) return heading;
    return AdaptivePair(
      primary: heading,
      secondary: TextButton(onPressed: onAction, child: Text(action!)),
    );
  }
}

/// Keep the label and the value readable rather than crowding one off-screen.
/// At standard width the two areas align side by side; on compact or
/// enlarged layouts the value follows the label in reading order.
class AdaptivePair extends StatelessWidget {
  const AdaptivePair({
    super.key,
    required this.primary,
    required this.secondary,
  });
  final Widget primary, secondary;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final stack =
          constraints.maxWidth < 245 ||
          MediaQuery.textScalerOf(context).scale(14) > 19;
      if (stack) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [primary, const SizedBox(height: 5), secondary],
        );
      }
      return Row(
        children: [
          Expanded(child: primary),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .46),
            child: secondary,
          ),
        ],
      );
    },
  );
}

/// Keep a rupee figure whole when the parent cannot fit every digit at its
/// preferred size. The full text remains available to accessibility tools.
class MoneyLabel extends StatelessWidget {
  const MoneyLabel(this.amount, {super.key, this.style});
  final String amount;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(amount, style: style ?? K.amount),
  );
}

class IconSquare extends StatelessWidget {
  const IconSquare(
    this.icon, {
    super.key,
    this.tone = K.sage,
    this.size = 36,
    this.radius = 10,
  });
  final IconData icon;
  final Tone tone;
  final double size, radius;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          tone.bg,
          Color.lerp(tone.bg, Colors.white, 0.35) ?? tone.bg,
        ],
      ),
      borderRadius: BorderRadius.circular(radius + 2),
      border: Border.all(color: Colors.white.withValues(alpha: 0.8), width: 0.9),
    ),
    child: Icon(icon, size: size * .5, color: tone.fg),
  );
}

/// Small pill-shaped Liquid Glass status badge.
class KBadge extends StatelessWidget {
  const KBadge(this.text, {super.key, this.tone = K.badgeGreen, this.icon});
  final String text;
  final Tone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: tone.bg.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: Colors.white.withValues(alpha: 0.75), width: 0.8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: tone.fg),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: tone.fg,
            ),
          ),
        ),
      ],
    ),
  );
}

class KProgress extends StatelessWidget {
  const KProgress(
    this.value, {
    super.key,
    this.track = const Color(0xffe0e7d7),
    this.fill = const Color(0xff789662),
  });
  final double value;
  final Color track, fill;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 5,
      backgroundColor: track,
      valueColor: AlwaysStoppedAnimation(fill),
      semanticsValue: '${(value * 100).round()}%',
    ),
  );
}

/// Tinted informational panel.
class Notice extends StatelessWidget {
  const Notice(
    this.text, {
    super.key,
    this.tone = K.notice,
    this.icon = Icons.info_outline_rounded,
  });
  final String text;
  final Tone tone;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: tone.bg,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: tone.fg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: tone.fg),
          ),
        ),
      ],
    ),
  );
}

/// Segmented pill control (Figma workspace selector style).
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xffe4ebe6).withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.75),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            for (final e in options.entries)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: e.key == value,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      if (e.key != value) HapticFeedback.selectionClick();
                      onChanged(e.key);
                    },
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(
                        vertical: 6,
                        horizontal: 6,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: e.key == value
                            ? Colors.white.withValues(alpha: 0.94)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(99),
                        border: e.key == value
                            ? Border.all(
                                color: Colors.white,
                                width: 0.9,
                              )
                            : null,
                        boxShadow: e.key == value
                            ? const [
                                BoxShadow(
                                  color: Color(0x1413281d),
                                  blurRadius: 8,
                                  offset: Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        e.value,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: e.key == value
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: e.key == value ? K.green : K.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Horizontal Liquid Glass capsule filter chips.
class ChipRow extends StatelessWidget {
  const ChipRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Semantics(
              button: true,
              selected: o == selected,
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () {
                  if (o != selected) HapticFeedback.selectionClick();
                  onSelected(o);
                },
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 15),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: o == selected
                        ? Colors.white.withValues(alpha: 0.92)
                        : Colors.white.withValues(alpha: 0.42),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: o == selected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.55),
                      width: 1,
                    ),
                    boxShadow: o == selected
                        ? const [
                            BoxShadow(
                              color: Color(0x1013281d),
                              blurRadius: 8,
                              offset: Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    o,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: o == selected
                          ? FontWeight.w600
                          : FontWeight.w500,
                      color: o == selected ? K.green : K.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// The Kanakupulla mark (three rotated bars) and wordmark.
class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) {
    Widget bar(double h, Color c) => Container(
      width: 5,
      height: h,
      margin: const EdgeInsets.symmetric(horizontal: 1.2),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    return Semantics(
      label: 'Kanakupulla',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: .26,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  bar(14, K.green),
                  bar(21, const Color(0xff79a26b)),
                  bar(17, const Color(0xffb2c29c)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              const TextSpan(
                text: 'kanakupulla',
                children: [
                  TextSpan(
                    text: '.',
                    style: TextStyle(color: Color(0xff92aa70)),
                  ),
                ],
              ),
              style: K.h2.copyWith(
                color: K.green,
                fontWeight: const FontWeight(750),
                letterSpacing: -1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.spa_outlined,
    this.actionLabel,
    this.onAction,
  });
  final String title, message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => KCard(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
    child: Column(
      children: [
        IconSquare(icon, size: 44, radius: 12),
        const SizedBox(height: 14),
        Text(title, style: K.h3, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(message, style: K.body, textAlign: TextAlign.center),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: onAction,
            child: Text(actionLabel!),
          ),
        ],
      ],
    ),
  );
}

/// One row in a grouped menu card.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.tone = K.sage,
    this.trailing,
    this.value,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Tone tone;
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
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      child: Row(
        children: [
          IconSquare(icon, tone: tone, size: 34, radius: 9),
          const SizedBox(width: 13),
          Expanded(
            child: value == null
                ? _labels()
                : AdaptivePair(primary: _labels(), secondary: value!),
          ),
          trailing ??
              (onTap == null
                  ? const SizedBox()
                  : const Icon(
                      Icons.chevron_right_rounded,
                      color: K.faint,
                    )),
        ],
      ),
    ),
  );
}

/// Card of menu rows with an eyebrow above it.
class MenuGroup extends StatelessWidget {
  const MenuGroup({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 9),
        child: Eyebrow(title),
      ),
      KCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1),
              children[i],
            ],
          ],
        ),
      ),
    ],
  );
}

/// One label/value row in a details list.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: AdaptivePair(
      primary: Text(label, style: K.label),
      secondary: Text(value, style: K.bodyStrong),
    ),
  );
}

/// Secondary page scaffold with a back button and a scrolling body.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.children,
    this.eyebrow,
    this.subtitle,
  });
  final String title;
  final String? eyebrow, subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: glassAppBar(),
    body: LiquidBackdrop(
      child: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
          children: [
            PageHeading(eyebrow: eyebrow, title: title, subtitle: subtitle),
            const SizedBox(height: 24),
            ...children,
            const SizedBox(height: 28),
            const DemoFooter(),
          ],
        ),
      ),
    ),
  );
}

class DemoFooter extends StatelessWidget {
  const DemoFooter({super.key});
  @override
  Widget build(BuildContext context) => Text(
    AppScope.of(context).local
        ? 'Personal records · Stored on this device'
        : 'Illustrative data · Not connected to your accounts',
    style: K.small,
    textAlign: TextAlign.center,
  );
}

IconData accountIcon(String key) => switch (key) {
  'cash' => Icons.payments_outlined,
  'card' => Icons.credit_card_rounded,
  'invest' => Icons.trending_up_rounded,
  'gold' => Icons.diamond_outlined,
  'loan' => Icons.request_quote_outlined,
  _ => Icons.account_balance_outlined,
};

IconData goalIcon(String key) => switch (key) {
  'shield' => Icons.shield_outlined,
  'travel' => Icons.flight_takeoff_rounded,
  'laptop' => Icons.laptop_mac_rounded,
  'home' => Icons.home_outlined,
  _ => Icons.flag_outlined,
};

IconData categoryIcon(String category) => switch (category) {
  'Salary' => Icons.south_west_rounded,
  'Groceries' => Icons.shopping_basket_outlined,
  'Dining out' => Icons.local_cafe_outlined,
  'Utilities' => Icons.bolt_rounded,
  'Subscriptions' => Icons.subscriptions_outlined,
  'Card repayment' => Icons.swap_horiz_rounded,
  'Home' => Icons.cleaning_services_outlined,
  _ => Icons.receipt_long_outlined,
};

Tone categoryTone(String category) => switch (category) {
  'Salary' => K.sage,
  'Groceries' => K.peach,
  'Dining out' => K.sand,
  'Utilities' => K.blue,
  'Subscriptions' => K.lilac,
  'Card repayment' => K.blue,
  'Home' => K.lilac,
  _ => K.sage,
};

String kindLabel(TransactionKind kind) => switch (kind) {
  TransactionKind.income => 'Income',
  TransactionKind.expense => 'Expense',
  TransactionKind.transfer => 'Transfer',
};
