part of 'home_screen.dart';

/// Home's section key for hiding the first steps.
const _startKey = 'First steps';

/// The three things that make a new book useful, until they are done.
class _StartCard extends StatelessWidget {
  const _StartCard({required this.steps, required this.onHide});
  final FirstSteps steps;
  final VoidCallback onHide;

  @override
  Widget build(BuildContext context) {
    final fresh = !steps.bank && !steps.card;
    return Padding(
      padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
      child: KCard(
        padding: const EdgeInsets.only(top: K.s1, bottom: K.s3),
        child: RowInset(
          value: K.s4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionTitle('Start here', action: 'Hide', onAction: onHide),
              _StepRow(
                done: steps.bank,
                title: 'Add a bank',
                onTap: () => openAddAccount(context, initialType: 'bank'),
              ),
              _StepRow(
                done: steps.card,
                title: 'Add a credit card',
                onTap: () => openAddAccount(context, initialType: 'card'),
              ),
              _StepRow(
                done: steps.record,
                title: 'Record one expense',
                onTap: () => openEntryForm(context, EntryKind.expense),
              ),
              if (fresh)
                Padding(
                  padding: const EdgeInsets.fromLTRB(K.s4, K.s2, K.s4, K.s1),
                  child: FilledButton(
                    onPressed: () => pushPage(context, const SetupScreen()),
                    child: const Text('Set up all my accounts'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.done,
    required this.title,
    required this.onTap,
  });
  final bool done;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      checked: done,
      child: GlassPress(
        onTap: done ? null : onTap,
        haptic: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
            child: Row(
              children: [
                TickMark(ticked: done),
                const SizedBox(width: K.s3),
                Expanded(
                  child: Text(
                    title,
                    style: done
                        ? K.body.copyWith(color: K.muted)
                        : K.bodyStrong,
                  ),
                ),
                if (!done) const RowChevron(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
