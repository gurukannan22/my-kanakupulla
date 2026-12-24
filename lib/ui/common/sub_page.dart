import 'package:flutter/material.dart';

import '../theme.dart';
import 'add_action.dart';
import 'demo_footer.dart';
import 'header_block.dart';
import 'liquid_backdrop.dart';
import 'reveal.dart';
import 'thumb_bar.dart';

/// Secondary page scaffold: a coloured top with the title and what matters
/// most, then a scrolling body.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.hero,
    this.actions,
    this.tools = const [],
    this.bottom,
    this.add,
  });
  final String title;
  final String? subtitle;
  final List<Widget> children;

  /// The page's main figure, in white on the coloured top.
  final Widget? hero;

  /// Kept for delete and similar, which belong out of thumb reach.
  final List<Widget>? actions;

  /// Icon buttons and the add button for this page, kept in thumb reach.
  final List<Widget> tools;
  final AddAction? add;

  /// Takes the place of [tools], such as a search field.
  final Widget? bottom;

  bool get _hasSubtitle => subtitle?.isNotEmpty ?? false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: PageTitle(title), actions: actions),
    bottomNavigationBar: tools.isEmpty && add == null && bottom == null
        ? null
        : ThumbBar(tools: tools, add: add, child: bottom),
    body: LiquidBackdrop(
      child: SafeArea(
        top: false,
        child: RevealGroup(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              if (_hasSubtitle || hero != null)
                HeaderBlock(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_hasSubtitle) Text(subtitle!, style: K.headerNote),
                      if (_hasSubtitle && hero != null)
                        const SizedBox(height: K.s4),
                      ?hero,
                    ],
                  ),
                ),
              const SizedBox(height: K.s4),
              for (final child in revealAll(children))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: K.pad),
                  child: child,
                ),
              const SizedBox(height: 28),
              const DemoFooter(),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A page's name in its app bar. Shrinks a little before it is cut.
class PageTitle extends StatelessWidget {
  const PageTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    // A long title shrinks before it touches the edge or the buttons.
    padding: const EdgeInsetsDirectional.only(end: K.s4),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text.endsWith('.') ? text.substring(0, text.length - 1) : text,
        maxLines: 1,
      ),
    ),
  );
}
