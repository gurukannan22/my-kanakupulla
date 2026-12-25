import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/device_services.dart';
import '../../common/app_services.dart';
import '../../common/menu_row.dart';
import '../../common/page_tint.dart';
import '../../common/payment_permissions.dart';
import '../../common/push_page.dart';
import '../../common/soft_button.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../payment_popup/payment_popup_screen.dart';

class PermissionsScreen extends ConsumerStatefulWidget implements TintedPage {
  const PermissionsScreen({super.key});

  @override
  Color pageTint(BuildContext context) => PageTint.slate;

  @override
  ConsumerState<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends ConsumerState<PermissionsScreen> {
  late final AppLifecycleListener _lifecycle;
  CaptureAccess? _access;
  Set<String> _settings = const {};
  bool _busy = false;
  int _refreshId = 0;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final id = ++_refreshId;
    final device = ref.read(deviceServicesProvider);
    final access = await device?.captureAccess() ?? noCaptureAccess;
    final settings = await paymentPermissionSettings();
    if (!mounted || id != _refreshId) return;
    setState(() {
      _access = access;
      _settings = settings;
    });
  }

  Future<void> _request(
    PaymentPermission permission,
    DeviceServices device,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await permission.request(context, device);
    } finally {
      if (mounted) await _refresh();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPaymentPopup() async {
    await pushPage<void>(context, const PaymentPopupScreen());
    if (mounted) await _refresh();
  }

  void _finish() => Navigator.pop(context, true);

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(deviceServicesProvider);
    final access = _access;
    final hasAccess =
        access != null &&
        PaymentPermission.values.any(
          (permission) => permission.granted(access),
        );
    return SubPage(
      title: 'Turn on what you need',
      bottom: hasAccess
          ? FilledButton(onPressed: _finish, child: const Text('Done'))
          : SoftButton(label: 'Not now', onPressed: _finish),
      children: [
        if (device != null)
          for (final permission in PaymentPermission.values)
            MenuRow(
              icon: permission.icon,
              title: permission.title,
              subtitle: permission.reason,
              value: access == null
                  ? null
                  : Text(
                      permission.granted(access)
                          ? 'Allowed'
                          : permission.actionLabel(_settings),
                      style: K.bodyStrong.copyWith(color: context.tintInk),
                    ),
              onTap: _busy || access == null || permission.granted(access)
                  ? null
                  : () => _request(permission, device),
            ),
        if (device != null &&
            access != null &&
            !access.enabled &&
            (access.sms || access.notifications))
          MenuRow(
            icon: Icons.notifications_active_outlined,
            title: 'Payment pop-up',
            subtitle: 'Turn on to log payments as they happen',
            onTap: _openPaymentPopup,
          ),
      ],
    );
  }
}
