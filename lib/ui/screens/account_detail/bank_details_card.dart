part of 'account_detail_screen.dart';

void _copyText(BuildContext context, String text, String what) {
  Clipboard.setData(ClipboardData(text: text));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what copied.')));
}

/// Saved bank details, each with a copy button.
class _BankDetailsCard extends StatefulWidget {
  const _BankDetailsCard({required this.details});
  final BankDetails details;
  @override
  State<_BankDetailsCard> createState() => _BankDetailsCardState();
}

class _BankDetailsCardState extends State<_BankDetailsCard> {
  bool _reveal = false;

  @override
  Widget build(BuildContext context) {
    final d = widget.details;
    final rows = d.lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: SectionTitle('Bank details')),
            if (d.accountNumber != null)
              IconButton(
                tooltip: _reveal
                    ? 'Hide account number'
                    : 'Show account number',
                onPressed: () => setState(() => _reveal = !_reveal),
                icon: SnappySwitcher(
                  child: Icon(
                    _reveal
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    key: ValueKey(_reveal),
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
        for (final (i, (label, value)) in rows.indexed) ...[
          if (i > 0) const SegmentGap(),
          Padding(
            padding: const EdgeInsets.fromLTRB(K.rowPad, 6, 0, 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(label, style: K.small),
                          if (label == 'UPI ID') ...[
                            const SizedBox(width: K.s2),
                            const ExcludeSemantics(
                              child: PaymentNetworkLogo('UPI', height: 14),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      SelectableText(
                        label == 'Account number' && !_reveal
                            ? maskAccountNumber(value)
                            : value,
                        style: K.bodyStrong.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy $label',
                  onPressed: () => _copyText(context, value, label),
                  icon: Icon(Icons.copy_rounded, size: 18, color: K.muted),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: K.s1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'Copy details copies holder, bank, type, account number, IFSC, branch and UPI ID. '
            'Customer ID and CRN stay private.',
            style: K.small,
          ),
        ),
      ],
    );
  }
}
