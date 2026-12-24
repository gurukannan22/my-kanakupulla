import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/bank_logo_cache.dart';
import '../data/device_book_store.dart';
import '../data/device_offline_choice.dart';
import '../data/platform_device_services.dart';
import '../data/supabase_app_updates.dart';
import '../data/supabase_auth.dart';
import '../data/supabase_config.dart';
import '../data/supabase_provider_directory.dart';
import '../data/supabase_together_repository.dart';
import '../ui/common/app_services.dart';
import '../ui/device_session/device_session.dart';
import '../ui/finance_app/finance_app.dart';

Future<Widget> openKanakupulla({
  Future<void> Function()? initializeBackend,
}) async {
  const services = PlatformDeviceServices();
  final logos = BankLogoCache();

  try {
    if (initializeBackend != null) {
      await initializeBackend();
    } else {
      await Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabasePublishableKey,
      );
    }
  } catch (_) {
    return DeviceSession(
      key: const ValueKey('offline'),
      openBook: () =>
          const DeviceBookStore().open(owner: 'offline', name: 'there'),
      services: services,
      builder: (controller) => FinanceApp(
        controller: controller,
        services: services,
        bankLogos: logos,
      ),
    );
  }

  final client = Supabase.instance.client;
  final auth = SupabaseAuthService(client.auth);
  final store = DeviceBookStore(
    cloudClient: client,
    deviceName: readDeviceName,
    onSignedOut: auth.signOut,
  );
  final providers = SupabaseProviderDirectory(client);
  final updates = SupabaseAppUpdates(client);
  final offline = await DeviceOfflineChoice.load();
  String? previousUserId;
  SupabaseTogetherRepository? together;
  return ProviderScope(
    overrides: [
      authServiceProvider.overrideWithValue(auth),
      offlineChoiceProvider.overrideWithValue(offline),
    ],
    child: Consumer(
      builder: (context, ref, _) {
        ref.watch(authChangesProvider);
        final userId = auth.userId;
        if (userId != null) unawaited(offline.forget());
        if (userId != previousUserId) {
          previousUserId = userId;
          together = userId == null
              ? null
              : SupabaseTogetherRepository(client, userId);
        }
        final id = userId ?? 'offline';
        final name = auth.displayName?.trim();
        return DeviceSession(
          key: ValueKey(id),
          openBook: () => store.open(
            owner: id,
            name: name == null || name.isEmpty ? 'there' : name,
          ),
          services: services,
          builder: (controller) => FinanceApp(
            together: together,
            providers: providers,
            updates: updates,
            controller: controller,
            services: services,
            bankLogos: logos,
          ),
        );
      },
    ),
  );
}
