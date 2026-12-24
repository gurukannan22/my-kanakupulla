import 'package:flutter/material.dart';

import 'page_tint.dart';
import 'control_animation.dart';

import '../../application/app_controller.dart';
import '../theme.dart';
import 'menu_row.dart';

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
          padding: const EdgeInsets.symmetric(horizontal: K.pad),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s2),
                child: Text('Appearance', style: K.h2),
              ),
              for (final (value, icon, color) in const [
                ('light', Icons.light_mode_rounded, PageTint.quiet),
                ('dark', Icons.dark_mode_rounded, PageTint.slate),
                ('system', Icons.contrast_rounded, Color(0xff7e57c2)),
              ])
                Semantics(
                  selected: app.appearance == value,
                  child: MenuRow(
                    icon: icon,
                    color: color,
                    title: appearanceLabel(value),
                    trailing: Icon(
                      app.appearance == value
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: app.appearance == value
                          ? context.tintInk
                          : K.muted,
                    ),
                    onTap: () {
                      Navigator.of(sheet).pop();
                      app.setAppearance(value);
                    },
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
