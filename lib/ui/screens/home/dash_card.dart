part of 'home_screen.dart';

/// A Home section: title, "See all", then content in line with the rows.
class _DashCard extends StatelessWidget {
  const _DashCard({
    required this.title,
    required this.child,
    this.onMore,
    this.padChild = true,
  });
  final String title;
  final Widget child;
  final VoidCallback? onMore;
  final bool padChild;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _SectionHeader(
        title,
        action: 'See all',
        tooltip: 'See all, $title',
        onAction: onMore,
      ),
      if (padChild)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: child,
        )
      else
        child,
    ],
  );
}
