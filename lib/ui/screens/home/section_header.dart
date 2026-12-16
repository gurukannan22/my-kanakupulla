part of 'home_screen.dart';

/// One heading style for every Home section: title, optional money summary
/// that cross-fades when it changes, and an optional trailing action.
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title, {this.summary, this.action});
  final String title;
  final String? summary;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 2, bottom: K.s3),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 40),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: K.h2.copyWith(fontSize: 18)),
                ),
                if (summary case final text?) ...[
                  const SizedBox(height: 2),
                  SnappySwitcher(
                    child: MoneyLabel(
                      text,
                      key: ValueKey(text),
                      style: K.small.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}
