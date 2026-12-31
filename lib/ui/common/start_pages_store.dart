import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Versioned completion markers, kept by the Android install for each owner.
enum StartPage {
  tutorial(1),
  permissions(1);

  const StartPage(this.version);
  final int version;
}

class StartPagesStore {
  const StartPagesStore(this.owner, {this.newSignUp = false});

  final String owner;

  /// Only someone who just signed up sees the tutorial.
  final bool newSignUp;
  static const _channel = MethodChannel('kanakupulla/app');

  /// Pages that are done or not for this owner. An install that was updated
  /// skips permissions. Null means storage was unavailable.
  Future<Set<StartPage>?> completed() async {
    try {
      final data = await _channel.invokeMapMethod<String, int>(
        'startPages',
        owner,
      );
      if (data == null) return null;
      return {
        for (final stage in StartPage.values)
          if ((data[stage.name] ?? 0) >= stage.version ||
              switch (stage) {
                StartPage.tutorial => !newSignUp,
                StartPage.permissions => data['fresh'] != 1,
              })
            stage,
      };
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> finish(StartPage stage) async {
    try {
      await _channel.invokeMethod<void>('finishStartPage', {
        'owner': owner,
        'page': stage.name,
        'version': stage.version,
      });
    } on PlatformException {
      // A failed write leaves this stage eligible on the next launch.
    } on MissingPluginException {
      // Startup remains usable without local storage.
    }
  }
}

final startPagesStoreProvider = Provider<StartPagesStore?>(
  (ref) => null,
  dependencies: [],
);
