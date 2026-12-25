import 'package:flutter/material.dart';

import '../../application/device_services.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';
import 'page_tint.dart';

Future<void> showRestrictedSettingsHelp(
  BuildContext context,
  DeviceServices device,
) async {
  const steps = [
    'Open App info for Kanakupulla.',
    'Tap the three-dot menu and choose Allow restricted settings if you see it. Follow the on-screen steps.',
    'Come back to Kanakupulla and try turning on access again.',
  ];
  final open = await showModalBottomSheet<bool>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          K.pad + K.rowPad,
          0,
          K.pad + K.rowPad,
          K.s4,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Android denied access?', style: K.h2),
            const SizedBox(height: K.s4),
            for (final (index, step) in steps.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: K.s4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: K.rSm,
                      backgroundColor: context.tint,
                      child: Text(
                        '${index + 1}',
                        style: K.bodyStrong.copyWith(color: K.onTint),
                      ),
                    ),
                    const SizedBox(width: K.s3),
                    Expanded(child: Text(step, style: K.bodyStrong)),
                  ],
                ),
              ),
            Text(
              'If the option is missing, it may appear only after Android blocks access once. Its location varies by phone.',
              style: K.small,
            ),
            const SizedBox(height: K.s2),
            Text(
              'You can still add payments by hand or from a statement.',
              style: K.small,
            ),
            const SizedBox(height: K.s4),
            DialogActions(
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Not now'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Open App info'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  if (open == true) await device.openAppSettings();
}
