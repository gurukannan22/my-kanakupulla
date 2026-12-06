import 'package:flutter/material.dart';

import '../../application/auth_service.dart';
import '../theme.dart';
import 'auth_scope.dart';
import 'menu_group.dart';
import 'menu_row.dart';

/// Settings group: who is signed in, with sign in / sign out.
class AccountGroup extends StatelessWidget {
  const AccountGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.maybeOf(context);
    if (auth == null) return const SizedBox.shrink();
    return StreamBuilder<void>(
      stream: auth.changes,
      builder: (context, _) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: MenuGroup(
          title: 'Account',
          children: auth.signedIn
              ? [
                  MenuRow(
                    icon: Icons.account_circle_outlined,
                    title: auth.displayName ?? 'Signed in',
                    subtitle: auth.email ?? 'Google account',
                  ),
                  MenuRow(
                    icon: Icons.logout_rounded,
                    tone: K.peach,
                    title: 'Sign out',
                    subtitle: 'You can sign back in any time',
                    onTap: () async {
                      final nav = Navigator.of(context);
                      await auth.signOut();
                      if (nav.mounted) nav.popUntil((r) => r.isFirst);
                    },
                  ),
                ]
              : [
                  MenuRow(
                    icon: Icons.login_rounded,
                    title: 'Sign in with Google',
                    onTap: () async {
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
                    },
                  ),
                ],
        ),
      ),
    );
  }
}
