import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../domain/couple_link.dart';
import '../../domain/ledger.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';

/// Opt-in pairing: one person generates a code, the other enters it.
/// Either person can leave at any time.
class CoupleModeScreen extends StatelessWidget {
  const CoupleModeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final link = app.link;
    return SubPage(
      eyebrow: 'Couple mode',
      title: switch (link.status) {
        CoupleStatus.solo => 'Your money, your space.',
        CoupleStatus.inviting => 'Share this code.',
        CoupleStatus.linked => 'Linked with ${link.partnerName}.',
      },
      subtitle: switch (link.status) {
        CoupleStatus.solo =>
          'Kanakupulla is personal by default. Couple mode is optional and '
              'only starts when you both agree.',
        CoupleStatus.inviting =>
          'Ask your partner to open Couple mode and enter it. It works once '
              'and expires soon.',
        CoupleStatus.linked =>
          'You can now switch between Personal and Together. Either of you '
              'can leave whenever you want.',
      },
      children: switch (link.status) {
        CoupleStatus.solo => const [_Solo()],
        CoupleStatus.inviting => const [_Inviting()],
        CoupleStatus.linked => const [_Linked()],
      },
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();
  @override
  Widget build(BuildContext context) => const MenuGroup(
    title: 'How it works',
    children: [
      MenuRow(
        icon: Icons.pin_outlined,
        title: '1. One of you generates a code',
        subtitle: 'Six characters, valid for 10 minutes, single use',
      ),
      MenuRow(
        icon: Icons.keyboard_outlined,
        tone: K.blue,
        title: '2. The other enters it',
        subtitle: 'Then you both see a Together space',
      ),
      MenuRow(
        icon: Icons.lock_outline,
        tone: K.lilac,
        title: '3. Personal stays personal',
        subtitle: 'Only what you add to Together is shared',
      ),
      MenuRow(
        icon: Icons.logout_rounded,
        tone: K.peach,
        title: '4. Leave any time',
        subtitle: 'Either of you can opt out, no approval needed',
      ),
    ],
  );
}

class _Solo extends StatelessWidget {
  const _Solo();

  Future<void> _enterCode(BuildContext context) async {
    final app = AppScope.of(context);
    final result = await showDialog<JoinResult>(
      context: context,
      builder: (context) => const _EnterCodeDialog(),
    );
    if (result == null || !context.mounted) return;
    if (result case Joined(:final partnerName)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('You and $partnerName are now linked.')),
      );
    }
    app.setWorkspace('me');
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: app.generateCode,
          icon: const Icon(Icons.qr_code_2_rounded, size: 20),
          label: const Text('Generate a code'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _enterCode(context),
          icon: const Icon(Icons.keyboard_outlined, size: 20),
          label: const Text("Enter partner's code"),
        ),
        const SizedBox(height: 26),
        const _HowItWorks(),
      ],
    );
  }
}

class _EnterCodeDialog extends StatefulWidget {
  const _EnterCodeDialog();
  @override
  State<_EnterCodeDialog> createState() => _EnterCodeDialogState();
}

class _EnterCodeDialogState extends State<_EnterCodeDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final r = AppScope.of(context).joinWithCode(_controller.text);
    switch (r) {
      case Joined():
        Navigator.pop(context, r);
      case JoinRejected(:final reason):
        setState(() => _error = reason);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text("Enter partner's code", style: K.h3),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Joining shares only what either of you adds to Together.',
          style: K.body,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [LengthLimitingTextInputFormatter(7)],
          style: K.h3.copyWith(letterSpacing: 3),
          decoration: InputDecoration(
            labelText: 'Pairing code',
            hintText: 'ABC-234',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Join')),
    ],
  );
}

class _Inviting extends StatelessWidget {
  const _Inviting();
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final link = app.link;
    final code = link.code;
    if (code == null) return const SizedBox.shrink();
    final expires = link.expiresAt!;
    final time =
        '${expires.hour.toString().padLeft(2, '0')}:'
        '${expires.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KCard(
          color: K.sageBg,
          borderColor: const Color(0xffe2e8d8),
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
          child: Column(
            children: [
              const Eyebrow('Your pairing code'),
              const SizedBox(height: 12),
              SelectableText(
                formatPairingCode(code),
                style: K.h1.copyWith(
                  fontSize: 36,
                  letterSpacing: 6,
                  color: K.green,
                ),
              ),
              const SizedBox(height: 8),
              Text('Expires at $time · works once', style: K.small),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: formatPairingCode(code)),
                  );
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Code copied')));
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy code'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Waiting for your partner. Share the code in person or on a call — '
          'anyone with it can link to you until it expires.',
          tone: K.noticeWarn,
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: app.cancelInvite,
          child: const Text('Cancel code'),
        ),
        const SizedBox(height: 22),
        MenuGroup(
          title: 'Demo only',
          children: [
            MenuRow(
              icon: Icons.science_outlined,
              tone: K.sand,
              title: 'Simulate partner joining (demo)',
              subtitle: 'This preview cannot reach a second phone',
              onTap: app.simulatePartnerJoined,
            ),
          ],
        ),
      ],
    );
  }
}

class _Linked extends StatelessWidget {
  const _Linked();

  Future<void> _leave(BuildContext context) async {
    final app = AppScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Leave couple mode?', style: K.h3),
        content: Text(
          'The Together space closes for both of you. Your personal records '
          'stay exactly as they are.',
          style: K.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay linked'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: K.destructive),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    app.leaveCoupleMode();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('You left couple mode.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final link = app.link;
    final since = link.linkedAt!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KCard(
          child: Row(
            children: [
              const _Avatar('A', K.sage),
              Transform.translate(
                offset: const Offset(-8, 0),
                child: _Avatar(link.partnerName![0], K.lilac),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You & ${link.partnerName}', style: K.title),
                    Text(
                      'Linked since ${dayMonth(since)} ${since.year}',
                      style: K.small,
                    ),
                  ],
                ),
              ),
              const KBadge('Linked', icon: Icons.check_rounded),
            ],
          ),
        ),
        const SizedBox(height: 18),
        MenuGroup(
          title: 'What is shared',
          children: [
            const MenuRow(
              icon: Icons.group_outlined,
              title: 'Together space',
              subtitle: 'Joint account, shared expenses and shared goals',
            ),
            const MenuRow(
              icon: Icons.lock_outline,
              tone: K.lilac,
              title: 'Your personal space',
              subtitle: 'Never shared. Their money. Their choice — and yours.',
            ),
            MenuRow(
              icon: Icons.handshake_outlined,
              tone: K.peach,
              title: 'Shared expenses',
              subtitle: 'Who paid, who owes',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SharedExpensesScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: () => _leave(context),
          style: OutlinedButton.styleFrom(foregroundColor: K.destructive),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Leave couple mode'),
        ),
        const SizedBox(height: 8),
        Text(
          'Leaving needs no approval from your partner.',
          style: K.small,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.letter, this.tone);
  final String letter;
  final Tone tone;
  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tone.bg,
      shape: BoxShape.circle,
      border: Border.all(color: K.surface, width: 2),
    ),
    child: Text(
      letter,
      style: TextStyle(fontWeight: FontWeight.w700, color: tone.fg),
    ),
  );
}

class SharedExpensesScreen extends StatelessWidget {
  const SharedExpensesScreen({super.key});

  Future<void> _settle(BuildContext context, int net, String partner) async {
    final app = AppScope.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Record settlement?', style: K.h3),
        content: Text(
          net > 0
              ? 'Record that $partner paid you ${money(net)}.'
              : 'Record that you paid $partner ${money(-net)}.',
          style: K.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Record'),
          ),
        ],
      ),
    );
    if (ok == true) app.settleUp();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.linked) {
      return const SubPage(
        title: 'Shared expenses.',
        children: [
          EmptyState(
            title: 'Not linked',
            message: 'Shared expenses appear once you and a partner link.',
          ),
        ],
      );
    }
    final partner = app.link.partnerName!;
    final net = app.sharedBalance;
    final shared = app.sharedTransactions
        .where((t) => t.kind == TransactionKind.expense && t.split != null)
        .toList();
    return SubPage(
      eyebrow: 'Shared expenses',
      title: 'Shared fairly. Kept simple.',
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: K.netWorth,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                net == 0
                    ? 'You are all square'
                    : net > 0
                    ? '$partner owes you'
                    : 'You owe $partner',
                style: const TextStyle(color: Color(0xffd3e0cc), fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(money(net.abs()), style: K.hero),
              const SizedBox(height: 6),
              const Text(
                'Illustrative confirmed expenses only',
                style: TextStyle(color: Color(0xffa3b89b), fontSize: 11.5),
              ),
              if (net != 0) ...[
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => _settle(context, net, partner),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xffd2e0c5),
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Record settlement →'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 26),
        const SectionTitle(
          'Shared activity',
          subtitle:
              'The full expense is recorded once. Splits show who owes what.',
        ),
        const SizedBox(height: 12),
        KCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, t) in shared.indexed)
                TxRow(t, showDivider: i < shared.length - 1),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Recording a settlement does not send money or add another '
          'expense. Pending items are excluded from the confirmed amount owed.',
        ),
      ],
    );
  }
}
