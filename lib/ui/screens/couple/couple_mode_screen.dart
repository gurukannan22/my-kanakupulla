import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';

import '../../../domain/couple_link.dart';
import '../../common/book_scope.dart';
import '../../common/eyebrow.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../shared_expenses/shared_expenses_screen.dart';

part 'avatar.dart';
part 'enter_code_dialog.dart';
part 'how_it_works.dart';
part 'inviting.dart';
part 'linked.dart';
part 'solo.dart';

/// Opt-in pairing: one person generates a code, the other enters it.
/// Either person can leave at any time.
class CoupleModeScreen extends ConsumerWidget {
  const CoupleModeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final link = app.link;
    return SubPage(
      eyebrow: 'Couple mode',
      title: switch (link.status) {
        CoupleStatus.solo => 'Link with a partner',
        CoupleStatus.inviting => 'Share this code.',
        CoupleStatus.linked => 'Linked with ${link.partnerName}.',
      },
      subtitle: switch (link.status) {
        CoupleStatus.solo => 'Set up a shared workspace with an invite code.',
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
