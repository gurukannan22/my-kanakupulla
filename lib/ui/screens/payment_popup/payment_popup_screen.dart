import 'package:flutter/material.dart';

import '../../common/pill_choices.dart';
import '../../common/section_title.dart';
import '../../common/row_actions.dart';
import '../../common/menu_row.dart';
import '../../common/dialog_actions.dart';
import '../explore/app_features.dart';
import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/device_services.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/notice.dart';
import '../../common/restricted_settings_help.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../../common/page_tint.dart';
import '../../common/transaction_form_parts.dart' show recordDateLabel;

/// Settings > Payment pop-up: turns payment capture on and checks each
/// permission it needs. Every permission is asked for only after a short
/// disclosure that says what is read and where it stays.
class PaymentPopupScreen extends ConsumerStatefulWidget implements TintedPage {
  const PaymentPopupScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.paymentPopup.color;

  @override
  ConsumerState<PaymentPopupScreen> createState() => _PaymentPopupState();
}

class _PaymentPopupState extends ConsumerState<PaymentPopupScreen> {
  CaptureAccess? _access;
  bool _busy = false;
  late final AppLifecycleListener _lifecycle;

  DeviceServices? get _device => ref.read(deviceServicesProvider);

  @override
  void initState() {
    super.initState();
    // System settings screens return here; read the access again.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final access = await _device?.captureAccess() ?? noCaptureAccess;
    if (mounted) setState(() => _access = access);
  }

  Future<void> _run(Future<void> Function(DeviceServices device) step) async {
    final device = _device;
    if (_busy || device == null) return;
    setState(() => _busy = true);
    try {
      await step(device);
    } finally {
      await _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setEnabled(bool on) => _run((device) async {
    if (!on) {
      await device.setCaptureEnabled(false);
      return;
    }
    final agreed = await _disclose(
      title: 'Log payments as they happen',
      points: const [
        (
          Icons.sms_rounded,
          'Reads bank SMS and payment-app alerts from listed banks and apps only.',
        ),
        (
          Icons.manage_search_rounded,
          'Finds the amount, payee and reference, then asks you to add it.',
        ),
        (
          Icons.phonelink_lock_rounded,
          'Message text stays on this phone and is deleted after 30 days.',
        ),
        (
          Icons.block_rounded,
          'Nothing is sent anywhere. Turn it off here at any time.',
        ),
      ],
      action: 'Turn on',
    );
    if (!agreed) return;
    final access = await device.captureAccess();
    final smsRefused = !access.sms && !await device.requestCaptureSms();
    if (!access.prompts) await device.requestPromptPermission();
    await device.setCaptureEnabled(true);
    if (smsRefused) _offerSmsHelp(device);
  });

  Future<void> _setMail(bool on) => _run((device) async {
    if (on) {
      final agreed = await _disclose(
        title: 'Read bank mail alerts',
        points: const [
          (
            Icons.mail_rounded,
            'Catches small payments when your bank sends mail but no SMS.',
          ),
          (
            Icons.notifications_rounded,
            'Reads only the notification your mail app shows, and only when a listed bank sent it. Your mailbox is never opened.',
          ),
          (
            Icons.visibility_rounded,
            'Keep notifications on in your mail app, with the message preview showing.',
          ),
          (
            Icons.notifications_active_rounded,
            'It needs payment-app alerts, which you can allow on this page.',
          ),
        ],
        action: 'Turn on',
      );
      if (!agreed) return;
    }
    await device.setMailCaptureEnabled(on);
  });

  Future<void> _mailHelp() => _disclose(
    title: 'If bank mail does not show here',
    points: const [
      (
        Icons.notifications_active_rounded,
        'In Gmail, open Settings, tap your account and set Notifications to All.',
      ),
      (
        Icons.label_rounded,
        'If a filter moves bank mail out of your inbox, open Manage labels there, tap the label, and turn on Label notifications and Notify for every message.',
      ),
      (
        Icons.alternate_email_rounded,
        'Check that your bank has your email address and that mail alerts are on.',
      ),
      (
        Icons.history_rounded,
        'Only new mail is read. Add earlier payments from a statement.',
      ),
    ],
    action: 'Got it',
    dismiss: null,
  );

  static const _restricted = (
    Icons.lock_open_rounded,
    'If Android shows “Restricted setting” or “App was denied access”, '
        'look for Allow restricted settings in the three-dot menu in App info.',
  );

  Future<void> _setOverApps(bool on) => _run((device) async {
    if (on) {
      final agreed = await _disclose(
        title: 'Show over other apps',
        points: const [
          (
            Icons.picture_in_picture_alt_rounded,
            'Shows a small card with categories on top of the payment app, for 30 seconds.',
          ),
          (
            Icons.shield_rounded,
            'It shows only after a payment message arrives, never on a locked phone.',
          ),
          (
            Icons.info_rounded,
            'Some payment apps hide the card or ask you to turn it off. The notification still shows.',
          ),
          _restricted,
        ],
        action: 'Turn on',
      );
      if (!agreed) return;
    }
    await device.setCaptureOverApps(on);
    if (on && !(await device.captureAccess()).overAppsAllowed) {
      await device.openOverlayAccess();
    }
  });

  Future<void> _sendTest() => _run((device) async {
    final sent = await device.sendTestPrompt();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent
              ? 'Coming in 5 seconds. Open another app to see it there.'
              : 'Allow pop-up notifications first.',
        ),
      ),
    );
  });

  Future<void> _setAutoSave(bool on) async {
    final app = ref.read(bookControllerProvider);
    if (on) {
      final agreed = await _disclose(
        title: 'Save small payments for you',
        points: const [
          (
            Icons.bolt_rounded,
            'Saves payments up to the limit when you have saved that payee the same way 3 times, or chose Always.',
          ),
          (
            Icons.front_hand_rounded,
            'Refunds, transfers, new payees and possible duplicates still wait for you.',
          ),
          (
            Icons.undo_rounded,
            'Every one is listed in Payments to save, with Undo.',
          ),
        ],
        action: 'Turn on',
      );
      if (!agreed) return;
    }
    app.setCaptureAutoSaveLimit(on ? _limits.first : null);
  }

  static const _limits = [50000, 100000, 200000];
  static String _limitLabel(int paise) => 'Up to ${money(paise)}';

  Future<void> _allowSms() => _run((device) async {
    final agreed = await _disclose(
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
    if (agreed && !await device.requestCaptureSms()) {
      _offerSmsHelp(device);
    }
  });

  Future<void> _allowAlerts() => _run((device) async {
    final agreed = await _disclose(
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
        _restricted,
      ],
      action: 'Open settings',
    );
    if (agreed) await device.openNotificationAccess();
  });

  Future<void> _allowPrompts() => _run((device) async {
    if (!await device.requestPromptPermission()) {
      _offerAppSettings(
        device,
        'Notifications are off. Turn them on in Android settings.',
      );
    }
  });

  Future<void> _openBattery() => _run((device) async {
    await device.openBatterySettings();
  });

  Future<void> _openAutostart() => _run((device) async {
    await device.openAutostartSettings();
  });

  void _offerSmsHelp(DeviceServices device) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('SMS access is off.'),
        action: SnackBarAction(
          label: 'Help',
          onPressed: () {
            if (mounted) showRestrictedSettingsHelp(context, device);
          },
        ),
      ),
    );
  }

  void _offerAppSettings(DeviceServices device, String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        action: SnackBarAction(
          label: 'Open',
          onPressed: () => device.openAppSettings(),
        ),
      ),
    );
  }

  Future<bool> _disclose({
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
                        radius: 19,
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

  @override
  Widget build(BuildContext context) {
    final access = _access;
    final app = ref.watch(bookStateProvider).controller;
    final limit = app.captureAutoSaveLimit;
    final bankMail = app.lastBankMail;
    final device = ref.watch(deviceServicesProvider);
    return SubPage(
      title: 'Payment pop-up',
      children: [
        if (device == null)
          const Notice('Payment pop-up needs the Android app.')
        else if (access == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          _Summary(access),
          const SizedBox(height: K.s2),
          SwitchListTile(
            title: const Text('Payment pop-up'),
            subtitle: const Text(
              'Add category and account right after a UPI payment.',
            ),
            value: access.enabled,
            onChanged: _busy ? null : _setEnabled,
          ),
          if (access.enabled) ...[
            SwitchListTile(
              title: const Text('Bank mail alerts'),
              subtitle: Text(
                access.mail && !access.notifications
                    ? 'Allow payment-app alerts below to use this'
                    : 'For small payments that send no SMS',
              ),
              value: access.mail,
              onChanged: _busy ? null : _setMail,
            ),
            if (access.mail)
              MenuRow(
                icon: Icons.mail_rounded,
                color: bankMail.isEmpty ? PageTint.quiet : context.tint,
                title: bankMail.isEmpty
                    ? 'No bank mail read yet'
                    : 'Last bank mail read',
                subtitle: bankMail.isEmpty
                    ? 'What to check in Gmail'
                    : [
                        for (final MapEntry(key: bank, value: at)
                            in bankMail.entries)
                          '$bank ${recordDateLabel(at)}',
                      ].join(' · '),
                onTap: _mailHelp,
              ),
            SwitchListTile(
              title: const Text('Show over other apps'),
              subtitle: Text(
                access.overApps && !access.overAppsAllowed
                    ? 'Allow it in the check below to use this'
                    : 'A small card on top of the payment app',
              ),
              value: access.overApps,
              onChanged: _busy ? null : _setOverApps,
            ),
            SwitchListTile(
              title: const Text('Save small payments for me'),
              subtitle: const Text('Only payees you use often'),
              value: limit != null,
              onChanged: _busy ? null : _setAutoSave,
            ),
            if (limit != null)
              PillChoices(
                options: [for (final v in _limits) _limitLabel(v)],
                selected: _limitLabel(limit),
                onSelected: (label) => ref
                    .read(bookControllerProvider)
                    .setCaptureAutoSaveLimit(
                      _limits.firstWhere((v) => _limitLabel(v) == label),
                    ),
              ),
          ],
          const SizedBox(height: K.s3),
          const SectionTitle('Reliability check'),
          _Check(
            icon: Icons.sms_rounded,
            title: 'Bank SMS',
            subtitle: 'See bank debit SMS as they arrive',
            ok: access.sms,
            action: 'Allow',
            onFix: _busy ? null : _allowSms,
          ),
          _Check(
            icon: Icons.notifications_active_rounded,
            title: 'Payment-app alerts',
            subtitle: 'Read alerts from GPay, PhonePe and bank apps',
            ok: access.notifications,
            action: 'Turn on',
            onFix: _busy ? null : _allowAlerts,
          ),
          _Check(
            icon: Icons.chat_bubble_rounded,
            title: 'Pop-up notifications',
            subtitle: 'Show the prompt after a payment',
            ok: access.prompts,
            action: 'Allow',
            onFix: _busy ? null : _allowPrompts,
          ),
          if (access.enabled && access.overApps)
            _Check(
              icon: Icons.picture_in_picture_alt_rounded,
              title: 'Display over other apps',
              subtitle: 'Show the card on top of the payment app',
              ok: access.overAppsAllowed,
              action: 'Allow',
              onFix: _busy
                  ? null
                  : () => _run((device) => device.openOverlayAccess()),
            ),
          _Check(
            icon: Icons.battery_full_rounded,
            title: 'Battery',
            subtitle: 'Unrestricted, so Android does not stop capture',
            ok: access.battery,
            action: 'Open',
            onFix: _busy ? null : _openBattery,
          ),
          if (access.autostart != AutostartState.none)
            _Check(
              icon: Icons.restart_alt_rounded,
              title: 'Autostart',
              subtitle: access.autostart == AutostartState.unknown
                  ? 'Turn on for Kanakupulla so payments reach it'
                  : 'Lets payments reach the app while it is closed',
              ok: access.autostart == AutostartState.on,
              action: access.autostart == AutostartState.off
                  ? 'Turn on'
                  : 'Open',
              onFix: _busy ? null : _openAutostart,
            ),
          if (!access.sms || !access.notifications)
            MenuRow(
              icon: Icons.help_outline_rounded,
              color: PageTint.quiet,
              title: 'Android denied access?',
              onTap: () => showRestrictedSettingsHelp(context, device),
            ),
          if (access.enabled)
            MenuRow(
              icon: Icons.send_rounded,
              color: context.tint,
              title: 'Send a test pop-up',
              subtitle: 'A sample that adds nothing to your records',
              onTap: _busy ? null : _sendTest,
            ),
        ],
      ],
    );
  }
}

/// Whether capture can work with the access it has now.
class _Summary extends StatelessWidget {
  const _Summary(this.access);
  final CaptureAccess access;

  @override
  Widget build(BuildContext context) {
    if (!access.enabled) {
      return const Notice('Turn on to get a prompt after each payment.');
    }
    final missing = [
      if (!access.sms && !access.notifications)
        'bank SMS or payment-app alerts',
      if (!access.prompts) 'pop-up notifications',
      if (access.autostart == AutostartState.off) 'Autostart',
    ];
    if (missing.isEmpty) {
      return Notice(
        'Ready. A prompt appears after each payment.',
        icon: Icons.check_circle_rounded,
      );
    }
    return Notice(
      'Not ready: allow ${missing.join(' and ')}.',
      tone: K.noticeWarn,
      icon: Icons.warning_amber_rounded,
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ok,
    required this.action,
    required this.onFix,
  });
  final IconData icon;
  final String title, subtitle, action;
  final bool ok;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) => MenuRow(
    icon: icon,
    color: ok ? context.tint : PageTint.quiet,
    title: title,
    subtitle: subtitle,
    trailing: Padding(
      padding: const EdgeInsets.only(left: K.s2),
      child: ok
          ? Icon(
              Icons.check_circle_rounded,
              color: K.positive,
              semanticLabel: 'On',
            )
          : RowActions(
              strong: true,
              children: [TextButton(onPressed: onFix, child: Text(action))],
            ),
    ),
  );
}
