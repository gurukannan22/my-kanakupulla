import 'package:flutter/material.dart';

import '../theme.dart';

/// A thin line between two rows.
class SegmentGap extends StatelessWidget {
  const SegmentGap({super.key});

  @override
  Widget build(BuildContext context) =>
      Divider(height: 1, thickness: 1, color: K.divider);
}

/// A soft band across the whole page between two sections.
class SectionBand extends StatelessWidget {
  const SectionBand({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: K.soft,
    child: const SizedBox(height: K.s2, width: double.infinity),
  );
}

/// [rows] with a thin line between each two.
List<Widget> divided(List<Widget> rows) => [
  for (final (i, row) in rows.indexed) ...[if (i > 0) const SegmentGap(), row],
];
