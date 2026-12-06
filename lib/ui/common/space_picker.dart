import 'package:flutter/material.dart';

import '../theme.dart';
import 'segmented.dart';

class SpacePicker extends StatelessWidget {
  const SpacePicker({
    super.key,
    required this.together,
    required this.onChanged,
  });
  final bool together;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text('Workspace', style: K.label),
        const SizedBox(height: 8),
        Segmented<bool>(
          options: const {false: 'Personal', true: 'Together'},
          value: together,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
