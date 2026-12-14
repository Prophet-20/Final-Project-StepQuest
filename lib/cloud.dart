import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';

const useEmulators = bool.fromEnvironment('STEPQUEST_EMULATORS');
const reminderTopic = 'public_quests';
const winterKey = 'winter_map';
const crashTest = bool.fromEnvironment('STEPQUEST_CRASH_TEST');
final winterMap = ValueNotifier(false);
final reminders = ValueNotifier(false);
final diagnostics = ValueNotifier(false);
final questOpens = StreamController<bool>.broadcast();
Future<void>? _ready;
Future<void> prepareCloud() => _ready ??= _initialize().catchError((Object e) {
  _ready = null;
  throw e;
});

bool isQuestLink(Map<String, dynamic> data) =>
    data['route'] == 'stepquest://quest';

Future<void> bindPlayer() async {
  await const MethodChannel('stepquest/steps')
      .invokeMethod<void>('player', FirebaseAuth.instance.currentUser?.uid);
}

Future<void> _initialize() async {
  const host = String.fromEnvironment(
    'EMULATOR_HOST',
    defaultValue: '10.0.2.2',
  );
  await Firebase.initializeApp(
    options: useEmulators
        ? const FirebaseOptions(
            projectId: 'demo-stepquest',
            apiKey: 'ADemoProjectApiKey000000000000000000000',
            appId: '1:1:android:1',
            messagingSenderId: '1',
            storageBucket: 'demo-stepquest.appspot.com',
          )
        : stepQuestAndroidOptions,
  );
  if (useEmulators) {
    FirebaseFirestore.instance.useFirestoreEmulator(
      host,
      8080,
      automaticHostMapping: false,
    );
    await FirebaseAuth.instance.useAuthEmulator(
      host,
      9099,
      automaticHostMapping: false,
    );
    await FirebaseStorage.instance.useStorageEmulator(
      host,
      9199,
      automaticHostMapping: false,
    );
    await bindPlayer();
    return;
  }
  await bindPlayer();
  final prefs = await SharedPreferences.getInstance();
  reminders.value = prefs.getBool('questAlerts') ?? false;
  diagnostics.value = prefs.getBool('diagnostics') ?? false;
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (diagnostics.value) {
      unawaited(FirebaseCrashlytics.instance.recordFlutterFatalError(details));
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (!diagnostics.value) return false;
    unawaited(
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true),
    );
    return true;
  };
  void handle(RemoteMessage m, bool opened) {
    if (reminders.value && isQuestLink(m.data)) questOpens.add(opened);
  }

  FirebaseMessaging.onMessage.listen((m) => handle(m, false));
  FirebaseMessaging.onMessageOpenedApp.listen((m) => handle(m, true));
  unawaited(
    FirebaseMessaging.instance
        .getInitialMessage()
        .then((m) {
          if (m != null) handle(m, true);
        })
        .catchError((Object _) {}),
  );
  unawaited(_configureMap().catchError((Object _) {}));
}

Future<void> _configureMap() async {
  final remote = FirebaseRemoteConfig.instance;
  await remote.setDefaults({winterKey: false});
  await remote.setConfigSettings(
    RemoteConfigSettings(
      fetchTimeout: const Duration(seconds: 8),
      minimumFetchInterval: const Duration(minutes: 5),
    ),
  );
  winterMap.value = remote.getBool(winterKey);
  remote.onConfigUpdated.listen((update) async {
    if (!update.updatedKeys.contains(winterKey)) return;
    try {
      await remote.activate();
      winterMap.value = remote.getBool(winterKey);
    } on FirebaseException {
      /* Keep the last activated skin offline. */
    }
  }, onError: (Object _) {});
  await remote.fetchAndActivate();
  winterMap.value = remote.getBool(winterKey);
}

Future<void> setAlerts(bool enabled) async {
  final fcm = FirebaseMessaging.instance;
  if (enabled) {
    final permission = await fcm.requestPermission();
    if (permission.authorizationStatus != AuthorizationStatus.authorized) {
      throw StateError('Allow notifications in Android Settings first.');
    }
    await fcm.setAutoInitEnabled(true);
    await fcm.subscribeToTopic(reminderTopic);
  } else {
    await fcm.unsubscribeFromTopic(reminderTopic);
    await fcm.setAutoInitEnabled(false);
  }
  await (await SharedPreferences.getInstance()).setBool('questAlerts', enabled);
  reminders.value = enabled;
}

Future<void> setDiagnostics(bool enabled) async {
  await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(enabled);
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);
  await (await SharedPreferences.getInstance()).setBool('diagnostics', enabled);
  diagnostics.value = enabled;
}

enum QuestEvent { viewed, accepted, claimed }

QuestEvent? confirmedEvent(String? status) => switch (status) {
  'assigned' => QuestEvent.accepted,
  'awarded' || 'rest-completed' => QuestEvent.claimed,
  _ => null,
};
Future<void> recordQuest(QuestEvent? event) async {
  if (useEmulators || event == null || !diagnostics.value) return;
  try {
    await FirebaseAnalytics.instance.logEvent(name: 'quest_${event.name}');
  } on FirebaseException {
    /* Telemetry cannot change a reward outcome. */
  }
}
