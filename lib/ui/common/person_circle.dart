import 'package:flutter/material.dart';

import '../theme.dart';

/// A person's first letter on a colour of their own.
class PersonCircle extends StatelessWidget {
  const PersonCircle(this.name, {super.key, this.index, this.size = 42});
  final String name;

  /// The place in a fixed group, so no two people there share a colour.
  final int? index;
  final double size;

  static const _colors = [
    Color(0xff1f6d8c),
    Color(0xff3d6bc4),
    Color(0xffb5447c),
    Color(0xff2e7f50),
    Color(0xffb35a24),
    Color(0xff7a4fb3),
    Color(0xffb8443a),
  ];

  @override
  Widget build(BuildContext context) {
    final letter = name.trim();
    final place =
        index ??
        letter.toLowerCase().codeUnits.fold<int>(0, (sum, c) => sum * 7 + c);
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: _colors[place.abs() % _colors.length],
        child: Text(
          letter.isEmpty ? '?' : letter.characters.first.toUpperCase(),
          textScaler: TextScaler.noScaling,
          style: K.title.copyWith(color: K.onTint, fontSize: size * .4),
        ),
      ),
    );
  }
}
