part of 'account_detail_screen.dart';

/// Saved bank details with copy buttons and one action to copy them all.
class _BankDetailsCard extends StatefulWidget {
  const _BankDetailsCard({required this.details});
  final BankDetails details;
  @override
  State<_BankDetailsCard> createState() => _BankDetailsCardState();
}

class _BankDetailsCardState extends State<_BankDetailsCard> {
  bool _reveal = false;

  void _copy(String text, String what) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$what copied.')));
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.details;
    final rows = d.lines;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Bank details', style: K.title),
                ),
              ),
              if (d.accountNumber != null)
                IconButton(
                  tooltip: _reveal
                      ? 'Hide account number'
                      : 'Show account number',
                  onPressed: () => setState(() => _reveal = !_reveal),
                  icon: Icon(
                    _reveal
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 20,
                  ),
                ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: K.surface,
            borderRadius: BorderRadius.circular(K.rMd),
            border: Border.all(color: K.border),
          ),
          child: Column(
            children: [
              for (final (i, (label, value)) in rows.indexed) ...[
                if (i > 0) Divider(height: 1, indent: 16, color: K.divider),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  label,
                                  style: K.small.copyWith(color: K.muted),
                                ),
                                if (label == 'UPI ID') ...[
                                  const SizedBox(width: K.s2),
                                  const ExcludeSemantics(
                                    child: PaymentNetworkLogo(
                                      'UPI',
                                      height: 14,
                                    ),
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
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy $label',
                        onPressed: () => _copy(value, label),
                        icon: Icon(
                          Icons.copy_rounded,
                          size: 18,
                          color: K.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
          onPressed: () => _copy(d.shareText(), 'Bank details'),
          icon: const Icon(Icons.ios_share, size: 18),
          label: const Text('Copy details to share'),
        ),
        const SizedBox(height: 4),
        Text(
          'Copies holder, bank, type, account number, IFSC, branch and UPI ID. '
          'Customer ID and CRN stay private.',
          style: K.small.copyWith(color: K.muted),
        ),
      ],
    );
  }
}
