import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptive_pair.dart';

/// One label/value row in a details list.
class DetailRow extends StatelessWidget {
  const DetailRow(this.label, this.value, {super.key});
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: AdaptivePair(
      primary: Text(label, style: K.label),
      secondary: Text(value, style: K.bodyStrong),
    ),
  );
}
