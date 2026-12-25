import 'package:flutter/material.dart';

import '../../common/control_animation.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/row_inset.dart';
import '../../common/section_title.dart';
import '../../theme.dart';
import '../import_review/import_review.dart';

/// The two quick ways to fill an account with the records it already has.
class AddRecordsRows extends StatelessWidget {
  const AddRecordsRows({super.key, this.accountId, this.beforeOpen});

  /// The account to start with. Null lets the owner choose there.
  final String? accountId;
  final VoidCallback? beforeOpen;

  @override
  Widget build(BuildContext context) {
    void open(Widget page) {
      final navigator = Navigator.of(context);
      beforeOpen?.call();
      pushPage(navigator.context, page);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MenuRow(
          icon: Icons.upload_file_outlined,
          color: const Color(0xff3f6fc0),
          title: 'Import a statement',
          subtitle: 'PDF, Excel or CSV from your bank',
          onTap: () => open(ImportReview(accountId: accountId)),
        ),
        MenuRow(
          icon: Icons.sms_outlined,
          color: const Color(0xff268c88),
          title: 'Read bank SMS',
          subtitle: 'Messages are read on this phone only',
          onTap: () => open(ImportReview(sms: true, accountId: accountId)),
        ),
      ],
    );
  }
}

/// Offers those two for an account that was just added.
Future<void> showAddRecords(
  BuildContext context,
  String accountId,
  String name,
) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  sheetAnimationStyle: sheetStyleOf(context),
  builder: (sheet) => SafeArea(
    child: RowInset(
      value: K.s5,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: K.s4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle('Add records to $name'),
            AddRecordsRows(
              accountId: accountId,
              beforeOpen: () => Navigator.pop(sheet),
            ),
          ],
        ),
      ),
    ),
  ),
);
