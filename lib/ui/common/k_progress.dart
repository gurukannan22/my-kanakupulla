import 'package:flutter/material.dart';

import '../theme.dart';

class KProgress extends StatelessWidget {
  const KProgress(this.value, {super.key, this.track, this.fill});
  final double value;
  final Color? track;
  final Color? fill;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 5,
      backgroundColor: track ?? K.track,
      valueColor: AlwaysStoppedAnimation(fill ?? K.positive),
      semanticsValue: '${(value * 100).round()}%',
    ),
  );
}
