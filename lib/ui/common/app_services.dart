import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/auth_service.dart';
import '../../application/device_services.dart';
import '../../application/offline_choice.dart';
import '../../application/personal_sync_policy.dart';
import '../../application/provider_directory.dart';
import '../../application/together_repository.dart';

final authServiceProvider = Provider<AuthService?>(
  (ref) => null,
  dependencies: [],
);
final offlineChoiceProvider = Provider<OfflineChoice?>(
  (ref) => null,
  dependencies: [],
);
final deviceServicesProvider = Provider<DeviceServices?>(
  (ref) => null,
  dependencies: [],
);
final bankLogoSourceProvider = Provider<BankLogoSource?>(
  (ref) => null,
  dependencies: [],
);
final togetherRepositoryProvider = Provider<TogetherRepository?>(
  (ref) => null,
  dependencies: [],
);
final personalSyncControlProvider = Provider<PersonalSyncControl?>(
  (ref) => null,
  dependencies: [],
);

final providerDirectoryProvider = Provider<ProviderDirectory?>(
  (ref) => null,
  dependencies: [],
);

final authChangesProvider = StreamProvider.autoDispose<Object>(
  (ref) =>
      ref.watch(authServiceProvider)?.changes.map((_) => Object()) ??
      const Stream.empty(),
  dependencies: [authServiceProvider],
);
