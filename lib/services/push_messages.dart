import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QuestNotice {
  const QuestNotice(this.title, this.page);
  final String title;
  final int page;
}

class PushMessages {
  static final notice = ValueNotifier<QuestNotice?>(null);
  static final destination = ValueNotifier<int?>(null);
  static bool started = false;
  static final seen = <String>{};
  static int? pageFor(String? target) => switch (target) {
    'quest' => 2,
    'battle' => 3,
    'guild' => 4,
    _ => null,
  };
  static void receive(RemoteMessage message, {bool opened = false}) {
    final page = pageFor(message.data['target']);
    if (page == null) return;
    if (opened) {
      destination.value = page;
      return;
    }
    final id = message.messageId;
    if (id != null && !seen.add(id)) return;
    if (seen.length > 100) seen.remove(seen.first);
    final title = message.notification?.title ?? 'StepQuest update';
    notice.value = QuestNotice(
      title.substring(0, title.length > 100 ? 100 : title.length),
      page,
    );
  }

  static Future<void> start() async {
    if (started || const bool.fromEnvironment('STEPQUEST_EMULATORS')) return;
    started = true;
    FirebaseMessaging.onMessage.listen(receive);
    FirebaseMessaging.onMessageOpenedApp.listen(
      (m) => receive(m, opened: true),
    );
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) receive(initial, opened: true);
  }

  static Future<void> enable(bool enabled) async {
    final messaging = FirebaseMessaging.instance;
    if (enabled) {
      final permission = await messaging.requestPermission();
      if (permission.authorizationStatus != AuthorizationStatus.authorized &&
          permission.authorizationStatus != AuthorizationStatus.provisional) {
        throw StateError('Notifications are disabled in Android settings.');
      }
      await messaging.subscribeToTopic('stepquest_updates');
    } else {
      await messaging.unsubscribeFromTopic('stepquest_updates');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('stepquest.notifications', enabled);
  }
}
