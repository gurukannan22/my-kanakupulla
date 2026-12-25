part of 'home_screen.dart';

/// One heading style for every Home section: title, optional money summary
/// that cross-fades when it changes, and an optional trailing action.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(
    this.title, {
    this.summary,
    this.action,
    this.tooltip,
    this.onAction,
    this.onTitleTap,
  });
  final String title;
  final String? summary;

  /// The word on the right, such as "See all", and what it does in full.
  final String? action, tooltip;
  final VoidCallback? onAction, onTitleTap;

  @override
  Widget build(BuildContext context) {
    // Large text keeps an arrow only, so the title keeps its room.
    final compact = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final name = tooltip ?? action;
    return Padding(
      padding: const EdgeInsets.only(left: K.rowPad, bottom: K.s1),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: onTitleTap == null
                        ? Text(title, style: K.h3)
                        : PressInk(
                            onTap: onTitleTap,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 48),
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(title, style: K.h3),
                              ),
                            ),
                          ),
                  ),
                  if (summary case final text?) ...[
                    const SizedBox(height: 1),
                    SnappySwitcher(
                      child: MoneyLabel(
                        text,
                        key: ValueKey(text),
                        style: K.small,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (onAction != null && compact)
              IconButton(
                tooltip: name,
                padding: EdgeInsets.zero,
                alignment: AlignmentDirectional.centerEnd,
                onPressed: onAction,
                icon: Icon(Icons.chevron_right_rounded, color: context.tintInk),
              )
            else if (onAction != null)
              Semantics(
                button: true,
                label: name,
                excludeSemantics: true,
                onTap: onAction,
                child: Tooltip(
                  message: name!,
                  excludeFromSemantics: true,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
                      minimumSize: const Size(48, 48),
                      alignment: AlignmentDirectional.centerEnd,
                    ),
                    onPressed: onAction,
                    child: Text(action!),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A band across the page, then the section. Home's sections sit straight on
/// the page instead of in cards.
class _HomeSection extends StatelessWidget {
  const _HomeSection({required this.child, this.band = true});
  final Widget child;
  final bool band;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (band) const SectionBand(),
        Padding(
          padding: const EdgeInsets.fromLTRB(K.pad, 10, K.pad, K.s4),
          child: child,
        ),
      ],
    ),
  );
}
