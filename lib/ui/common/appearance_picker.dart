import 'package:flutter/material.dart';

import 'control_animation.dart';

import '../../application/app_controller.dart';
import '../theme.dart';

String appearanceLabel(String value) => switch (value) {
  'light' => 'Light',
  'dark' => 'Dark',
  _ => 'Same as phone',
};

/// Bottom sheet to choose System, Light or Dark colours.
Future<void> showAppearancePicker(BuildContext context, AppController app) =>
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: sheetStyleOf(context),
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('Appearance', style: K.h2),
              ),
              for (final (value, icon) in const [
                ('system', Icons.brightness_auto_outlined),
                ('light', Icons.light_mode_outlined),
                ('dark', Icons.dark_mode_outlined),
              ])
                ListTile(
                  leading: Icon(icon, color: K.muted),
                  title: Text(appearanceLabel(value)),
                  trailing: app.appearance == value
                      ? Icon(Icons.check_rounded, color: K.green)
                      : null,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    app.setAppearance(value);
                  },
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
