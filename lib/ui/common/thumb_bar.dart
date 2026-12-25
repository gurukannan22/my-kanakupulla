import 'package:flutter/material.dart';

import 'notice.dart';
import '../theme.dart';
import 'add_action.dart';
import 'keyboard_motion.dart';
import 'page_tint.dart';
import 'pop_in.dart';

/// The bottom of a page, where a thumb rests: the page's own tools on the
/// left and what it adds across the rest. Goes in
/// `Scaffold.bottomNavigationBar`, so it never covers a row, messages rise
/// above it, and it stays above the keyboard.
class ThumbBar extends StatelessWidget {
  const ThumbBar({super.key, this.tools = const [], this.child, this.add});

  /// Icon buttons for this page, held together in one dock.
  final List<Widget> tools;

  /// Takes the dock's place and all the free width, such as a search field.
  final Widget? child;
  final AddAction? add;

  @override
  Widget build(BuildContext context) => ThumbZone(
    child: Row(
      children: [
        if (child != null)
          Expanded(child: child!)
        else if (tools.isNotEmpty) ...[
          if (add == null) const Spacer(),
          ThumbDock(children: tools),
        ],
        if (add != null) ...[
          if (child != null || tools.isNotEmpty) const SizedBox(width: K.s2),
          if (child != null) add! else Expanded(child: add!),
        ],
      ],
    ),
  );
}

/// The save button of a form, across the bottom of the page.
class SaveBar extends StatelessWidget {
  const SaveBar({
    super.key,
    required this.label,
    required this.onSave,
    this.tooltip,
    this.color,
    this.line = true,
    this.error = '',
    this.beside,
  });
  final String label;

  /// A second, quieter button before the main one.
  final Widget? beside;

  /// What stopped the last save.
  final String error;

  /// Off where the page already ends in its own colour.
  final bool line;
  final String? tooltip;
  final VoidCallback? onSave;

  /// The page colour behind it; the canvas when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(onPressed: onSave, child: Text(label));
    return ThumbZone(
      color: color,
      line: line,
      child: error.isEmpty
          ? Row(
              children: [
                if (beside != null) ...[
                  Expanded(flex: 2, child: beside!),
                  const SizedBox(width: K.s2),
                ],
                Expanded(
                  flex: 3,
                  child: tooltip == null
                      ? button
                      : Tooltip(
                          message: tooltip!,
                          excludeFromSemantics: true,
                          child: button,
                        ),
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  child: LiftIn(
                    child: Notice(
                      error,
                      tone: K.badgeRed,
                      icon: Icons.error_outline_rounded,
                    ),
                  ),
                ),
                const SizedBox(height: K.s2),
                Row(
                  children: [
                    Expanded(
                      child: tooltip == null
                          ? button
                          : Tooltip(
                              message: tooltip!,
                              excludeFromSemantics: true,
                              child: button,
                            ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

/// Spacing for controls at the bottom edge, under a thin line where the
/// page ends.
class ThumbZone extends StatelessWidget {
  const ThumbZone({
    super.key,
    required this.child,
    this.inset = K.pad,
    this.bottom = 10,
    this.color,
    this.line = true,
  });

  /// Off where the page already ends in its own colour.
  final bool line;

  /// Space below; smaller where another bar follows.
  final double bottom;

  /// The page colour behind it; the canvas when null.
  final Color? color;
  final Widget child;
  final double inset;

  @override
  Widget build(BuildContext context) => Material(
    color: color ?? K.canvas,
    shape: line ? Border(top: BorderSide(color: K.divider)) : null,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: EdgeInsets.fromLTRB(inset, 10, inset, bottom),
        // Only moves with the keyboard, so it is not drawn again.
        child: KeyboardFree(child: RepaintBoundary(child: child)),
      ),
    ),
  );
}

/// A quiet block that holds icon buttons or a small control.
class ThumbDock extends StatelessWidget {
  const ThumbDock({super.key, required this.children, this.expand = false});
  final List<Widget> children;
  final bool expand;

  @override
  Widget build(BuildContext context) => Material(
    color: K.soft,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rSm)),
    clipBehavior: Clip.antiAlias,
    child: IconTheme.merge(
      data: IconThemeData(color: K.text),
      child: IconButtonTheme(
        data: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: K.text,
            minimumSize: const Size.square(48),
          ),
        ),
        child: TextButtonTheme(
          data: TextButtonThemeData(
            style: TextButton.styleFrom(
              foregroundColor: K.text,
              minimumSize: const Size(48, 48),
            ),
          ),
          child: Container(
            constraints: const BoxConstraints(minHeight: AddAction.size),
            padding: const EdgeInsets.symmetric(horizontal: K.s1 + 2),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              children: children,
            ),
          ),
        ),
      ),
    ),
  );
}

/// A search field shaped for the thumb zone.
class ThumbSearch extends StatelessWidget {
  const ThumbSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.autofocus = false,
    this.trailing,
  });

  /// A button inside the field, such as filters.
  final Widget? trailing;
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder edge(Color color, double width) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(K.rSm),
      borderSide: BorderSide(color: color, width: width),
    );
    return ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        autofocus: autofocus,
        textInputAction: TextInputAction.search,
        onChanged: onChanged,
        style: K.bodyStrong.copyWith(fontWeight: FontWeight.w500),
        decoration: InputDecoration(
          hintText: hint,
          hintMaxLines: 1,
          hintStyle: K.title.copyWith(
            fontWeight: FontWeight.w400,
            color: K.muted,
          ),
          fillColor: K.soft,
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
          enabledBorder: edge(Colors.transparent, 0),
          focusedBorder: edge(context.tintInk, 2),
          prefixIcon: Icon(Icons.search_rounded, color: K.muted),
          suffixIcon: value.text.isEmpty
              ? trailing
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        controller.clear();
                        onChanged('');
                      },
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                    ?trailing,
                  ],
                ),
        ),
      ),
    );
  }
}
