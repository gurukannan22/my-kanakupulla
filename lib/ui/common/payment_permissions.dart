import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../application/device_services.dart';
import '../theme.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';
import 'page_tint.dart';
import 'restricted_settings_help.dart';

const _channel = MethodChannel('kanakupulla/capture');

Future<Set<String>> paymentPermissionSettings() async {
  try {
    final settings = await _channel.invokeListMethod<String>(
      'permissionSettings',
    );
    return (settings ?? []).toSet();
  } on MissingPluginException {
    return {};
  } on PlatformException {
    return {};
  }
}

enum PaymentPermission {
  sms(Icons.sms_rounded, 'Bank SMS', 'Read new bank texts to find payments.'),
  alerts(
    Icons.notifications_active_rounded,
    'Payment app alerts',
    'Read payment notifications from other apps.',
  ),
  prompts(
    Icons.chat_bubble_rounded,
    'Notifications',
    'Show Kanakupulla reminders and payment prompts.',
  );

  const PaymentPermission(this.icon, this.title, this.reason);

  final IconData icon;
  final String title;
  final String reason;

  bool granted(CaptureAccess access) => switch (this) {
    sms => access.sms,
    alerts => access.notifications,
    prompts => access.prompts,
  };

  String actionLabel(Set<String> settings) {
    if (this == alerts) return 'Turn on';
    return settings.contains(name) ? 'Settings' : 'Allow';
  }

  Future<void> request(BuildContext context, DeviceServices device) async {
    if (this != alerts) {
      final blocked = (await paymentPermissionSettings()).contains(name);
      if (!context.mounted) return;
      if (blocked) {
        await device.openAppSettings();
        return;
      }
    }
    switch (this) {
      case sms:
        await _allowBankSms(context, device);
      case alerts:
        await _allowPaymentAlerts(context, device);
      case prompts:
        await _allowPromptNotifications(context, device);
    }
  }
}

const restrictedPaymentAccess = (
  Icons.lock_open_rounded,
  'If Android shows “Restricted setting” or “App was denied access”, '
      'look for Allow restricted settings in the three-dot menu in App info.',
);

Future<void> _allowBankSms(BuildContext context, DeviceServices device) async {
  final agreed = await showPaymentDisclosure(
    context,
    title: 'Allow bank SMS',
    points: const [
      (Icons.sms_rounded, 'Android lets the app see new SMS as they arrive.'),
      (
        Icons.filter_alt_rounded,
        'Only messages from listed bank senders are kept; the rest are ignored at once.',
      ),
      (Icons.block_rounded, 'OTPs and promotions are never kept.'),
    ],
    action: 'Continue',
  );
  if (agreed && context.mounted && !await device.requestCaptureSms()) {
    if (context.mounted) offerSmsHelp(context, device);
  }
}

Future<void> _allowPaymentAlerts(
  BuildContext context,
  DeviceServices device,
) async {
  final agreed = await showPaymentDisclosure(
    context,
    title: 'Allow payment-app alerts',
    points: const [
      (
        Icons.notifications_active_rounded,
        'Catches payments that send no SMS, such as GPay, PhonePe and Paytm.',
      ),
      (
        Icons.filter_alt_rounded,
        'Only alerts from listed payment and bank apps are read; others are ignored at once.',
      ),
      (Icons.settings_rounded, 'On the next screen, turn on Kanakupulla.'),
      restrictedPaymentAccess,
    ],
    action: 'Open settings',
  );
  if (agreed && context.mounted) await device.openNotificationAccess();
}

Future<void> _allowPromptNotifications(
  BuildContext context,
  DeviceServices device,
) async {
  final allowed = await device.requestPromptPermission();
  if (!allowed && context.mounted) _offerAppSettings(context, device);
}

void offerSmsHelp(BuildContext context, DeviceServices device) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: const Text('SMS access is off.'),
      action: SnackBarAction(
        label: 'Help',
        onPressed: () {
          if (context.mounted) showRestrictedSettingsHelp(context, device);
        },
      ),
    ),
  );
}

void _offerAppSettings(BuildContext context, DeviceServices device) {
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: const Text(
        'Notifications are off. Turn them on in Android settings.',
      ),
      action: SnackBarAction(
        label: 'Open',
        onPressed: () => device.openAppSettings(),
      ),
    ),
  );
}

Future<bool> showPaymentDisclosure(
  BuildContext context, {
  required String title,
  required List<(IconData, String)> points,
  required String action,
  String? dismiss = 'Not now',
}) async {
  final agreed = await showModalBottomSheet<bool>(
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
            Text(title, style: K.h2),
            const SizedBox(height: K.s4),
            for (final (icon, text) in points)
              Padding(
                padding: const EdgeInsets.only(bottom: K.s4),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: K.s5,
                      backgroundColor: context.tint,
                      child: Icon(icon, size: 20, color: K.onTint),
                    ),
                    const SizedBox(width: K.s3),
                    Expanded(child: Text(text, style: K.bodyStrong)),
                  ],
                ),
              ),
            const SizedBox(height: K.s1),
            DialogActions(
              children: [
                if (dismiss != null)
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: Text(dismiss),
                  ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(action),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return agreed ?? false;
}
