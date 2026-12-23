import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/cloud_backup.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/empty_state.dart';
import '../../common/full_date.dart';
import '../../common/k_card.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

/// Opens the signed-in devices from More.
class DevicesRow extends ConsumerWidget {
  const DevicesRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(cloudBackupProvider)?.devices ?? const [];
    final active = devices.where((d) => !d.signOut).length;
    return MenuRow(
      icon: Icons.devices_rounded,
      tone: K.blue,
      title: 'Signed-in devices',
      subtitle: switch (active) {
        0 => 'See where your account is open',
        1 => 'Only this phone',
        _ => '$active devices',
      },
      onTap: () => pushPage(context, const DevicesScreen()),
    );
  }
}

/// Every device signed in to this account. Any of them can sign out the rest.
class DevicesScreen extends ConsumerStatefulWidget {
  const DevicesScreen({super.key});

  @override
  ConsumerState<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends ConsumerState<DevicesScreen> {
  bool _working = false;

  /// Signs out [device], or every other device when it is null.
  Future<void> _signOut(CloudBackup backup, [SignedInDevice? device]) async {
    final sure = await confirmRemoval(
      context,
      title: device == null
          ? 'Sign out all other devices?'
          : 'Sign out ${device.name}?',
      message: device == null
          ? 'Only this phone stays signed in. Changes made offline on the others may not reach your backup.'
          : 'It saves its last changes to your backup, then signs out.',
      action: 'Sign out',
    );
    if (!sure || !mounted) return;
    final auth = ref.read(authServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _working = true);
    var done = false;
    try {
      done = await backup.signOutDevices(device?.id);
      // Also ends their sign-ins on the server, for a phone that is lost.
      if (device == null) {
        await auth?.signOutOthers();
        done = true;
      }
    } catch (_) {
      done = false;
    }
    if (mounted) setState(() => _working = false);
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            done
                ? device == null
                      ? 'Signing out the other devices'
                      : 'Signing out ${device.name}'
                : 'Couldn\'t sign out. Check your connection and try again.',
          ),
        ),
      );
  }

  static String _lastUsed(BuildContext context, SignedInDevice d) {
    final at = d.seen, now = DateTime.now();
    final minutes = now.difference(at).inMinutes;
    if (minutes < 5) return 'Used just now';
    final time = TimeOfDay.fromDateTime(at).format(context);
    return DateUtils.isSameDay(at, now)
        ? 'Used today, $time'
        : 'Used ${fullDate(at)}, $time';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(cloudBackupProvider);
    final backup = state?.backup;
    final devices = state?.devices ?? const <SignedInDevice>[];
    final others = devices.where((d) => d.id != backup?.thisDeviceId);
    return SubPage(
      title: 'Signed-in devices',
      subtitle: 'Changes on one device show on the others.',
      children: [
        if (backup == null || devices.isEmpty)
          const EmptyState(
            icon: Icons.devices_rounded,
            title: 'No devices yet',
            message: 'They show here after your next backup.',
          )
        else ...[
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, d) in devices.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 63),
                  MenuRow(
                    icon: Icons.smartphone_rounded,
                    tone: d.id == backup.thisDeviceId ? K.sage : K.blue,
                    title: d.name,
                    subtitle: d.id == backup.thisDeviceId
                        ? 'This phone'
                        : d.signOut
                        ? 'Signs out when it next connects'
                        : _lastUsed(context, d),
                    trailing: d.id == backup.thisDeviceId || d.signOut
                        ? const SizedBox.shrink()
                        : TextButton(
                            onPressed: _working
                                ? null
                                : () => _signOut(backup, d),
                            child: const Text('Sign out'),
                          ),
                  ),
                ],
              ],
            ),
          ),
          if (others.any((d) => !d.signOut)) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _working ? null : () => _signOut(backup),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sign out all other devices'),
            ),
          ],
        ],
      ],
    );
  }
}
