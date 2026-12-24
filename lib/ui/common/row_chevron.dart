import 'package:flutter/material.dart';

import '../theme.dart';

/// The arrow at the end of a row that opens a page. The icon has empty space
/// around it, so it moves out until the arrow itself lines up with amounts.
class RowChevron extends StatelessWidget {
  const RowChevron({super.key});

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: const Offset(7, 0),
    child: Icon(Icons.chevron_right_rounded, color: K.faint),
  );
}
