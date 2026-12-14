import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';

import '../cloud.dart' show diagnostics, winterMap, winterKey;

import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Optional engagement services never block authentication or game progress.
class AppServices {
  static final banner = ValueNotifier<String>('');
  static bool started = false;
  static Future<void> start() async {
    if (started || const bool.fromEnvironment('STEPQUEST_EMULATORS')) return;
    started = true;
    try {
      final config = FirebaseRemoteConfig.instance;
      await config.setDefaults({
        winterKey: false,
        'show_adventure_banner': false,
        'adventure_banner':
            'Every step counts. Choose a comfortable goal today.',
      });
      await config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: const Duration(minutes: 1),
        ),
      );
      applyConfig();
      config.onConfigUpdated.listen((_) async {
        try {
          await config.activate();
          applyConfig();
        } catch (_) {
          /* Keep last valid values. */
        }
      }, onError: (Object _) {});
      await config.fetchAndActivate();
      applyConfig();
    } catch (_) {
      /* Offline defaults preserve the game. */
    }
  }

  static void applyConfig() {
    final config = FirebaseRemoteConfig.instance;
    winterMap.value = config.getBool(winterKey);
    final value = config.getString('adventure_banner');
    banner.value = config.getBool('show_adventure_banner')
        ? value.substring(0, value.length > 200 ? 200 : value.length)
        : '';
  }

  static Future<void> event(
    String name, [
    Map<String, Object>? parameters,
  ]) async {
    if (!diagnostics.value ||
        const bool.fromEnvironment('STEPQUEST_EMULATORS')) {
      return;
    }
    try {
      await FirebaseAnalytics.instance.logEvent(
        name: name,
        parameters: parameters,
      );
    } catch (_) {
      /* Telemetry must not change rewards. */
    }
  }
}
