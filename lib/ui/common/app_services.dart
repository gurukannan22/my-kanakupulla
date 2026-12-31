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

/// Today's gold price, read when a screen that needs it opens. Null where no
/// prices are read, as in tests. A failure waits for the owner to try again.
final goldPriceProvider = FutureProvider.autoDispose<GoldPrice?>(
  (ref) async => ref.watch(goldPricesProvider)?.latest(),
  dependencies: [goldPricesProvider],
  retry: (_, _) => null,
);

final authChangesProvider = StreamProvider.autoDispose<Object>(
  (ref) =>
      ref.watch(authServiceProvider)?.changes.map((_) => Object()) ??
      const Stream.empty(),
  dependencies: [authServiceProvider],
);
