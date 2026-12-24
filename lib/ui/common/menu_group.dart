import 'package:flutter/material.dart';

import 'section_title.dart';

/// Menu rows under a heading, straight on the page.
class MenuGroup extends StatelessWidget {
  const MenuGroup({
    super.key,
    required this.title,
    required this.children,
    this.header,
  });
  final String title;

  /// Replaces the heading, for screens with their own section headings.
  final Widget? header;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      header ?? SectionTitle(title),
      Material(
        type: MaterialType.transparency,
        child: Column(children: children),
      ),
    ],
  );
}
