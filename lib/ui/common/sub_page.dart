import 'package:flutter/material.dart';

import 'demo_footer.dart';
import 'glass_app_bar.dart';
import 'liquid_backdrop.dart';
import 'page_heading.dart';
import 'reveal.dart';

/// Secondary page scaffold with a back button and a scrolling body.
class SubPage extends StatelessWidget {
  const SubPage({
    super.key,
    required this.title,
    required this.children,
    this.eyebrow,
    this.subtitle,
    this.actions,
  });
  final String title;
  final String? eyebrow, subtitle;
  final List<Widget> children;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: glassAppBar(actions: actions),
    body: LiquidBackdrop(
      child: SafeArea(
        top: false,
        child: RevealGroup(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            children: [
              PageHeading(eyebrow: eyebrow, title: title, subtitle: subtitle),
              const SizedBox(height: 24),
              ...revealAll(children),
              const SizedBox(height: 28),
              const DemoFooter(),
            ],
          ),
        ),
      ),
    ),
  );
}
