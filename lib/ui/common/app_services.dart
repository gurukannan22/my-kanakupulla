import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/auth_service.dart';
import '../../application/device_services.dart';
import '../../application/gold_prices.dart';
import '../../application/provider_directory.dart';
import '../../application/together_repository.dart';
import '../../domain/gold_price.dart';

final authServiceProvider = Provider<AuthService?>(
  (ref) => null,
  dependencies: [],
);
final deviceServicesProvider = Provider<DeviceServices?>(
  (ref) => null,
  dependencies: [],
);

/// Whether someone signed in on this phone since the app started.
final justSignedInProvider = Provider<bool>((ref) => false, dependencies: []);
final bankLogoSourceProvider = Provider<BankLogoSource?>(
  (ref) => null,
  dependencies: [],
);
final togetherRepositoryProvider = Provider<TogetherRepository?>(
  (ref) => null,
  dependencies: [],
);

final providerDirectoryProvider = Provider<ProviderDirectory?>(
  (ref) => null,
  dependencies: [],
);

final goldPricesProvider = Provider<GoldPrices?>(
  (ref) => null,
  dependencies: [],
);

/// Today's gold price, read when a screen that needs it opens, again while it
/// stays open and when the owner comes back to the app. [GoldPrices] keeps a
/// recent answer, so this doesn't always reach the internet. Null where no
/// prices are read, as in tests.
final goldPriceProvider = FutureProvider.autoDispose<GoldPrice?>(
  (ref) async {
    final prices = ref.watch(goldPricesProvider);
    if (prices == null) return null;
    Timer? next;
    final resumed = AppLifecycleListener(onResume: ref.invalidateSelf);
    ref.onDispose(() {
      next?.cancel();
      resumed.dispose();
    });
    void again(Duration wait) {
      if (ref.mounted) next = Timer(wait, ref.invalidateSelf);
    }

    try {
      final price = await prices.latest();
      final left = goldPriceAge - DateTime.now().difference(price.at);
      const soonest = Duration(minutes: 5);
      again(
        left < soonest
            ? soonest
            : left > goldPriceAge
            ? goldPriceAge
            : left,
      );
      return price;
    } catch (_) {
      again(const Duration(minutes: 5));
      rethrow;
    }
  },
  dependencies: [goldPricesProvider],
  retry: (_, _) => null,
);

final authChangesProvider = StreamProvider.autoDispose<Object>(
  (ref) =>
      ref.watch(authServiceProvider)?.changes.map((_) => Object()) ??
      const Stream.empty(),
  dependencies: [authServiceProvider],
);
