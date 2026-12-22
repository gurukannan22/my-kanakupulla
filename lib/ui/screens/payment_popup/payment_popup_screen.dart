import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/device_services.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/eyebrow.dart';
import '../../common/k_card.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

/// Settings > Payment pop-up: turns payment capture on and checks each
/// permission it needs. Every permission is asked for only after a short
/// disclosure that says what is read and where it stays.
class PaymentPopupScreen extends ConsumerStatefulWidget {
  const PaymentPopupScreen({super.key});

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
        'Reads bank SMS and payment-app alerts from listed banks and apps only.',
        'Finds the amount, payee and reference, then asks you to add it.',
        'Message text stays on this phone and is deleted after 30 days.',
        'Nothing is sent anywhere. Turn it off here at any time.',
      ],
      action: 'Turn on',
    );
    if (!agreed) return;
    final access = await device.captureAccess();
    if (!access.sms) await device.requestCaptureSms();
    if (!access.prompts) await device.requestPromptPermission();
    await device.setCaptureEnabled(true);
  });

  Future<void> _setMail(bool on) => _run((device) async {
    if (on) {
      final agreed = await _disclose(
        title: 'Read bank mail alerts',
        points: const [
          'Catches small UPI payments when your bank sends mail but no SMS.',
          'Reads only the notification your mail app shows, and only when a listed bank sent it. Your mailbox is never opened.',
          'Keep notifications on in your mail app, with the message preview showing.',
          'It needs payment-app alerts, which you can allow on this page.',
        ],
        action: 'Turn on',
      );
      if (!agreed) return;
    }
    await device.setMailCaptureEnabled(on);
  });

  Future<void> _setAutoSave(bool on) async {
    final app = ref.read(bookControllerProvider);
    if (on) {
      final agreed = await _disclose(
        title: 'Save small payments for you',
        points: const [
          'Saves payments up to the limit when you have saved that payee the same way 3 times, or chose Always.',
          'Refunds, transfers, new payees and possible duplicates still wait for you.',
          'Every one is listed in Payments to save, with Undo.',
        ],
        action: 'Turn on',
      );
      if (!agreed) return;
    }
    app.setCaptureAutoSaveLimit(on ? _limits.first : null);
  }

  static const _limits = [50000, 100000, 200000];

  Future<void> _allowSms() => _run((device) async {
    final agreed = await _disclose(
      title: 'Allow bank SMS',
      points: const [
        'Android lets the app see new SMS as they arrive.',
        'Only messages from listed bank senders are kept; the rest are ignored at once.',
        'OTPs and promotions are never kept.',
      ],
      action: 'Continue',
    );
    if (agreed && !await device.requestCaptureSms()) {
      _offerAppSettings(
        device,
        'SMS access is off. Turn it on in Android settings.',
      );
    }
  });

  Future<void> _allowAlerts() => _run((device) async {
    final agreed = await _disclose(
      title: 'Allow payment-app alerts',
      points: const [
        'Catches payments that send no SMS, such as GPay, PhonePe and Paytm.',
        'Only alerts from listed payment and bank apps are read; others are ignored at once.',
        'On the next screen, turn on Kanakupulla.',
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
    required List<String> points,
    required String action,
  }) async {
    final agreed = await showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: sheetStyleOf(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: K.h3),
              const SizedBox(height: 14),
              for (final point in points)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.check_rounded, size: 18, color: K.sage.fg),
                      const SizedBox(width: 10),
                      Expanded(child: Text(point, style: K.body)),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Not now'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(action),
                    ),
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
    final limit = ref.watch(bookStateProvider).controller.captureAutoSaveLimit;
    final device = ref.watch(deviceServicesProvider);
    return SubPage(
      eyebrow: 'Settings',
      title: 'Payment pop-up',
      subtitle: 'Add category and account right after a UPI payment.',
      children: [
        if (device == null)
          const Notice('Payment pop-up needs the Android app.')
        else if (access == null)
          const Center(child: CircularProgressIndicator())
        else ...[
          KCard(
            padding: EdgeInsets.zero,
            child: SwitchListTile(
              title: const Text('Payment pop-up'),
              subtitle: Text(access.enabled ? 'On' : 'Off'),
              value: access.enabled,
              onChanged: _busy ? null : _setEnabled,
            ),
          ),
          const SizedBox(height: 14),
          _Summary(access),
          if (access.enabled) ...[
            const SizedBox(height: 14),
            KCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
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
                  const Divider(height: 1, indent: 16),
                  SwitchListTile(
                    title: const Text('Save small payments for me'),
                    subtitle: const Text('Only payees you use often'),
                    value: limit != null,
                    onChanged: _busy ? null : _setAutoSave,
                  ),
                  if (limit != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: K.s2,
                        children: [
                          for (final value in _limits)
                            ChoiceChip(
                              label: Text('Up to ${money(value)}'),
                              selected: value == limit,
                              onSelected: (_) => ref
                                  .read(bookControllerProvider)
                                  .setCaptureAutoSaveLimit(value),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 22),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow('Reliability check'),
          ),
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _Check(
                  title: 'Bank SMS',
                  subtitle: 'See bank debit SMS as they arrive',
                  ok: access.sms,
                  action: 'Allow',
                  onFix: _busy ? null : _allowSms,
                ),
                const Divider(height: 1, indent: 56),
                _Check(
                  title: 'Payment-app alerts',
                  subtitle: 'Read alerts from GPay, PhonePe and bank apps',
                  ok: access.notifications,
                  action: 'Turn on',
                  onFix: _busy ? null : _allowAlerts,
                ),
                const Divider(height: 1, indent: 56),
                _Check(
                  title: 'Pop-up notifications',
                  subtitle: 'Show the prompt after a payment',
                  ok: access.prompts,
                  action: 'Allow',
                  onFix: _busy ? null : _allowPrompts,
                ),
                const Divider(height: 1, indent: 56),
                _Check(
                  title: 'Battery',
                  subtitle: 'Unrestricted, so Android does not stop capture',
                  ok: access.battery,
                  action: 'Open',
                  onFix: _busy ? null : _openBattery,
                ),
                if (access.autostart != AutostartState.none) ...[
                  const Divider(height: 1, indent: 56),
                  _Check(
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
                ],
              ],
            ),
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
        tone: K.badgeGreen,
        icon: Icons.check_circle_outline_rounded,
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
    required this.title,
    required this.subtitle,
    required this.ok,
    required this.action,
    required this.onFix,
  });
  final String title, subtitle, action;
  final bool ok;
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(
      ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
      color: ok ? K.badgeGreen.fg : K.badgeAmber.fg,
    ),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: ok
        ? Text('On', style: K.label)
        : TextButton(onPressed: onFix, child: Text(action)),
  );
}
