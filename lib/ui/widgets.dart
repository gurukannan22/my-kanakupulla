import '../app_state.dart';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../domain/ledger.dart';
import 'theme.dart';

/// A quiet grouped background. Content, rather than background gradients,
/// provides the hierarchy; only floating navigation needs live glass.
class LiquidBackdrop extends StatelessWidget {
  const LiquidBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(color: K.canvas, child: child);
}

const _controlSpring = SpringDescription(mass: 1, stiffness: 500, damping: 39);
const _controlTolerance = Tolerance(distance: .0005, velocity: .008);

/// Press feedback uses a damped spring and never runs under Reduce Motion.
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

class _GlassPressState extends State<GlassPress>
    with SingleTickerProviderStateMixin {
  late final _scale = AnimationController.unbounded(vsync: this, value: 1);
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.onTap == null || value == _pressed) return;
    _pressed = value;
    if (MediaQuery.disableAnimationsOf(context)) {
      _scale.value = 1;
      return;
    }
    _scale.animateWith(
      SpringSimulation(
        _controlSpring,
        _scale.value,
        value ? .975 : 1,
        _scale.velocity,
        tolerance: _controlTolerance,
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _scale.value = 1;
  }

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.onTap;
    if (action == null) return widget.child;
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: Semantics(
        button: true,
        child: FocusableActionDetector(
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                if (widget.haptic) HapticFeedback.selectionClick();
                action();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapCancel: () => _setPressed(false),
            onTap: () {
              if (widget.haptic) HapticFeedback.selectionClick();
              action();
            },
            child: ScaleTransition(
              scale: _scale,
              filterQuality: null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Shared compact app bar with a quiet hairline separator.
PreferredSizeWidget glassAppBar({
  Widget? title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double titleSpacing = NavigationToolbar.kMiddleSpacing,
}) => AppBar(
  backgroundColor: K.canvas,
  surfaceTintColor: Colors.transparent,
  systemOverlayStyle: K.light
      ? SystemUiOverlayStyle.dark
      : SystemUiOverlayStyle.light,
  titleSpacing: titleSpacing,
  title: title,
  actions: actions,
  bottom: bottom,
  flexibleSpace: DecoratedBox(
    decoration: BoxDecoration(
      color: K.canvas,
      border: Border(bottom: BorderSide(color: K.divider, width: .5)),
    ),
  ),
);

/// An opaque inset surface avoids one offscreen blur pass for every list row.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.pad),
    this.color,
    this.borderColor,
    this.radius = K.radius,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color, borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: highContrast ? K.muted : (borderColor ?? K.border),
        width: highContrast ? 1.25 : .65,
      ),
    );
    return GlassPress(
      onTap: onTap,
      child: Material(
        color: color ?? K.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// Grouped content card.
class KCard extends StatelessWidget {
  const KCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.pad),
    this.color,
    this.borderColor = Colors.transparent,
    this.radius = K.radius,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? K.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// A calendar action styled and aligned like the surrounding form fields.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.placeholder = 'Select date',
  });
  final String label, placeholder;
  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          labelText: label,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixIcon: const Icon(Icons.calendar_today_outlined, size: 19),
        ),
        child: Text(
          value == null
              ? placeholder
              : MaterialLocalizations.of(context).formatMediumDate(value!),
          style: value == null ? K.body : Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    ),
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
                  TextSpan(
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
    this.tone,
    this.size = 36,
    this.radius = 10,
  });
  final IconData icon;
  final Tone? tone;
  Tone get _tone => tone ?? K.sage;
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
          _tone.bg,
          Color.lerp(_tone.bg, Colors.white, 0.35) ?? _tone.bg,
        ],
      ),
      borderRadius: BorderRadius.circular(radius + 2),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.8),
        width: 0.9,
      ),
    ),
    child: Icon(icon, size: size * .5, color: _tone.fg),
  );
}

/// Small pill-shaped Liquid Glass status badge.
class KBadge extends StatelessWidget {
  const KBadge(this.text, {super.key, this.tone, this.icon});
  final String text;
  final Tone? tone;
  Tone get _tone => tone ?? K.badgeGreen;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: _tone.bg.withValues(alpha: 0.9),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.75),
        width: 0.8,
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 11, color: _tone.fg),
          const SizedBox(width: 4),
        ],
        Flexible(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _tone.fg,
            ),
          ),
        ),
      ],
    ),
  );
}

class KProgress extends StatelessWidget {
  const KProgress(this.value, {super.key, this.track, this.fill});
  final double value;
  final Color? track;
  final Color? fill;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 5,
      backgroundColor: track ?? K.track,
      valueColor: AlwaysStoppedAnimation(fill ?? K.positive),
      semanticsValue: '${(value * 100).round()}%',
    ),
  );
}

/// Tinted informational panel.
class Notice extends StatelessWidget {
  const Notice(
    this.text, {
    super.key,
    this.tone,
    this.icon = Icons.info_outline_rounded,
  });
  final String text;
  final Tone? tone;
  Tone get _tone => tone ?? K.notice;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: _tone.bg,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: _tone.fg),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: _tone.fg),
          ),
        ),
      ],
    ),
  );
}

/// One sliding selection surface and accessible 48-point segments.
class Segmented<T> extends StatefulWidget {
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
  State<Segmented<T>> createState() => _SegmentedState<T>();
}

class _SegmentedState<T> extends State<Segmented<T>>
    with SingleTickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: _target,
  );
  bool _reduced = false;

  double get _target {
    final count = widget.options.length;
    if (count < 2) return 0;
    final index = widget.options.keys.toList().indexOf(widget.value);
    return index < 0 ? -1 : -1 + 2 * index / (count - 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context);
    if (_reduced) _position.value = _target;
  }

  @override
  void didUpdateWidget(covariant Segmented<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value == widget.value &&
        listEquals(
          oldWidget.options.keys.toList(),
          widget.options.keys.toList(),
        )) {
      return;
    }
    if (_reduced) {
      _position.value = _target;
    } else {
      _position.animateWith(
        SpringSimulation(
          _controlSpring,
          _position.value,
          _target,
          _position.velocity,
          tolerance: _controlTolerance,
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.options.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: K.hover,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _position,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: K.surface,
                    borderRadius: BorderRadius.all(Radius.circular(11)),
                    boxShadow: [
                      BoxShadow(
                        color: Color(0x14141c18),
                        blurRadius: 5,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                builder: (context, child) => Align(
                  alignment: Alignment(_position.value.clamp(-1.0, 1.0), 0),
                  child: FractionallySizedBox(
                    widthFactor: 1 / widget.options.length,
                    heightFactor: 1,
                    child: child,
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final entry in widget.options.entries)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: entry.key == widget.value,
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(11),
                        onTap: () {
                          if (entry.key == widget.value) return;
                          HapticFeedback.selectionClick();
                          widget.onChanged(entry.key);
                        },
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 6,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            entry.value,
                            textAlign: TextAlign.center,
                            style: K.title.copyWith(
                              color: entry.key == widget.value
                                  ? K.text
                                  : K.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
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
                        ? K.pick(const Color(0xff3a3a3a), K.navy)
                        : K.soft,
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: o == selected ? K.button : K.border,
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
                      color: o == selected ? K.text : K.muted,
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
          FilledButton.tonal(onPressed: onAction, child: Text(actionLabel!)),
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
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          leading ??
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: color ?? Color.lerp(_tone.fg, Colors.black, 0.28),
                  borderRadius: BorderRadius.circular(10),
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
              if (i > 0) const Divider(height: 1, indent: 63),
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
  Widget build(BuildContext context) => AppScope.of(context).local
      ? const SizedBox.shrink()
      : Text('Demo data', style: K.small, textAlign: TextAlign.center);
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
  'Debt' => Icons.handshake_outlined,
  'Debt repayment' => Icons.payments_outlined,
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
  'Debt' => K.peach,
  'Debt repayment' => K.sage,
  _ => K.sage,
};

String kindLabel(TransactionKind kind) => switch (kind) {
  TransactionKind.income => 'Income',
  TransactionKind.expense => 'Expense',
  TransactionKind.transfer => 'Transfer',
};
