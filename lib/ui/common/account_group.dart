import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/auth_service.dart';
import '../../application/cloud_backup.dart';
import '../theme.dart';
import 'app_services.dart';
import 'book_scope.dart';
import 'confirm_removal.dart';
import 'menu_group.dart';
import 'menu_row.dart';

/// Settings group that offers Google sign-in while signed out.
class AccountGroup extends ConsumerWidget {
  const AccountGroup({super.key, this.button = false});

  /// A full-width button where signing in is the point of the page.
  final bool button;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authServiceProvider);
    if (auth == null) return const SizedBox.shrink();
    ref.watch(authChangesProvider);
    if (auth.signedIn) return const SizedBox.shrink();
    Future<void> signIn() async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await auth.signInWithGoogle();
      } catch (e) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              e is GoogleNotConfigured
                  ? e.toString()
                  : 'Could not sign in with Google.',
            ),
          ),
        );
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: button
          ? SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: signIn,
                icon: const Icon(Icons.login_rounded, size: 20),
                label: const Text('Sign in with Google'),
              ),
            )
          : MenuGroup(
              title: 'Account',
              children: [
                MenuRow(
                  icon: Icons.login_rounded,
                  title: 'Sign in with Google',
                  onTap: signIn,
                ),
              ],
            ),
    );
  }
}

/// Signing out closes this owner's book, so it is confirmed first.
class SignOutGroup extends ConsumerWidget {
  const SignOutGroup({super.key});

  static Future<bool> _signOutOthers(CloudBackup backup) async {
    try {
      return await backup.signOutDevices().timeout(const Duration(seconds: 8));
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authServiceProvider);
    ref.watch(authChangesProvider);
    if (auth?.signedIn != true) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Material(
        type: MaterialType.transparency,
        child: MenuRow(
          icon: Icons.logout_rounded,
          tone: K.peach,
          title: 'Sign out',
          onTap: () async {
            final nav = Navigator.of(context);
            final backup = ref.read(cloudBackupProvider);
            final behind =
                backup != null &&
                backup.status != BackupStatus.idle &&
                backup.status != BackupStatus.saved;
            final all =
                backup != null &&
                backup.backup.isMain &&
                backup.devices.any(
                  (d) => !d.signOut && d.id != backup.backup.thisDeviceId,
                );
            final sure = await confirmRemoval(
              context,
              title: all ? 'Sign out everywhere?' : 'Sign out?',
              message:
                  '${all ? 'This is your main phone, so your other devices are signed out too. ' : ''}'
                  'Your records stay on this phone and come back when you sign in again.'
                  '${behind ? ' Your latest changes aren\'t backed up yet.' : ''}',
              action: 'Sign out',
              destructive: false,
            );
            if (!sure) return;
            if (all && !await _signOutOthers(backup.backup)) {
              if (!context.mounted) return;
              final here = await confirmRemoval(
                context,
                title: 'Other devices are still signed in',
                message: 'They couldn\'t be signed out. Check your connection and try again, or sign out on this phone only.',
                action: 'Sign out here only',
                destructive: false,
              );
              if (!here) return;
            } else if (all) {
              // Also ends their sign-ins on the server, for a lost phone.
              await auth!
                  .signOutOthers()
                  .timeout(const Duration(seconds: 8))
                  .catchError((_) {});
            }
            try {
              // Sends the last changes and leaves the list of devices.
              await backup?.backup.leave().timeout(const Duration(seconds: 8));
            } catch (_) {
              // Unsent changes stay on this phone and go up after sign-in.
            }
            try {
              await auth!.signOut();
            } catch (_) {
              // This phone is signed out even when the server is not reached.
            }
            if (nav.mounted) nav.popUntil((r) => r.isFirst);
          },
        ),
      ),
    );
  }
}
