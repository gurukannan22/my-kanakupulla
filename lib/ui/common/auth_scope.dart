import 'package:flutter/material.dart';

import '../../application/auth_service.dart';

/// Makes the [AuthService] reachable from any screen (e.g. Settings).
class AuthScope extends InheritedWidget {
  const AuthScope({super.key, required this.auth, required super.child});
  final AuthService auth;

  static AuthService? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AuthScope>()?.auth;

  @override
  bool updateShouldNotify(AuthScope old) => old.auth != auth;
}
