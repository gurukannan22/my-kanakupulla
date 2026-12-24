import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptive_pair.dart';
import 'row_inset.dart';

/// One label/value row in a details list.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key, this.valueLeading});
  final String label, value;
  final Widget? valueLeading;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      vertical: K.s3,
      horizontal: RowInset.of(context),
    ),
    child: AdaptivePair(
      primary: Text(label, style: K.body),
      secondary: valueLeading == null
          ? Text(value, style: K.bodyStrong)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                valueLeading!,
                const SizedBox(width: 6),
                Flexible(child: Text(value, style: K.bodyStrong)),
              ],
            ),
    ),
  );
}
