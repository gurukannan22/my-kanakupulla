import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/bank_logo_cache.dart';
import '../data/device_book_store.dart';
import '../data/last_owner.dart';
import '../data/oropocket_gold_prices.dart';
import '../data/platform_device_services.dart';
import '../data/supabase_app_updates.dart';
import '../data/supabase_auth.dart';
import '../data/supabase_config.dart';
import '../data/supabase_provider_directory.dart';
import '../data/supabase_together_repository.dart';
import '../ui/common/app_services.dart';
import '../ui/common/start_pages_store.dart';
import '../ui/device_session/device_session.dart';
import '../ui/finance_app/finance_app.dart';
import '../ui/screens/sign_in/sign_in_app.dart';

Future<Widget> openKanakupulla({
  Future<void> Function()? initializeBackend,
  Stopwatch? openingClock,
}) async {
  const services = PlatformDeviceServices();
  final logos = BankLogoCache();
  final goldPrices = OroPocketGoldPrices();
  const lastOwner = LastOwner();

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
    // The last signed-in book still opens. Its changes are sent once the app
    // starts normally again.
    final last = await lastOwner.read();
    if (last == null) {
      return StartProblem(
        retry: () => openKanakupulla(initializeBackend: initializeBackend),
      );
    }
    return DeviceSession(
      key: ValueKey(last.id),
      openingClock: openingClock,
      openBook: () =>
          const DeviceBookStore().open(owner: last.id, name: last.name),
      services: services,
      builder: (controller) => FinanceApp(
        controller: controller,
        startPages: defaultTargetPlatform == TargetPlatform.android
            ? StartPagesStore(last.id)
            : null,
        services: services,
        bankLogos: logos,
        goldPrices: goldPrices,
      ),
    );
  }

  final client = Supabase.instance.client;
  final auth = SupabaseAuthService(client.auth);
  var signedOutElsewhere = false;
  var askedToSignIn = false;
  final store = DeviceBookStore(
    cloudClient: client,
    deviceDetails: readDeviceDetails,
    onSignedOut: () {
      signedOutElsewhere = true;
      return auth.signOut();
    },
  );
  final providers = SupabaseProviderDirectory(client);
  final updates = SupabaseAppUpdates(client);
  String? previousUserId;
  SupabaseTogetherRepository? together;
  Future<bool>? recordsHere;
  return ProviderScope(
    overrides: [authServiceProvider.overrideWithValue(auth)],
    child: Consumer(
      builder: (context, ref, _) {
        ref.watch(authChangesProvider);
        final userId = auth.userId;
        if (userId == null) {
          if (previousUserId != null) unawaited(lastOwner.forget());
          // The next owner must not see this one's figures on a widget.
          services.clearWidgets().ignore();
          previousUserId = null;
          together = null;
          askedToSignIn = true;
          return SignInApp(
            auth: auth,
            updates: updates,
            signedOutElsewhere: signedOutElsewhere,
            recordsHere: recordsHere ??= store.hasRecordsWithoutAccount(),
          );
        }
        final given = auth.displayName?.trim() ?? '';
        final name = given.isEmpty ? 'there' : given;
        if (userId != previousUserId) {
          previousUserId = userId;
          recordsHere = null;
          signedOutElsewhere = false;
          together = SupabaseTogetherRepository(client, userId);
          unawaited(lastOwner.remember(userId, name));
        }
        return DeviceSession(
          key: ValueKey(userId),
          openingClock: askedToSignIn ? null : openingClock,
          openBook: () => store.open(owner: userId, name: name),
          services: services,
          builder: (controller) => FinanceApp(
            together: together,
            providers: providers,
            updates: updates,
            justSignedIn: askedToSignIn,
            startPages: defaultTargetPlatform == TargetPlatform.android
                ? StartPagesStore(userId, newSignUp: auth.newSignUp)
                : null,
            controller: controller,
            services: services,
            bankLogos: logos,
            goldPrices: goldPrices,
          ),
        );
      },
    ),
  );
}
